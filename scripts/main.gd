extends Control

const EntityScene = preload("res://scenes/entity.tscn")
const RelationshipScene = preload("res://scenes/relationship.tscn")
const DiagramSerializer = preload("res://scripts/diagram_serializer.gd")

@onready var canvas: Control = %Canvas
@onready var diagram_world: Control = %DiagramWorld
@onready var reading_label: RichTextLabel = %ReadingLabel
@onready var reading_panel: PanelContainer = %ReadingPanel
@onready var controls_label: RichTextLabel = %ControlsLabel
@onready var resize_handle: Control = %ResizeHandle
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
var _connection_start: Control = null
var relationships: Array[Node2D] = []
var _resizing_panel: bool = false
var _last_tab_click_time: float = 0.0
var _last_tab_click_index: int = -1
var _panning: bool = false
var show_zones: bool = false
var show_verb_labels: bool = false
var _has_unsaved_changes: bool = false
var zoom_level: float = 1.0
var ui_scale: float = 1.0

const ZOOM_MIN := 0.25
const ZOOM_MAX := 3.0
const ZOOM_STEP := 0.1

# Tab state
var tabs: Array[Dictionary] = []  # [{title, data}]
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


func _ready() -> void:
    resize_handle.gui_input.connect(_on_resize_handle_input)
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
    var save_button: Button = %SaveButton
    save_button.pressed.connect(_on_save_pressed)
    export_button.pressed.connect(_on_export_pressed)
    import_button.pressed.connect(_on_import_pressed)
    arrange_button.pressed.connect(_on_arrange_pressed)
    var show_zones_check: CheckBox = %ShowZonesCheck
    show_zones_check.toggled.connect(func(on): show_zones = on)
    var show_verbs_check: CheckBox = %ShowVerbsCheck
    show_verbs_check.toggled.connect(func(on): show_verb_labels = on)
    var ui_scale_down: Button = %UIScaleDown
    var ui_scale_up: Button = %UIScaleUp
    ui_scale_down.pressed.connect(func(): _set_ui_scale(ui_scale - 0.125))
    ui_scale_up.pressed.connect(func(): _set_ui_scale(ui_scale + 0.125))
    tab_bar.tab_close_pressed.connect(_on_tab_close_pressed)
    tab_bar.tab_clicked.connect(_on_tab_clicked)
    # Style the active tab to match the canvas background
    var active_style = StyleBoxFlat.new()
    active_style.bg_color = Color(0.3, 0.3, 0.3, 1)
    active_style.content_margin_left = 8.0
    active_style.content_margin_right = 8.0
    active_style.content_margin_top = 4.0
    active_style.content_margin_bottom = 4.0
    active_style.corner_radius_top_left = 4
    active_style.corner_radius_top_right = 4
    tab_bar.add_theme_stylebox_override("tab_selected", active_style)
    # Red close icon for tabs
    var close_img = Image.create(8, 8, false, Image.FORMAT_RGBA8)
    close_img.fill(Color.TRANSPARENT)
    var red = Color.INDIAN_RED
    for i in range(8):
        close_img.set_pixel(i, i, red)
        close_img.set_pixel(7 - i, i, red)
    var close_tex = ImageTexture.create_from_image(close_img)
    tab_bar.add_theme_icon_override("close", close_tex)
    open_dialog.visible = false
    # Style the open dialog to stand out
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
    # Add tab indent spacer
    var spacer = Control.new()
    spacer.name = "TabSpacer"
    spacer.custom_minimum_size = Vector2(392, 0)
    tab_row.add_child(spacer)
    tab_row.move_child(spacer, 0)
    _ensure_save_dir()
    controls_label.text = CONTROLS_TEXT.strip_edges()
    _auto_save_timer = -5.0  # Delay first auto-save to avoid overwriting just-loaded data
    canvas.draw.connect(_draw_canvas)
    _load_workspace()


const CONTROLS_TEXT := """

[b]Controls[/b]
[ul]Right-click canvas - new entity
Drag handle - move entity
Shift+click two entities - connect
Left-click line end - toggle many (crow's foot)
Right-click line end - toggle identifier (bar)
Click line, then Delete key - remove connection
Left-drag empty space - pan view
Scroll wheel - zoom in/out
Middle-click - reset zoom
Click entity x - delete entity[/ul]"""

var _last_hovered_entity: Control = null


