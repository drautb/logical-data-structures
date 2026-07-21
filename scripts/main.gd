extends Control

const EntityScene = preload("res://scenes/entity.tscn")
const RelationshipScene = preload("res://scenes/relationship.tscn")
const NoteScene = preload("res://scenes/note.tscn")
const HistoryEntryScene = preload("res://scenes/history_entry.tscn")
const DiagramSerializer = preload("res://scripts/diagram_serializer.gd")

@onready var canvas: Control = %Canvas
@onready var diagram_world: Control = %DiagramWorld
@onready var reading_label: RichTextLabel = %ReadingLabel
@onready var reading_panel: PanelContainer = %ReadingPanel
@onready var controls_label: RichTextLabel = %ControlsLabel
@onready var resize_handle: Control = %ResizeHandle
@onready var history_resize_handle: Control = %HistoryResizeHandle
@onready var sample_data_panel: PanelContainer = %SampleDataPanel
@onready var arrange_button: Button = %ArrangeButton
@onready var tab_row: HBoxContainer = %TabRow
@onready var tab_bar: TabBar = %TabBar
@onready var new_tab_button: Button = %NewTabButton
@onready var open_button: Button = %OpenButton
@onready var export_button: Button = %ExportButton
@onready var import_button: Button = %ImportButton
@onready var open_dialog: PanelContainer = %OpenDialog
@onready var open_list: VBoxContainer = %OpenList

var selected_entity: Control = null
var selected_relationship: Node2D = null
var selected_note: Control = null
var _connection_start: Control = null
var relationships: Array[Node2D] = []
var _resizing_panel: bool = false
var _resizing_history_panel: bool = false
var _last_tab_click_time: float = 0.0
var _last_tab_click_index: int = -1
var _panning: bool = false
var _input_handler: InputHandler
var show_zones: bool:
    get:
        return EventBus.show_zones
    set(v):
        EventBus.show_zones = v
var show_verb_labels: bool:
    get:
        return EventBus.show_verb_labels
    set(v):
        EventBus.show_verb_labels = v
var _has_unsaved_changes: bool = false
var _restoring: bool = false
var zoom_level: float = 1.0
var ui_scale: float = 1.0

const ZOOM_MIN := 0.25
const ZOOM_MAX := 3.0
const ZOOM_STEP := 0.1

# Tab state
var tabs: Array[Dictionary] = []  # [{title, data, undo_manager}]
var active_tab: int = -1
var _auto_save_timer: float = 0.0

const SAVE_DIR := "user://diagrams/"
const WORKSPACE_FILE := "user://workspace.json"
const AUTO_SAVE_INTERVAL := 30.0


func _screen_to_diagram(global_pos: Vector2) -> Vector2:
    var local_to_canvas = global_pos - canvas.global_position
    return (local_to_canvas - diagram_world.position) / zoom_level


func _apply_zoom(new_zoom: float, center: Vector2) -> void:
    var old_zoom = zoom_level
    zoom_level = clampf(new_zoom, ZOOM_MIN, ZOOM_MAX)
    if zoom_level == old_zoom:
        return
    # Adjust position so the point under the cursor stays fixed
    var local_center = center - canvas.global_position
    diagram_world.position = (
        local_center - (local_center - diagram_world.position) * (zoom_level / old_zoom)
    )
    diagram_world.scale = Vector2(zoom_level, zoom_level)
    canvas.queue_redraw()
    _mark_dirty()


func _set_ui_scale(new_scale: float) -> void:
    ui_scale = clampf(new_scale, 0.75, 2.0)
    get_tree().root.content_scale_factor = ui_scale
    (%UIScaleLabel as Label).text = "%d%%" % int(ui_scale * 100)
    _save_workspace()


