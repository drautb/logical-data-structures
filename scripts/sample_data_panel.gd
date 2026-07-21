extends PanelContainer
## Bottom drawer panel showing denormalized sample data for the selected entity.
## Uses a Tree node for tabular display with a custom overlay LineEdit for cell editing.

signal resizing(height: float)

# --- State ---
var _selected_entity: Control = null
var _relationships: Array[Node2D] = []
var _collapsed_entities: Dictionary = {}  # entity_name -> bool
var _column_map: Array[Dictionary] = []  # [{entity, entity_name, attr_index, attr_name}]
var _editing_col: int = -1
var _resizing: bool = false
var _advancing: bool = false
var _last_edited_item: TreeItem = null
var _full_row_data: Array[Dictionary] = []  # Complete data including collapsed columns

# --- Child nodes (created in _ready) ---
var _overlay: Control = null
var _edit_line: LineEdit = null

# --- Constants ---
## Golden angle for maximum hue separation between sequential values.
const GOLDEN_ANGLE := 0.381966
const GRID_COLOR := Color(0.3, 0.3, 0.35, 1.0)
const EDIT_BG_COLOR := Color(0.2, 0.2, 0.25, 1.0)
const DELETE_COLOR := Color(0.9, 0.3, 0.3)

@onready var _tree: Tree = %SampleTree
@onready var _title_label: Label = %SampleTitle
@onready var _resize_handle: Control = %SampleResizeHandle
@onready var _entity_toggles: HBoxContainer = %EntityToggles

# ===========================================================================
# Lifecycle
# ===========================================================================


func _ready() -> void:
    _setup_tree()
    _setup_overlay()
    _setup_edit_line()
    _resize_handle.gui_input.connect(_on_resize_input)


func _process(_delta: float) -> void:
    pass


func _on_tree_resized() -> void:
    if _overlay:
        _overlay.queue_redraw()


func _input(event: InputEvent) -> void:
    # Handle Enter on selected-but-not-editing cell to start editing
    if not visible or _edit_line.visible:
        return
    if event is InputEventKey and event.pressed and _tree.has_focus():
        if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
            get_viewport().set_input_as_handled()
            var item = _tree.get_selected()
            if item:
                _editing_col = _tree.get_selected_column()
                if _editing_col < _column_map.size():
                    _start_editing()


# ===========================================================================
# Setup helpers
# ===========================================================================


func _setup_tree() -> void:
    _tree.column_titles_visible = true
    _tree.hide_root = true
    _tree.select_mode = Tree.SELECT_SINGLE
    _tree.cell_selected.connect(_on_cell_selected)
    _tree.gui_input.connect(_on_tree_gui_input)
    _tree.resized.connect(_on_tree_resized)
    # Trap focus inside the tree (prevent Tab from escaping)
    _tree.focus_neighbor_left = _tree.get_path()
    _tree.focus_neighbor_right = _tree.get_path()
    _tree.focus_neighbor_top = _tree.get_path()
    _tree.focus_neighbor_bottom = _tree.get_path()
    _tree.focus_next = _tree.get_path()
    _tree.focus_previous = _tree.get_path()
    # Row guides
    _tree.add_theme_constant_override("draw_guides", 1)
    _tree.add_theme_color_override("guide_color", GRID_COLOR)


func _setup_overlay() -> void:
    _overlay = Control.new()
    _overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _tree.add_child(_overlay)
    _overlay.draw.connect(_draw_column_separators)


func _setup_edit_line() -> void:
    _edit_line = LineEdit.new()
    _edit_line.visible = false
    _edit_line.flat = true
    _edit_line.add_theme_color_override("font_color", Color.WHITE)
    var style = StyleBoxFlat.new()
    style.bg_color = EDIT_BG_COLOR
    _edit_line.add_theme_stylebox_override("normal", style)
    _edit_line.gui_input.connect(_on_edit_line_input)
    _edit_line.focus_exited.connect(_commit_edit)
    _tree.add_child(_edit_line)


# ===========================================================================
# Cell editing
# ===========================================================================