func _process(delta: float) -> void:
    canvas.queue_redraw()
    var gpos = get_global_mouse_position()
    var hovered = _get_entity_at(gpos)
    if hovered != _last_hovered_entity:
        _last_hovered_entity = hovered
        if hovered and is_instance_valid(hovered):
            reading_label.text = hovered.get_reading(relationships)
        elif selected_relationship and is_instance_valid(selected_relationship):
            reading_label.text = _get_relationship_reading(selected_relationship)
        else:
            reading_label.text = "Hover over an entity to see its reading."
    # Auto-save
    _auto_save_timer += delta
    if _auto_save_timer >= AUTO_SAVE_INTERVAL:
        _auto_save_timer = 0.0
        _save_current_tab()
        _has_unsaved_changes = false
        (%SaveButton as Button).disabled = true


# ============ TAB MANAGEMENT ============


func _on_new_tab() -> void:
    _save_current_tab()
    var title = _unique_title("Untitled")
    tabs.append({"title": title, "data": {}})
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
        relationships = DiagramSerializer.deserialize_diagram(
            data, diagram_world, EntityScene, RelationshipScene, _on_entity_selected
        )
        zoom_level = data.get("zoom", 1.0)
        diagram_world.scale = Vector2(zoom_level, zoom_level)
        diagram_world.position = Vector2(data.get("pan_x", 0.0), data.get("pan_y", 0.0))


func _clear_canvas() -> void:
    selected_entity = null
    selected_relationship = null
    _connection_start = null
    relationships.clear()
    for child in diagram_world.get_children():
        child.queue_free()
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
                            tabs.append({"title": title, "data": {}})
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
        active_tab = clampi(active_tab, 0, tabs.size() - 1)
        _load_tab(active_tab)
    _sync_tab_bar()


func _create_sample_tab() -> void:
    tabs.append({"title": "Sample", "data": {}})
    active_tab = 0
    _create_sample_diagram()
    _save_current_tab()


# ============ OPEN DIALOG ============


func _on_open_pressed() -> void:
    open_dialog.visible = not open_dialog.visible
    if open_dialog.visible:
        _populate_open_list()


func _populate_open_list() -> void:
    for child in open_list.get_children():
        child.queue_free()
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
    tabs.append({"title": title, "data": {}})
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
    tabs.append({"title": title, "data": parsed})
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
        ["quantity", "unit price"] as Array[String],
        [false, false] as Array[bool],
    )
    var address = _make_entity(
        Vector2(50, 450),
        "Address",
        ["address id", "street", "city", "state", "zip"] as Array[String],
        [true, false, false, false, false] as Array[bool],
    )
    # Horizontal line: Customer -> Order
    _create_relationship(customer, order, false, true, false, true)
    relationships[-1].verb_a_to_b = "places"
    relationships[-1].verb_b_to_a = "is placed by"
    # Horizontal line: Order -> Product
    _create_relationship(order, product, false, true, false, true)
    relationships[-1].verb_a_to_b = "contains"
    relationships[-1].verb_b_to_a = "appears in"
    # Vertical line: Order -> Line Item
    _create_relationship(order, line_item, false, true, false, true)
    relationships[-1].verb_a_to_b = "includes"
    relationships[-1].verb_b_to_a = "belongs to"
    # Vertical line: Customer -> Address
    _create_relationship(customer, address, false, true, false, false)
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


func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed:
        var gpos = get_global_mouse_position()
        if _is_over_ui(gpos):
            return
        if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
            if not _is_over_entity(gpos) and _try_toggle_relationship_end(gpos, event.button_index):
                get_viewport().set_input_as_handled()
                return
        if event.button_index == MOUSE_BUTTON_RIGHT:
            if not _is_over_entity(gpos) and canvas.get_global_rect().has_point(gpos):
                _place_entity(_screen_to_diagram(gpos))
        elif event.button_index == MOUSE_BUTTON_LEFT:
            if open_dialog.visible:
                if not open_dialog.get_global_rect().has_point(gpos):
                    open_dialog.visible = false
            var rel = _get_relationship_at(gpos)
            if rel:
                if rel != selected_relationship:
                    _select_relationship(rel)
            elif not _is_over_entity(gpos):
                _deselect()
                _connection_start = null
                _panning = true
        elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
            if canvas.get_global_rect().has_point(gpos):
                _apply_zoom(zoom_level + ZOOM_STEP, gpos)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            if canvas.get_global_rect().has_point(gpos):
                _apply_zoom(zoom_level - ZOOM_STEP, gpos)
        elif event.button_index == MOUSE_BUTTON_MIDDLE:
            if canvas.get_global_rect().has_point(gpos):
                zoom_level = 1.0
                diagram_world.scale = Vector2.ONE
                diagram_world.position = canvas.size / 2.0
                _mark_dirty()
    elif event is InputEventMouseButton and not event.pressed:
        if event.button_index == MOUSE_BUTTON_LEFT:
            _panning = false
    elif event is InputEventMouseMotion and _panning:
        diagram_world.position += event.relative
    elif event is InputEventKey and event.pressed:
        if event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE:
            if selected_relationship:
                _remove_relationship(selected_relationship)
            elif selected_entity and is_instance_valid(selected_entity):
                selected_entity.queue_free()
                selected_entity = null
                _mark_dirty()