func _draw_canvas() -> void:
    # Draw faint axis lines through the origin in canvas-local coords
    var origin_in_canvas = diagram_world.position
    var axis_color = Color(1, 1, 1, 0.08)
    # Horizontal axis
    canvas.draw_line(
        Vector2(0, origin_in_canvas.y), Vector2(canvas.size.x, origin_in_canvas.y), axis_color, 1.0
    )
    # Vertical axis
    canvas.draw_line(
        Vector2(origin_in_canvas.x, 0), Vector2(origin_in_canvas.x, canvas.size.y), axis_color, 1.0
    )
    # Time-travel indicator
    var um = _get_undo_manager()
    if um and not um.is_at_present() and um.get_current_index() >= 0:
        # Dim overlay
        canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0, 0, 0, 0.15))
        # Centered bar with rounded bottom corners
        var bar_w = canvas.size.x * 0.5
        var bar_x = (canvas.size.x - bar_w) / 2.0
        var bar_rect = Rect2(bar_x, 0, bar_w, 34)
        var bar_style = StyleBoxFlat.new()
        bar_style.bg_color = Color(0.8, 0.5, 0.0, 0.9)
        bar_style.corner_radius_bottom_left = 8
        bar_style.corner_radius_bottom_right = 8
        canvas.draw_style_box(bar_style, bar_rect)
        var font = ThemeDB.fallback_font
        var text = "VIEWING HISTORY - make an edit to return to present"
        var text_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
        var text_x = bar_x + (bar_w - text_w) / 2.0
        canvas.draw_string(
            font, Vector2(text_x, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE
        )


func _ready() -> void:
    _input_handler = InputHandler.new(self)
    resize_handle.gui_input.connect(_on_resize_handle_input)
    history_resize_handle.gui_input.connect(_on_history_resize_handle_input)
    _setup_toolbar()
    _setup_tabs()
    _setup_open_dialog()
    _ensure_save_dir()
    controls_label.text = CONTROLS_TEXT.strip_edges()
    _auto_save_timer = -5.0
    canvas.draw.connect(_draw_canvas)
    EventBus.editing_started.connect(_on_editing_started)
    EventBus.diagram_changed.connect(_mark_dirty)
    EventBus.checkpoint_requested.connect(_checkpoint)
    EventBus.entity_renamed.connect(_on_entity_renamed)
    EventBus.attribute_renamed.connect(_on_attribute_renamed)
    _load_workspace()
    if sample_data_panel.visible:
        var panel_height = -sample_data_panel.offset_top
        _apply_bottom_offset(panel_height)
    canvas.queue_redraw()


func _setup_toolbar() -> void:
    new_tab_button.pressed.connect(_on_new_tab)
    new_tab_button.add_theme_color_override("font_color", Color.LIGHT_GREEN)
    new_tab_button.add_theme_color_override("font_hover_color", Color.GREEN)
    new_tab_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    var compact_style = StyleBoxFlat.new()
    compact_style.bg_color = Color(0.24, 0.24, 0.28, 1)
    compact_style.content_margin_left = 6.0
    compact_style.content_margin_right = 6.0
    compact_style.content_margin_top = 1.0
    compact_style.content_margin_bottom = 1.0
    compact_style.corner_radius_top_left = 3
    compact_style.corner_radius_top_right = 3
    compact_style.corner_radius_bottom_right = 3
    compact_style.corner_radius_bottom_left = 3
    new_tab_button.add_theme_stylebox_override("normal", compact_style)
    new_tab_button.add_theme_stylebox_override("hover", compact_style)
    new_tab_button.add_theme_stylebox_override("pressed", compact_style)
    open_button.pressed.connect(_on_open_pressed)
    (%SaveButton as Button).pressed.connect(_on_save_pressed)
    export_button.pressed.connect(_on_export_pressed)
    import_button.pressed.connect(_on_import_pressed)
    arrange_button.pressed.connect(_on_arrange_pressed)
    (%UndoButton as Button).pressed.connect(_undo)
    (%RedoButton as Button).pressed.connect(_redo)
    (%HistoryToggle as Button).pressed.connect(_toggle_history_panel)
    (%ReadingToggle as Button).pressed.connect(_toggle_reading_panel)
    (%SampleDataToggle as Button).pressed.connect(_toggle_sample_data_panel)
    sample_data_panel.resizing.connect(_on_sample_panel_resize)
    var show_zones_check: CheckBox = %ShowZonesCheck
    show_zones_check.toggled.connect(
        func(on):
            show_zones = on
            _redraw_all_relationships()
    )
    var show_verbs_check: CheckBox = %ShowVerbsCheck
    show_verbs_check.toggled.connect(
        func(on):
            show_verb_labels = on
            _redraw_all_relationships()
    )
    (%UIScaleDown as Button).pressed.connect(func(): _set_ui_scale(ui_scale - 0.125))
    (%UIScaleUp as Button).pressed.connect(func(): _set_ui_scale(ui_scale + 0.125))
    (%UIScale100 as Button).pressed.connect(func(): _set_ui_scale(1.0))
    (%UIScale200 as Button).pressed.connect(func(): _set_ui_scale(2.0))


func _setup_tabs() -> void:
    tab_bar.tab_close_pressed.connect(_on_tab_close_pressed)
    tab_bar.tab_clicked.connect(_on_tab_clicked)
    var active_style = StyleBoxFlat.new()
    active_style.bg_color = Color(0.3, 0.3, 0.3, 1)
    active_style.content_margin_left = 8.0
    active_style.content_margin_right = 8.0
    active_style.content_margin_top = 4.0
    active_style.content_margin_bottom = 4.0
    active_style.corner_radius_top_left = 4
    active_style.corner_radius_top_right = 4
    tab_bar.add_theme_stylebox_override("tab_selected", active_style)
    var close_img = Image.create(8, 8, false, Image.FORMAT_RGBA8)
    close_img.fill(Color.TRANSPARENT)
    var red = Color.INDIAN_RED
    for i in range(8):
        close_img.set_pixel(i, i, red)
        close_img.set_pixel(7 - i, i, red)
    var close_tex = ImageTexture.create_from_image(close_img)
    tab_bar.add_theme_icon_override("close", close_tex)
    var spacer = Control.new()
    spacer.name = "TabSpacer"
    spacer.custom_minimum_size = Vector2(392, 0)
    tab_row.add_child(spacer)
    tab_row.move_child(spacer, 0)


func _setup_open_dialog() -> void:
    open_dialog.visible = false
    var dialog_style = StyleBoxFlat.new()
    dialog_style.bg_color = Color(0.12, 0.12, 0.14, 1)
    dialog_style.border_width_left = 1
    dialog_style.border_width_top = 1
    dialog_style.border_width_right = 1
    dialog_style.border_width_bottom = 1
    dialog_style.border_color = Color(0.4, 0.4, 0.5, 1)
    dialog_style.corner_radius_top_left = 4
    dialog_style.corner_radius_top_right = 4
    dialog_style.corner_radius_bottom_right = 4
    dialog_style.corner_radius_bottom_left = 4
    dialog_style.shadow_color = Color(0, 0, 0, 0.4)
    dialog_style.shadow_size = 6
    open_dialog.add_theme_stylebox_override("panel", dialog_style)


const CONTROLS_TEXT := """

[b]Controls[/b]
[ul]Right-click canvas - new entity
Ctrl+right-click canvas - new note
Drag handle - move entity/note
Shift+click two entities - connect
Left-click line end - toggle many (crow's foot)
Right-click line end - toggle identifier (bar)
Click line, then Delete key - remove connection
Left-drag empty space - pan view
Scroll wheel - zoom in/out
Middle-click - reset zoom
Click entity x - delete entity[/ul]"""

var _last_hovered_entity: Control = null
var _last_hovered_rel: Node2D = null


func _process(delta: float) -> void:
    # Only redraw canvas when panning/zooming (axis lines need updating)
    if _panning:
        canvas.queue_redraw()
    # Auto-save
    _auto_save_timer += delta
    # Auto-save
    _auto_save_timer += delta
    if _auto_save_timer >= AUTO_SAVE_INTERVAL:
        _auto_save_timer = 0.0
        _save_current_tab()
        _has_unsaved_changes = false
        (%SaveButton as Button).disabled = true


func _update_hover(gpos: Vector2) -> void:
    var hovered = _get_entity_at(gpos)
    if hovered and is_instance_valid(hovered):
        if hovered != _last_hovered_entity:
            _last_hovered_entity = hovered
            _last_hovered_rel = null
            reading_label.text = hovered.get_reading(relationships)
    else:
        var was_over_entity = _last_hovered_entity != null
        if _last_hovered_entity:
            _last_hovered_entity = null
        var hovered_rel = _get_relationship_at(gpos)
        if hovered_rel:
            if hovered_rel != _last_hovered_rel:
                _last_hovered_rel = hovered_rel
                reading_label.text = _get_relationship_reading(hovered_rel)
        else:
            if _last_hovered_rel or was_over_entity:
                _last_hovered_rel = null
                if selected_relationship and is_instance_valid(selected_relationship):
                    reading_label.text = _get_relationship_reading(selected_relationship)
                elif selected_entity and is_instance_valid(selected_entity):
                    reading_label.text = selected_entity.get_reading(relationships)
                else:
                    reading_label.text = "Hover over an entity to see its reading."


# ============ TAB MANAGEMENT ============


func _on_new_tab() -> void:
    _save_current_tab()
    var title = _unique_title("Untitled")
    tabs.append({"title": title, "data": {}, "undo_manager": UndoManager.new()})
    active_tab = tabs.size() - 1
    _clear_canvas()
    _sync_tab_bar()
    _save_workspace()


func _on_tab_clicked(index: int) -> void:
    var now = Time.get_ticks_msec() / 1000.0
    if index == _last_tab_click_index and now - _last_tab_click_time < 0.4:
        _start_tab_rename(index)
        _last_tab_click_index = -1
    elif index != active_tab:
        _save_current_tab()
        active_tab = index
        _load_tab(index)
        _save_workspace()
        _last_tab_click_index = index
        _last_tab_click_time = now
    else:
        _last_tab_click_index = index
        _last_tab_click_time = now


func _on_tab_close_pressed(index: int) -> void:
    _save_current_tab()
    tabs.remove_at(index)
    if tabs.is_empty():
        _on_new_tab()
        return
    active_tab = mini(active_tab, tabs.size() - 1)
    _load_tab(active_tab)
    _sync_tab_bar()
    _save_workspace()


func _sync_tab_bar() -> void:
    tab_bar.clear_tabs()
    for i in range(tabs.size()):
        tab_bar.add_tab(tabs[i].title)
    tab_bar.current_tab = active_tab


func _rename_tab(index: int, new_title: String) -> void:
    var old_title = tabs[index].title
    if new_title == old_title or new_title.strip_edges() == "":
        return
    new_title = _unique_title(new_title, index)
    # Delete old file
    var old_path = SAVE_DIR + old_title + ".json"
    if FileAccess.file_exists(old_path):
        DirAccess.remove_absolute(old_path)
    tabs[index].title = new_title
    _save_current_tab()
    _sync_tab_bar()
    _save_workspace()


func _unique_title(base: String, exclude_index: int = -1) -> String:
    var title = base
    var n = 1
    while true:
        var conflict = false
        for i in range(tabs.size()):
            if i == exclude_index:
                continue
            if tabs[i].title == title:
                conflict = true
                break
        if not conflict:
            break
        n += 1
        title = "%s %d" % [base, n]
    return title


func _start_tab_rename(index: int) -> void:
    var line = LineEdit.new()
    line.text = tabs[index].title
    line.select_all_on_focus = true
    var idx = index
    line.text_submitted.connect(
        func(t):
            _rename_tab(idx, t)
            line.queue_free()
    )
    line.focus_exited.connect(
        func():
            _rename_tab(idx, line.text)
            line.queue_free()
    )
    add_child(line)
    var tab_rect = tab_bar.get_tab_rect(index)
    line.position = tab_bar.global_position + tab_rect.position
    line.size = tab_rect.size
    line.grab_focus()


# ============ PERSISTENCE ============


func _ensure_save_dir() -> void:
    DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func _save_current_tab() -> void:
    if active_tab < 0 or active_tab >= tabs.size():
        return
    var data = DiagramSerializer.serialize_diagram(diagram_world, relationships)
    data["zoom"] = zoom_level
    data["pan_x"] = diagram_world.position.x
    data["pan_y"] = diagram_world.position.y
    data["sample_data"] = _get_all_sample_data()
    tabs[active_tab].data = data
    var json = JSON.stringify(data, "  ")
    var path = SAVE_DIR + tabs[active_tab].title + ".json"
    var file = FileAccess.open(path, FileAccess.WRITE)
    if file:
        file.store_string(json)
        file.close()
    _save_workspace()


func _load_tab(index: int) -> void:
    _clear_canvas()
    var data = tabs[index].data
    if data.is_empty():
        # Try loading from file
        var path = SAVE_DIR + tabs[index].title + ".json"
        if FileAccess.file_exists(path):
            var file = FileAccess.open(path, FileAccess.READ)
            if file:
                var parsed = JSON.parse_string(file.get_as_text())
                if parsed is Dictionary:
                    data = parsed
                    tabs[index].data = data
    if not data.is_empty():
        relationships = (
            DiagramSerializer
            . deserialize_diagram(
                data,
                diagram_world,
                EntityScene,
                RelationshipScene,
                _on_entity_selected,
                NoteScene,
                _on_note_selected,
            )
        )
        zoom_level = data.get("zoom", 1.0)
        diagram_world.scale = Vector2(zoom_level, zoom_level)
        diagram_world.position = Vector2(data.get("pan_x", 0.0), data.get("pan_y", 0.0))
        # Load sample data into tab state
        if data.has("sample_data"):
            tabs[index]["sample_data"] = data["sample_data"]
    # Save initial state if undo history is empty
    var um = tabs[index].get("undo_manager") as UndoManager
    if um and um.get_entries().is_empty():
        var state = DiagramSerializer.serialize_diagram(diagram_world, relationships)
        um.checkpoint(state, "Initial state")
    _update_undo_ui()
    _validate_names()


func _clear_canvas() -> void:
    selected_entity = null
    selected_relationship = null
    selected_note = null
    _connection_start = null
    relationships.clear()
    var children = diagram_world.get_children()
    for child in children:
        diagram_world.remove_child(child)
        child.free()
    zoom_level = 1.0
    diagram_world.scale = Vector2.ONE
    diagram_world.position = canvas.size / 2.0


func _save_workspace() -> void:
    var ws = {
        "tabs": tabs.map(func(t): return t.title),
        "active_tab": active_tab,
        "show_zones": show_zones,
        "show_verb_labels": show_verb_labels,
        "ui_scale": ui_scale,
    }
    var file = FileAccess.open(WORKSPACE_FILE, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(ws, "  "))


func _load_workspace() -> void:
    if FileAccess.file_exists(WORKSPACE_FILE):
        var file = FileAccess.open(WORKSPACE_FILE, FileAccess.READ)
        if file:
            var text = file.get_as_text()
            if text.length() > 0:
                var parsed = JSON.parse_string(text)
                if parsed is Dictionary:
                    var tab_titles = parsed.get("tabs", [])
                    for title in tab_titles:
                        if title is String and title != "":
                            tabs.append(
                                {"title": title, "data": {}, "undo_manager": UndoManager.new()}
                            )
                    active_tab = parsed.get("active_tab", 0)
                    show_zones = parsed.get("show_zones", false)
                    show_verb_labels = parsed.get("show_verb_labels", false)
                    var saved_ui_scale = parsed.get("ui_scale", 1.0)
                    if saved_ui_scale != 1.0:
                        _set_ui_scale(saved_ui_scale)
                    else:
                        (%UIScaleLabel as Label).text = "100%"
                    (%ShowZonesCheck as CheckBox).button_pressed = show_zones
                    (%ShowVerbsCheck as CheckBox).button_pressed = show_verb_labels
    # Clamp or reset if invalid
    if tabs.is_empty():
        _create_sample_tab()
    else:
        # Always reset the Sample tab to the default diagram
        for i in range(tabs.size()):
            if tabs[i].title == "Sample":
                tabs[i].data = {}
                active_tab = i
                _load_tab(i)
                _clear_canvas()
                _create_sample_diagram()
                _save_current_tab()
                break
        active_tab = clampi(active_tab, 0, tabs.size() - 1)
        _load_tab(active_tab)
    _sync_tab_bar()


func _create_sample_tab() -> void:
    tabs.append({"title": "Sample", "data": {}, "undo_manager": UndoManager.new()})
    active_tab = 0
    _create_sample_diagram()
    _save_current_tab()


# ============ OPEN DIALOG ============


func _on_open_pressed() -> void:
    open_dialog.visible = not open_dialog.visible
    if open_dialog.visible:
        _populate_open_list()


func _populate_open_list() -> void:
    var old = open_list.get_children()
    for child in old:
        open_list.remove_child(child)
        child.free()
    var dir = DirAccess.open(SAVE_DIR)
    if not dir:
        return
    dir.list_dir_begin()
    var fname = dir.get_next()
    while fname != "":
        if fname.ends_with(".json"):
            var title = fname.trim_suffix(".json")
            # Don't show already-open tabs
            var already_open = false
            for t in tabs:
                if t.title == title:
                    already_open = true
                    break
            if not already_open:
                var hbox = HBoxContainer.new()
                var btn = Button.new()
                btn.text = title
                btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
                btn.pressed.connect(func(): _open_saved_diagram(title))
                hbox.add_child(btn)
                var del_btn = Button.new()
                del_btn.text = "×"
                del_btn.custom_minimum_size = Vector2(24, 0)
                del_btn.add_theme_color_override("font_color", Color.INDIAN_RED)
                del_btn.pressed.connect(func(): _delete_saved_diagram(title))
                hbox.add_child(del_btn)
                open_list.add_child(hbox)
        fname = dir.get_next()
    if open_list.get_child_count() == 0:
        var lbl = Label.new()
        lbl.text = "(No saved diagrams to open)"
        open_list.add_child(lbl)


func _open_saved_diagram(title: String) -> void:
    _save_current_tab()
    tabs.append({"title": title, "data": {}, "undo_manager": UndoManager.new()})
    active_tab = tabs.size() - 1
    _load_tab(active_tab)
    _sync_tab_bar()
    _save_workspace()
    open_dialog.visible = false


func _delete_saved_diagram(title: String) -> void:
    var path = SAVE_DIR + title + ".json"
    var dir = DirAccess.open(SAVE_DIR)
    if dir:
        dir.remove(title + ".json")
    _populate_open_list()


# ============ CLIPBOARD ============


func _on_save_pressed() -> void:
    _save_current_tab()
    _has_unsaved_changes = false
    (%SaveButton as Button).disabled = true


func _mark_dirty() -> void:
    _has_unsaved_changes = true
    (%SaveButton as Button).disabled = false


func _get_undo_manager() -> UndoManager:
    if active_tab < 0 or active_tab >= tabs.size():
        return null
    return tabs[active_tab].get("undo_manager")


func _checkpoint(description: String) -> void:
    # Save the current state as a checkpoint. Call AFTER mutations complete.
    # Use call_deferred to ensure the scene tree has settled (e.g., after queue_free).
    call_deferred("_do_checkpoint", description)


func _do_checkpoint(description: String) -> void:
    if _restoring:
        return
    var um = _get_undo_manager()
    if um:
        var state = DiagramSerializer.serialize_diagram(diagram_world, relationships)
        # Skip if state hasn't changed from last checkpoint
        var entries = um.get_entries()
        if not entries.is_empty():
            var last = entries[um.get_current_index()]
            if last.state == state:
                return
        um.checkpoint(state, description)
        _update_undo_ui()
    _validate_names()


func _undo() -> void:
    var um = _get_undo_manager()
    if um and um.can_undo():
        var state = um.undo()
        if not state.is_empty():
            _restore_state(state)
        _update_undo_ui()


func _redo() -> void:
    var um = _get_undo_manager()
    if um and um.can_redo():
        var state = um.redo()
        if not state.is_empty():
            _restore_state(state)
        _update_undo_ui()


func _jump_to_history(index: int) -> void:
    var um = _get_undo_manager()
    if um:
        var state = um.jump_to(index)
        if not state.is_empty():
            _restore_state(state)
        _update_undo_ui()


func _update_undo_ui() -> void:
    var um = _get_undo_manager()
    if um:
        (%UndoButton as Button).disabled = not um.can_undo()
        (%RedoButton as Button).disabled = not um.can_redo()
        # Time-travel mode: disable Save/Export/Import when viewing past
        var at_present = um.is_at_present() or um.get_current_index() == -1
        (%SaveButton as Button).disabled = not at_present and not _has_unsaved_changes
        (%ExportButton as Button).disabled = not at_present
        (%ImportButton as Button).disabled = not at_present
    else:
        (%UndoButton as Button).disabled = true
        (%RedoButton as Button).disabled = true
    _refresh_history_panel()


func _toggle_history_panel() -> void:
    var panel = %HistoryPanel as PanelContainer
    panel.visible = not panel.visible
    var toggle = %HistoryToggle as Button
    toggle.text = "\u25b6" if panel.visible else "\u25c0"
    if panel.visible:
        var panel_width = -panel.offset_left  # offset_left is negative
        canvas.offset_right = panel.offset_left - 6.0
        history_resize_handle.visible = true
        history_resize_handle.offset_left = panel.offset_left - 6.0
        history_resize_handle.offset_right = panel.offset_left
        toggle.offset_left = panel.offset_left - 24.0
        toggle.offset_right = panel.offset_left
        _refresh_history_panel()
    else:
        canvas.offset_right = 0.0
        history_resize_handle.visible = false
        toggle.offset_left = -24.0
        toggle.offset_right = 0.0


func _toggle_reading_panel() -> void:
    var visible = reading_panel.visible
    reading_panel.visible = not visible
    resize_handle.visible = not visible
    (%ReadingToggle as Button).text = "\u25c0" if reading_panel.visible else "\u25b6"
    if reading_panel.visible:
        canvas.offset_left = reading_panel.offset_right + 6.0
        (%ReadingToggle as Button).offset_left = reading_panel.offset_right + 6.0
        (%ReadingToggle as Button).offset_right = reading_panel.offset_right + 30.0
    else:
        canvas.offset_left = 0.0
        (%ReadingToggle as Button).offset_left = 0.0
        (%ReadingToggle as Button).offset_right = 24.0


func _toggle_sample_data_panel() -> void:
    sample_data_panel.visible = not sample_data_panel.visible
    var toggle = %SampleDataToggle as Button
    if sample_data_panel.visible:
        toggle.text = "\u25bc Data"
        var panel_height = -sample_data_panel.offset_top
        _apply_bottom_offset(panel_height)
        _update_sample_data_panel()
    else:
        toggle.text = "\u25b2 Data"
        _apply_bottom_offset(0.0)


func _on_sample_panel_resize(new_height: float) -> void:
    sample_data_panel.offset_top = -new_height
    _apply_bottom_offset(new_height)


func _apply_bottom_offset(height: float) -> void:
    canvas.offset_bottom = -height
    reading_panel.offset_bottom = -height
    (%HistoryPanel as PanelContainer).offset_bottom = -height
    resize_handle.offset_bottom = -height
    history_resize_handle.offset_bottom = -height
    var toggle = %SampleDataToggle as Button
    toggle.offset_top = -height - 26.0
    toggle.offset_bottom = -height


func _update_sample_data_panel() -> void:
    if not sample_data_panel.visible:
        return
    # Save current entity's data before switching
    _save_sample_data_for_entity()
    if selected_entity and is_instance_valid(selected_entity):
        sample_data_panel.set_context(selected_entity, relationships)
        _load_sample_data_for_entity()
    else:
        sample_data_panel.set_context(null, relationships)


func _save_sample_data_for_entity() -> void:
    if not sample_data_panel._selected_entity:
        return
    var ename = sample_data_panel._selected_entity.entity_name
    if ename == "":
        return
    var data = sample_data_panel.get_sample_data()
    if not tabs[active_tab].has("sample_data"):
        tabs[active_tab]["sample_data"] = {}
    tabs[active_tab]["sample_data"][ename] = data


func _load_sample_data_for_entity() -> void:
    if not selected_entity or selected_entity.entity_name == "":
        return
    var sd = tabs[active_tab].get("sample_data", {})
    var data = sd.get(selected_entity.entity_name, [])
    if not data.is_empty():
        sample_data_panel.set_sample_data(data)


func _get_all_sample_data() -> Dictionary:
    # Save current before serializing
    _save_sample_data_for_entity()
    return tabs[active_tab].get("sample_data", {})


func _on_entity_renamed(old_name: String, new_name: String) -> void:
    if active_tab < 0 or active_tab >= tabs.size():
        return
    var sd = tabs[active_tab].get("sample_data", {})
    # Update top-level key (data stored under entity name)
    if old_name in sd:
        sd[new_name] = sd[old_name]
        sd.erase(old_name)
    # Update keys inside all entities' row data (references as related entity)
    for ename in sd:
        var rows = sd[ename]
        for i in range(rows.size()):
            if rows[i] is Dictionary:
                var updated: Dictionary = {}
                for key in rows[i]:
                    var new_key = key
                    if key.begins_with(old_name + "."):
                        new_key = new_name + key.substr(old_name.length())
                    updated[new_key] = rows[i][key]
                rows[i] = updated


func _on_attribute_renamed(ename: String, old_attr: String, new_attr: String) -> void:
    if active_tab < 0 or active_tab >= tabs.size():
        return
    var sd = tabs[active_tab].get("sample_data", {})
    var old_key = ename + "." + old_attr
    var new_key = ename + "." + new_attr
    # Update keys in all entities' row data that reference this attribute
    for entity_name in sd:
        var rows = sd[entity_name]
        for i in range(rows.size()):
            if rows[i] is Dictionary and old_key in rows[i]:
                rows[i][new_key] = rows[i][old_key]
                rows[i].erase(old_key)


func _refresh_history_panel() -> void:
    var list = %HistoryList as VBoxContainer
    for child in list.get_children():
        list.remove_child(child)
        child.free()
    var um = _get_undo_manager()
    if not um:
        return
    var entries = um.get_entries()
    var current_idx = um.get_current_index()
    for i in range(entries.size() - 1, -1, -1):
        var entry = HistoryEntryScene.instantiate()
        var row_idx = entries.size() - 1 - i
        var state: int
        if i == current_idx:
            state = entry.State.CURRENT
        elif i > current_idx:
            state = entry.State.FUTURE
        else:
            state = entry.State.PAST
        entry.setup(entries[i].description, state, row_idx)
        var idx = i
        entry.clicked.connect(func(): _jump_to_history(idx))
        list.add_child(entry)


func _restore_state(state: Dictionary) -> void:
    _restoring = true
    _clear_canvas()
    relationships = (
        DiagramSerializer
        . deserialize_diagram(
            state,
            diagram_world,
            EntityScene,
            RelationshipScene,
            _on_entity_selected,
            NoteScene,
            _on_note_selected,
        )
    )
    # Restore zoom/pan from current tab data (not from undo state)
    diagram_world.scale = Vector2(zoom_level, zoom_level)
    diagram_world.position = diagram_world.position  # keep current view
    _restoring = false
    _validate_names()


func _on_export_pressed() -> void:
    var json = DiagramSerializer.serialize_to_json(diagram_world, relationships)
    DisplayServer.clipboard_set(json)


func _on_import_pressed() -> void:
    var text = DisplayServer.clipboard_get()
    if text.strip_edges() == "":
        return
    var parsed = JSON.parse_string(text)
    if parsed == null or not parsed is Dictionary:
        return
    _save_current_tab()
    var title = _unique_title("Imported")
    tabs.append({"title": title, "data": parsed, "undo_manager": UndoManager.new()})
    active_tab = tabs.size() - 1
    _load_tab(active_tab)
    _sync_tab_bar()
    _save_workspace()


# ============ SAMPLE DATA ============


func _create_sample_diagram() -> void:
    var customer = _make_entity(
        Vector2(50, 200),
        "Customer",
        ["customer id", "name", "email", "phone"] as Array[String],
        [true, false, false, false] as Array[bool],
    )
    var order = _make_entity(
        Vector2(400, 200),
        "Order",
        ["order id", "order date", "status"] as Array[String],
        [true, false, false] as Array[bool],
    )
    var product = _make_entity(
        Vector2(700, 200),
        "Product",
        ["sku", "name", "price"] as Array[String],
        [true, false, false] as Array[bool],
    )
    var line_item = _make_entity(
        Vector2(400, 450),
        "Line Item",
        ["line number", "quantity", "unit price"] as Array[String],
        [true, false, false] as Array[bool],
    )
    var address = _make_entity(
        Vector2(50, 450),
        "Address",
        ["address id", "street", "city", "state", "zip"] as Array[String],
        [true, false, false, false, false] as Array[bool],
    )
    # Horizontal line: Customer -> Order
    _create_relationship(customer, order, false, 2, 1, true)
    relationships[-1].verb_a_to_b = "places"
    relationships[-1].verb_b_to_a = "is placed by"
    # Horizontal line: Order -> Product
    _create_relationship(order, product, false, 2, 1, false)
    relationships[-1].verb_a_to_b = "contains"
    relationships[-1].verb_b_to_a = "appears in"
    # Vertical line: Order -> Line Item
    _create_relationship(order, line_item, false, 2, 1, true)
    relationships[-1].verb_a_to_b = "includes"
    relationships[-1].verb_b_to_a = "belongs to"
    # Vertical line: Customer -> Address
    _create_relationship(customer, address, false, 2, 1, false)
    relationships[-1].verb_a_to_b = "lives at"
    relationships[-1].verb_b_to_a = "houses"


func _make_entity(pos: Vector2, ename: String, attrs: Array[String], ids: Array[bool]) -> Control:
    var entity = EntityScene.instantiate()
    entity.position = pos
    entity.entity_name = ename
    entity.attributes = attrs
    entity.is_identifier = ids
    entity.selected.connect(_on_entity_selected)
    diagram_world.add_child(entity)
    entity.name_edit.text = ename
    entity._rebuild_attrs()
    return entity


# ============ INPUT ============


func _unhandled_input(event: InputEvent) -> void:
    # Key events go through _unhandled so focused LineEdits block them naturally
    if event is InputEventKey:
        _input_handler.handle_input(event)


func _input(event: InputEvent) -> void:
    # Mouse events need _input for panning/zoom to work regardless of focus
    if event is InputEventMouseMotion or event is InputEventMouseButton:
        _input_handler.handle_input(event)
    if event is InputEventMouseMotion:
        _update_hover(get_global_mouse_position())


func _place_entity(pos: Vector2) -> void:
    var entity = EntityScene.instantiate()
    entity.position = pos
    entity.selected.connect(_on_entity_selected)
    diagram_world.add_child(entity)
    _mark_dirty()


func _place_note(pos: Vector2) -> void:
    var note = NoteScene.instantiate()
    note.position = pos
    note.selected.connect(_on_note_selected)
    diagram_world.add_child(note)
    _mark_dirty()


func _on_note_selected(note: Control) -> void:
    _deselect_relationship()
    _connection_start = null
    if selected_entity and is_instance_valid(selected_entity):
        selected_entity.set_selected(false)
        selected_entity = null
    if selected_note and selected_note != note:
        selected_note.set_selected(false)
    selected_note = note


func _on_entity_selected(entity: Control) -> void:
    _deselect_relationship()
    if selected_note and is_instance_valid(selected_note):
        selected_note.set_selected(false)
        selected_note = null
    if Input.is_key_pressed(KEY_SHIFT):
        if _connection_start == null:
            _connection_start = entity
        else:
            _create_relationship(_connection_start, entity)
            _connection_start.set_selected(false)
            entity.set_selected(false)
            _connection_start = null
        return
    _connection_start = null
    if selected_entity and selected_entity != entity:
        selected_entity.set_selected(false)
    selected_entity = entity
    _update_sample_data_panel()


func _create_relationship(
    a: Control,
    b: Control,
    a_mandatory: bool = false,
    b_many: int = 0,
    a_many: int = 0,
    b_mandatory: bool = false,
) -> void:
    var rel = RelationshipScene.instantiate()
    rel.setup(a, b)
    rel.a_is_mandatory = a_mandatory
    rel.a_cardinality = a_many
    rel.b_is_mandatory = b_mandatory
    rel.b_cardinality = b_many
    diagram_world.add_child(rel)
    diagram_world.move_child(rel, 0)
    relationships.append(rel)
    rel.tree_exiting.connect(func(): relationships.erase(rel))
    rel._redraw_siblings()
    _mark_dirty()
    _checkpoint("Connect {e}%s{/e} - {e}%s{/e}" % [a.entity_name, b.entity_name])


func _remove_relationship(rel: Node2D) -> void:
    rel._redraw_siblings()
    relationships.erase(rel)
    selected_relationship = null
    rel.get_parent().remove_child(rel)
    rel.free()


func _select_relationship(rel: Node2D) -> void:
    _deselect()
    _deselect_relationship()
    selected_relationship = rel
    rel.set_selected(true)
    _last_hovered_entity = null
    reading_label.text = _get_relationship_reading(rel)


func _get_relationship_reading(rel: Node2D) -> String:
    return ReadingGenerator.relationship_reading(rel)


func _deselect_relationship() -> void:
    if selected_relationship:
        selected_relationship.set_selected(false)
        selected_relationship = null


func _get_relationship_at(global_pos: Vector2) -> Node2D:
    for rel in relationships:
        if rel.hit_test(global_pos):
            return rel
    return null


func _try_toggle_relationship_end(global_pos: Vector2, button: int) -> String:
    for rel in relationships:
        var desc = rel.handle_click(global_pos, button)
        if desc != "":
            rel.queue_redraw()
            return desc
    return ""


func _deselect() -> void:
    if selected_entity:
        selected_entity.set_selected(false)
        selected_entity = null
    if selected_note:
        selected_note.set_selected(false)
        selected_note = null
    if _connection_start and is_instance_valid(_connection_start):
        _connection_start.set_selected(false)
        _connection_start = null
    _deselect_relationship()
    _release_focus()


func _on_editing_started() -> void:
    if _restoring:
        return
    if selected_entity and is_instance_valid(selected_entity):
        selected_entity.set_selected(false)
        selected_entity = null
    if selected_note and is_instance_valid(selected_note):
        selected_note.set_selected(false)
        selected_note = null
    if _connection_start and is_instance_valid(_connection_start):
        _connection_start.set_selected(false)
        _connection_start = null
    _deselect_relationship()


func _release_focus() -> void:
    var focused = get_viewport().gui_get_focus_owner()
    if focused:
        focused.release_focus()


func _is_over_entity(global_pos: Vector2) -> bool:
    return _get_entity_at(global_pos) != null


func _get_entity_at(global_pos: Vector2) -> Control:
    for child in diagram_world.get_children():
        if (
            child is PanelContainer
            and not ("note_text" in child)
            and child.get_global_rect().has_point(global_pos)
        ):
            return child
    return null


func _is_over_note(global_pos: Vector2) -> bool:
    for child in diagram_world.get_children():
        if (
            child is PanelContainer
            and "note_text" in child
            and child.get_global_rect().has_point(global_pos)
        ):
            return true
    return false


func _is_over_ui(global_pos: Vector2) -> bool:
    if reading_panel.get_global_rect().has_point(global_pos):
        return true
    if sample_data_panel.visible and sample_data_panel.get_global_rect().has_point(global_pos):
        return true
    if arrange_button.get_global_rect().has_point(global_pos):
        return true
    if tab_bar.get_global_rect().has_point(global_pos):
        return true
    if open_dialog.visible and open_dialog.get_global_rect().has_point(global_pos):
        return true
    return false


func _on_resize_handle_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        _resizing_panel = event.pressed
    elif event is InputEventMouseMotion and _resizing_panel:
        var new_width = event.global_position.x
        new_width = clampf(new_width, 120.0, get_viewport_rect().size.x * 0.4)
        reading_panel.offset_right = new_width
        resize_handle.offset_left = new_width
        resize_handle.offset_right = new_width + 6.0
        canvas.offset_left = new_width + 6.0
        (%ReadingToggle as Button).offset_left = new_width + 6.0
        (%ReadingToggle as Button).offset_right = new_width + 30.0
        var spacer = tab_row.get_child(0)
        spacer.custom_minimum_size.x = new_width - 8.0


func _on_history_resize_handle_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        _resizing_history_panel = event.pressed
    elif event is InputEventMouseMotion and _resizing_history_panel:
        var vp_width = get_viewport_rect().size.x
        var panel_width = vp_width - event.global_position.x
        panel_width = clampf(panel_width, 120.0, vp_width * 0.4)
        var panel = %HistoryPanel as PanelContainer
        panel.offset_left = -panel_width
        history_resize_handle.offset_left = -panel_width - 6.0
        history_resize_handle.offset_right = -panel_width
        canvas.offset_right = -panel_width - 6.0
        (%HistoryToggle as Button).offset_left = -panel_width - 24.0
        (%HistoryToggle as Button).offset_right = -panel_width


func _on_arrange_pressed() -> void:
    var entities = _get_entities()
    if entities.size() < 2:
        return
    zoom_level = 1.0
    diagram_world.scale = Vector2.ONE
    diagram_world.position = canvas.size / 2.0
    var center = _screen_to_diagram(canvas.global_position + canvas.size / 2.0)
    LayoutEngine.arrange(entities, relationships, center)
    _checkpoint("Arrange layout")


func _get_entities() -> Array[Control]:
    var entities: Array[Control] = []
    for child in diagram_world.get_children():
        if child is PanelContainer and not ("note_text" in child):
            entities.append(child)
    return entities


func _redraw_all_relationships() -> void:
    for rel in relationships:
        if is_instance_valid(rel):
            rel.queue_redraw()
            rel._update_label_positions()


func _validate_names() -> void:
    ## Scan all entity and attribute names, highlight duplicates.
    var entities = _get_entities()
    # Count occurrences of each name (case-insensitive)
    var name_counts: Dictionary = {}
    for entity in entities:
        if entity.entity_name != "":
            var key = entity.entity_name.to_lower()
            name_counts[key] = name_counts.get(key, 0) + 1
        for attr in entity.attributes:
            if attr != "":
                var key = attr.to_lower()
                name_counts[key] = name_counts.get(key, 0) + 1
    # Build set of lowercase names that appear more than once
    var duplicates: Dictionary = {}
    for n in name_counts:
        if name_counts[n] > 1:
            duplicates[n] = true
    # Apply highlighting to each entity
    for entity in entities:
        entity.highlight_duplicates(duplicates)