func _on_cell_selected() -> void:
    # Save any pending edit before handling the new selection
    if _edit_line.visible and _last_edited_item and is_instance_valid(_last_edited_item):
        _last_edited_item.set_text(_editing_col, _edit_line.text)
        _advancing = true
        _edit_line.visible = false
        _advancing = false

    _editing_col = _tree.get_selected_column()
    var item = _tree.get_selected()
    if not item:
        return

    if _editing_col >= _column_map.size():
        # Action column — handled by _on_tree_gui_input instead
        return
    _start_editing()


func _on_tree_gui_input(event: InputEvent) -> void:
    if not (event is InputEventMouseButton and event.pressed):
        return
    if event.button_index != MOUSE_BUTTON_LEFT:
        return
    # Determine which column was clicked
    var local_x = event.position.x
    var x_offset := 0.0
    var clicked_col := -1
    for col in range(_tree.columns):
        var w = _tree.get_column_width(col)
        if local_x < x_offset + w:
            clicked_col = col
            break
        x_offset += w
    if clicked_col < 0 or clicked_col < _column_map.size():
        return  # Data column or miss — handled by cell_selected
    # Find which item was clicked
    var item = _tree.get_item_at_position(event.position)
    if not item or item == _tree.get_root():
        return
    # Consume the event so cell_selected doesn't also fire
    _tree.accept_event()
    # Save any pending edit first
    if _edit_line.visible and _last_edited_item and is_instance_valid(_last_edited_item):
        _last_edited_item.set_text(_editing_col, _edit_line.text)
        _advancing = true
        _edit_line.visible = false
        _advancing = false
    # Perform action
    if clicked_col == _tree.columns - 1:
        _delete_row(item)
    elif clicked_col == _tree.columns - 2:
        _duplicate_row(item)


func _start_editing() -> void:
    var item = _tree.get_selected()
    if not item:
        return
    _last_edited_item = item
    var rect = _tree.get_item_area_rect(item, _editing_col)
    _edit_line.position = rect.position
    _edit_line.size = rect.size
    _edit_line.text = item.get_text(_editing_col)
    _edit_line.visible = true
    _edit_line.grab_focus()
    _edit_line.select_all()


func _commit_edit() -> void:
    if not _edit_line.visible or _advancing:
        return
    var item = _tree.get_selected()
    if item:
        item.set_text(_editing_col, _edit_line.text)
        EventBus.diagram_changed.emit()
    _edit_line.visible = false
    _cleanup_empty_rows()


func _on_edit_line_input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed):
        return
    match event.keycode:
        KEY_TAB:
            _edit_line.accept_event()
            var item = _tree.get_selected()
            if item:
                item.set_text(_editing_col, _edit_line.text)
                EventBus.diagram_changed.emit()
                var dir = -1 if event.shift_pressed else 1
                _advancing = true
                _advance_cell(item, _editing_col, dir)
                _advancing = false
        KEY_ESCAPE:
            _edit_line.accept_event()
            _edit_line.visible = false
            _tree.grab_focus()
        KEY_ENTER, KEY_KP_ENTER:
            _edit_line.accept_event()
            var item = _tree.get_selected()
            if item:
                item.set_text(_editing_col, _edit_line.text)
                if _edit_line.text != "":
                    EventBus.diagram_changed.emit()
                    _ensure_empty_row()
                var next_item = item.get_next()
                if next_item:
                    _advancing = true
                    next_item.select(_editing_col)
                    _start_editing()
                    _advancing = false
                else:
                    _edit_line.visible = false


func _advance_cell(item: TreeItem, col: int, direction: int) -> void:
    var data_cols = _column_map.size()
    var next_col = col + direction
    if next_col >= data_cols:
        # Wrap to next row
        _ensure_empty_row()
        var next_item = item.get_next()
        if next_item:
            _editing_col = 0
            next_item.select(0)
            _start_editing()
        return
    elif next_col < 0:
        # Wrap to previous row
        var prev_item = item.get_prev()
        if prev_item:
            _editing_col = data_cols - 1
            prev_item.select(data_cols - 1)
            _start_editing()
        return
    _editing_col = next_col
    item.select(next_col)
    _start_editing()


# ===========================================================================
# Row management
# ===========================================================================