func _place_entity(pos: Vector2) -> void:
    var entity = EntityScene.instantiate()
    entity.position = pos
    entity.selected.connect(_on_entity_selected)
    diagram_world.add_child(entity)
    _mark_dirty()


func _on_entity_selected(entity: Control) -> void:
    _deselect_relationship()
    if Input.is_key_pressed(KEY_SHIFT):
        if _connection_start == null:
            _connection_start = entity
        elif _connection_start != entity:
            _create_relationship(_connection_start, entity)
            _connection_start = null
        return
    _connection_start = null
    if selected_entity and selected_entity != entity:
        selected_entity.set_selected(false)
    selected_entity = entity


func _create_relationship(
    a: Control,
    b: Control,
    a_mandatory: bool = false,
    b_many: bool = false,
    a_many: bool = false,
    b_mandatory: bool = false,
) -> void:
    for rel in relationships:
        if (rel.entity_a == a and rel.entity_b == b) or (rel.entity_a == b and rel.entity_b == a):
            return
    var rel = RelationshipScene.instantiate()
    rel.setup(a, b)
    rel.a_is_mandatory = a_mandatory
    rel.a_is_many = a_many
    rel.b_is_mandatory = b_mandatory
    rel.b_is_many = b_many
    diagram_world.add_child(rel)
    diagram_world.move_child(rel, 0)
    relationships.append(rel)
    rel.tree_exiting.connect(func(): relationships.erase(rel))
    _mark_dirty()


func _remove_relationship(rel: Node2D) -> void:
    selected_relationship = null
    rel.queue_free()


func _select_relationship(rel: Node2D) -> void:
    _deselect()
    _deselect_relationship()
    selected_relationship = rel
    rel.set_selected(true)
    _last_hovered_entity = null
    reading_label.text = _get_relationship_reading(rel)


func _get_relationship_reading(rel: Node2D) -> String:
    var name_a = rel.entity_a.entity_name if rel.entity_a.entity_name != "" else "(unnamed)"
    var name_b = rel.entity_b.entity_name if rel.entity_b.entity_name != "" else "(unnamed)"
    var text = (
        "[b]Relationship[/b]: [color=#7ec8e3]%s[/color] - [color=#7ec8e3]%s[/color]\n\n"
        % [name_a, name_b]
    )
    if rel.verb_a_to_b != "":
        var card_b = "one or more " if rel.b_is_many else ""
        text += (
            "Each %s [color=#c3e88d]%s[/color] %s%s.\n"
            % [
                name_a,
                rel.verb_a_to_b,
                card_b,
                name_b if not rel.b_is_many else _pluralize_static(name_b)
            ]
        )
    if rel.verb_b_to_a != "":
        var card_a = "one or more " if rel.a_is_many else ""
        text += (
            "Each %s [color=#c3e88d]%s[/color] %s%s.\n"
            % [
                name_b,
                rel.verb_b_to_a,
                card_a,
                name_a if not rel.a_is_many else _pluralize_static(name_a)
            ]
        )
    text += "\n[i]Click a verb label to edit it.[/i]"
    return text


static func _pluralize_static(word: String) -> String:
    var lower = word.to_lower()
    if (
        lower.ends_with("s")
        or lower.ends_with("sh")
        or lower.ends_with("ch")
        or lower.ends_with("x")
        or lower.ends_with("z")
    ):
        return word + "es"
    if lower.ends_with("y") and lower.length() > 1:
        var before_y = lower.unicode_at(lower.length() - 2)
        if before_y not in [97, 101, 105, 111, 117]:
            return word.left(word.length() - 1) + "ies"
    return word + "s"