func _delete_row(item: TreeItem) -> void:
    var root = _tree.get_root()
    if not root:
        return
    # Don't delete the only row if it's empty
    if not item.get_next() and not item.get_prev():
        var is_empty = true
        for col in range(_column_map.size()):
            if item.get_text(col) != "":
                is_empty = false
                break
        if is_empty:
            return
    if _edit_line.visible and _tree.get_selected() == item:
        _edit_line.visible = false
    root.remove_child(item)
    item.free()
    _cleanup_empty_rows()
    EventBus.diagram_changed.emit()


func _duplicate_row(item: TreeItem) -> void:
    var root = _tree.get_root()
    if not root or not is_instance_valid(item):
        return
    # Don't duplicate empty rows
    var data_cols = _column_map.size()
    var is_empty = true
    for col in range(data_cols):
        if item.get_text(col) != "":
            is_empty = false
            break
    if is_empty:
        return
    # Grab source data
    var row_data: Array[String] = []
    for col in range(data_cols):
        row_data.append(item.get_text(col))
    # Create new row and copy data
    var new_item = _tree.create_item(root)
    for col in range(data_cols):
        new_item.set_text(col, row_data[col])
    _apply_row_colors(new_item)
    # Position immediately after the source row
    new_item.move_after(item)
    EventBus.diagram_changed.emit()


func _ensure_empty_row() -> void:
    var root = _tree.get_root()
    if not root:
        return
    var last = root.get_last_child()
    if last:
        var is_empty = true
        for col in range(_column_map.size()):
            if last.get_text(col) != "":
                is_empty = false
                break
        if is_empty:
            return
    var item = _tree.create_item(root)
    _apply_row_colors(item)


func _cleanup_empty_rows() -> void:
    ## Remove all empty rows except the last one.
    var root = _tree.get_root()
    if not root:
        return
    var to_remove: Array[TreeItem] = []
    var item = root.get_first_child()
    while item:
        var next = item.get_next()
        if next:  # Only consider non-last rows
            var is_empty = true
            for col in range(_column_map.size()):
                if item.get_text(col) != "":
                    is_empty = false
                    break
            if is_empty:
                to_remove.append(item)
        item = next
    for row in to_remove:
        root.remove_child(row)
        row.free()
    _ensure_empty_row()


func _apply_row_colors(item: TreeItem) -> void:
    for col in range(mini(_column_map.size(), _tree.columns)):
        var col_info = _column_map[col]
        if col_info.entity != _selected_entity:
            var color = _color_for_entity(col_info.entity_name)
            item.set_custom_bg_color(col, Color(color.r, color.g, color.b, 0.22))
    # Duplicate marker (second to last column)
    var dup_col = _tree.columns - 2
    item.set_text(dup_col, "cp")
    item.set_text_alignment(dup_col, HORIZONTAL_ALIGNMENT_CENTER)
    item.set_custom_color(dup_col, Color(0.5, 0.7, 0.9))
    # Delete marker (last column)
    var del_col = _tree.columns - 1
    item.set_text(del_col, "\u00d7")
    item.set_text_alignment(del_col, HORIZONTAL_ALIGNMENT_CENTER)
    item.set_custom_color(del_col, DELETE_COLOR)


# ===========================================================================
# Public API (called by main.gd)
# ===========================================================================


func set_context(entity: Control, relationships: Array[Node2D]) -> void:
    _selected_entity = entity
    _relationships = relationships
    _edit_line.visible = false
    _last_edited_item = null
    _full_row_data.clear()
    if entity:
        _title_label.text = "Sample Data: %s" % entity.entity_name
    else:
        _title_label.text = "Sample Data"
    _rebuild_toggle_buttons()
    _rebuild_columns()
    _rebuild_rows()


func get_sample_data() -> Array[Dictionary]:
    ## Returns current table data as array of {column_key: value} dictionaries.
    ## Includes data from collapsed columns.
    _sync_tree_to_full_data()
    return _full_row_data.duplicate()


func set_sample_data(data: Array) -> void:
    ## Loads sample data into the tree. Accepts both keyed dictionaries (preferred)
    ## and legacy positional arrays for backward compatibility.
    if data.is_empty():
        _full_row_data.clear()
        return
    if data[0] is Dictionary:
        _full_row_data.clear()
        for row in data:
            _full_row_data.append(row.duplicate())
        _display_from_full_data()
    else:
        # Legacy positional format — convert to keyed
        _full_row_data.clear()
        for row in data:
            var keyed: Dictionary = {}
            for col in range(mini(row.size(), _column_map.size())):
                if str(row[col]) != "":
                    var key = _column_map[col].entity_name + "." + _column_map[col].attr_name
                    keyed[key] = str(row[col])
            if not keyed.is_empty():
                _full_row_data.append(keyed)
        _display_from_full_data()


# ===========================================================================
# Column building
# ===========================================================================


func _rebuild_columns() -> void:
    _column_map.clear()
    if not _selected_entity:
        _tree.columns = 1
        _tree.set_column_title(0, "")
        return

    # Selected entity attributes first
    for i in range(_selected_entity.attributes.size()):
        (
            _column_map
            . append(
                {
                    "entity": _selected_entity,
                    "entity_name": _selected_entity.entity_name,
                    "attr_index": i,
                    "attr_name": _selected_entity.attributes[i],
                }
            )
        )

    # Related entities' attributes
    for rel in _relationships:
        if not is_instance_valid(rel):
            continue
        var related: Control = null
        if rel.entity_a == _selected_entity:
            related = rel.entity_b
        elif rel.entity_b == _selected_entity:
            related = rel.entity_a
        else:
            continue
        if not is_instance_valid(related):
            continue
        var rel_name = related.entity_name if related.entity_name != "" else "(unnamed)"
        if _collapsed_entities.get(rel_name, false):
            continue
        for i in range(related.attributes.size()):
            (
                _column_map
                . append(
                    {
                        "entity": related,
                        "entity_name": rel_name,
                        "attr_index": i,
                        "attr_name": related.attributes[i],
                    }
                )
            )

    # Apply to tree (+2 for action columns: duplicate and delete)
    var col_count = maxi(_column_map.size(), 1) + 2
    _tree.columns = col_count
    for i in range(_column_map.size()):
        var col = _column_map[i]
        var title = col.attr_name if col.attr_name != "" else "(empty)"
        _tree.set_column_title(i, title)
        _tree.set_column_expand(i, true)
        _tree.set_column_custom_minimum_width(i, 80)
    # Duplicate column
    var dup_col = col_count - 2
    _tree.set_column_title(dup_col, "")
    _tree.set_column_expand(dup_col, false)
    _tree.set_column_custom_minimum_width(dup_col, 30)
    # Delete column
    var del_col = col_count - 1
    _tree.set_column_title(del_col, "")
    _tree.set_column_expand(del_col, false)
    _tree.set_column_custom_minimum_width(del_col, 30)
    if _overlay:
        _overlay.queue_redraw()


func _rebuild_rows() -> void:
    _tree.clear()
    _tree.create_item()  # root
    _ensure_empty_row()


# ===========================================================================
# Toggle buttons for related entity column groups
# ===========================================================================


func _rebuild_toggle_buttons() -> void:
    for child in _entity_toggles.get_children():
        _entity_toggles.remove_child(child)
        child.free()
    if not _selected_entity:
        return
    var seen: Array[String] = []
    for rel in _relationships:
        if not is_instance_valid(rel):
            continue
        var related: Control = null
        if rel.entity_a == _selected_entity:
            related = rel.entity_b
        elif rel.entity_b == _selected_entity:
            related = rel.entity_a
        else:
            continue
        if not is_instance_valid(related):
            continue
        var rel_name = related.entity_name if related.entity_name != "" else "(unnamed)"
        if rel_name in seen:
            continue
        seen.append(rel_name)
        var entity_color = _color_for_entity(rel_name)
        var btn = Button.new()
        var is_collapsed = _collapsed_entities.get(rel_name, false)
        btn.text = "%s %s" % ["\u25b6" if is_collapsed else "\u25bc", rel_name]
        btn.toggle_mode = true
        btn.button_pressed = not is_collapsed
        btn.add_theme_color_override("font_color", entity_color)
        btn.add_theme_color_override("font_hover_color", entity_color.lightened(0.2))
        btn.add_theme_color_override("font_pressed_color", entity_color)
        btn.add_theme_color_override("font_focus_color", entity_color)
        var ename = rel_name
        btn.pressed.connect(func(): _on_toggle_entity(ename, btn))
        _entity_toggles.add_child(btn)