func _deselect_relationship() -> void:
    if selected_relationship:
        selected_relationship.set_selected(false)
        selected_relationship = null


func _get_relationship_at(global_pos: Vector2) -> Node2D:
    for rel in relationships:
        if rel.hit_test(global_pos):
            return rel
    return null


func _try_toggle_relationship_end(global_pos: Vector2, button: int) -> bool:
    for rel in relationships:
        if rel.handle_click(global_pos, button):
            return true
    return false


func _deselect() -> void:
    if selected_entity:
        selected_entity.set_selected(false)
        selected_entity = null
    _deselect_relationship()
    _release_focus()


func _release_focus() -> void:
    var focused = get_viewport().gui_get_focus_owner()
    if focused:
        focused.release_focus()


func _is_over_entity(global_pos: Vector2) -> bool:
    return _get_entity_at(global_pos) != null


func _get_entity_at(global_pos: Vector2) -> Control:
    for child in diagram_world.get_children():
        if child is PanelContainer and child.get_global_rect().has_point(global_pos):
            return child
    return null


func _is_over_ui(global_pos: Vector2) -> bool:
    if reading_panel.get_global_rect().has_point(global_pos):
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
        var spacer = tab_row.get_child(0)
        spacer.custom_minimum_size.x = new_width - 8.0


func _on_arrange_pressed() -> void:
    var entities = _get_entities()
    if entities.size() < 2:
        return
    # Reset view to origin centered
    zoom_level = 1.0
    diagram_world.scale = Vector2.ONE
    diagram_world.position = canvas.size / 2.0
    var repulsion := 80000.0
    var attraction := 0.01
    var damping := 0.9
    var min_dist := 50.0
    var iterations := 1000
    var center = _screen_to_diagram(canvas.global_position + canvas.size / 2.0)
    for _iter in range(iterations):
        var forces: Array[Vector2] = []
        forces.resize(entities.size())
        for i in range(entities.size()):
            forces[i] = Vector2.ZERO
        for i in range(entities.size()):
            for j in range(i + 1, entities.size()):
                var rect_i = Rect2(entities[i].position, entities[i].size)
                var rect_j = Rect2(entities[j].position, entities[j].size)
                var pos_i = rect_i.get_center()
                var pos_j = rect_j.get_center()
                var diff = pos_i - pos_j
                var gap_x = absf(diff.x) - (rect_i.size.x + rect_j.size.x) / 2.0
                var gap_y = absf(diff.y) - (rect_i.size.y + rect_j.size.y) / 2.0
                var gap = maxf(gap_x, gap_y)
                var effective_dist = max(gap + min_dist, 10.0)
                var force = diff.normalized() * (repulsion / (effective_dist * effective_dist))
                if gap < 20.0:
                    force *= 3.0
                forces[i] += force
                forces[j] -= force
        for rel in relationships:
            if not is_instance_valid(rel.entity_a) or not is_instance_valid(rel.entity_b):
                continue
            var idx_a = entities.find(rel.entity_a)
            var idx_b = entities.find(rel.entity_b)
            if idx_a == -1 or idx_b == -1:
                continue
            var pos_a = entities[idx_a].position + entities[idx_a].size / 2.0
            var pos_b = entities[idx_b].position + entities[idx_b].size / 2.0
            var diff = pos_b - pos_a
            # Account for verb label width: maintain minimum distance
            var label_width = maxf(rel._label_a_to_b.size.x, rel._label_b_to_a.size.x)
            var min_link_dist = label_width + 150.0
            var dist = diff.length()
            if dist < min_link_dist:
                # Push apart if too close for labels
                var push = diff.normalized() * (min_link_dist - dist) * 0.01
                forces[idx_a] -= push
                forces[idx_b] += push
            else:
                forces[idx_a] += diff * attraction
                forces[idx_b] -= diff * attraction
        for i in range(entities.size()):
            var pos_i = entities[i].position + entities[i].size / 2.0
            forces[i] += (center - pos_i) * 0.001
        for i in range(entities.size()):
            entities[i].position += forces[i] * damping


func _get_entities() -> Array[Control]:
    var entities: Array[Control] = []
    for child in diagram_world.get_children():
        if child is PanelContainer:
            entities.append(child)
    return entities