func _on_toggle_entity(entity_name: String, btn: Button) -> void:
    _collapsed_entities[entity_name] = not _collapsed_entities.get(entity_name, false)
    var is_collapsed = _collapsed_entities[entity_name]
    btn.text = "%s %s" % ["\u25b6" if is_collapsed else "\u25bc", entity_name]
    btn.button_pressed = not is_collapsed
    # Merge current tree state into _full_row_data before rebuilding
    _sync_tree_to_full_data()
    _rebuild_columns()
    _display_from_full_data()


func _get_keyed_data() -> Array[Dictionary]:
    ## Read visible tree data as keyed dictionaries.
    var rows: Array[Dictionary] = []
    var root = _tree.get_root()
    if not root:
        return rows
    var item = root.get_first_child()
    while item:
        var row: Dictionary = {}
        var has_data = false
        for col in range(_column_map.size()):
            var val = item.get_text(col)
            if val != "":
                var key = _column_map[col].entity_name + "." + _column_map[col].attr_name
                row[key] = val
                has_data = true
        if has_data:
            rows.append(row)
        item = item.get_next()
    return rows


func _sync_tree_to_full_data() -> void:
    ## Merge current visible tree state back into _full_row_data.
    var visible_rows = _get_keyed_data()
    # Update _full_row_data with visible data (preserving hidden column data)
    for i in range(visible_rows.size()):
        if i < _full_row_data.size():
            # Merge visible keys into existing full row
            for key in visible_rows[i]:
                _full_row_data[i][key] = visible_rows[i][key]
            # Remove keys for visible columns that are now empty
            for col in range(_column_map.size()):
                var key = _column_map[col].entity_name + "." + _column_map[col].attr_name
                if key not in visible_rows[i] and key in _full_row_data[i]:
                    _full_row_data[i].erase(key)
        else:
            # New row added while viewing
            _full_row_data.append(visible_rows[i])
    # If rows were deleted, trim _full_row_data
    if visible_rows.size() < _full_row_data.size():
        _full_row_data.resize(visible_rows.size())


func _display_from_full_data() -> void:
    ## Rebuild tree display from _full_row_data using current column layout.
    _set_keyed_data(_full_row_data)


func _set_keyed_data(rows: Array[Dictionary]) -> void:
    ## Restore rows from keyed dictionaries into current column layout.
    var root = _tree.get_root()
    if not root:
        return
    # Clear existing rows
    var child = root.get_first_child()
    while child:
        var next = child.get_next()
        root.remove_child(child)
        child.free()
        child = next
    # Build column key lookup
    var key_to_col: Dictionary = {}
    for col in range(_column_map.size()):
        var key = _column_map[col].entity_name + "." + _column_map[col].attr_name
        key_to_col[key] = col
    # Add rows
    for row in rows:
        var item = _tree.create_item(root)
        for key in row:
            if key in key_to_col:
                item.set_text(key_to_col[key], row[key])
        _apply_row_colors(item)
    _ensure_empty_row()


# ===========================================================================
# Visual helpers
# ===========================================================================


func _draw_column_separators() -> void:
    var x_offset := 0.0
    var data_cols = _column_map.size()
    for col in range(data_cols - 1):
        x_offset += _tree.get_column_width(col)
        _overlay.draw_line(
            Vector2(x_offset, 0), Vector2(x_offset, _overlay.size.y), GRID_COLOR, 1.0
        )


static func _color_for_entity(entity_name: String) -> Color:
    ## Deterministic color from entity name using golden-angle hue distribution.
    var h = absi(entity_name.hash())
    var hue = fmod(float(h) * GOLDEN_ANGLE, 1.0)
    return Color.from_hsv(hue, 0.55, 0.8)


# ===========================================================================
# Panel resize
# ===========================================================================


func _on_resize_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        _resizing = event.pressed
    elif event is InputEventMouseMotion and _resizing:
        var vp_height = get_viewport_rect().size.y
        var new_height = vp_height - event.global_position.y
        new_height = clampf(new_height, 100.0, vp_height * 0.5)
        resizing.emit(new_height)
