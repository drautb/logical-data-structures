extends PanelContainer

signal selected(entity: Control)

var entity_name: String = ""
var attributes: Array[String] = []
var is_identifier: Array[bool] = []
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _is_selected: bool = false
var _rebuilding: bool = false

const AttributeRowScene = preload("res://scenes/attribute_row.tscn")
const SELECTED_STYLE := preload("res://styles/entity_selected.tres")
const FLAT_LINEEDIT := preload("res://styles/lineedit_flat.tres")

@onready var drag_handle: PanelContainer = %DragHandle
@onready var name_edit: LineEdit = %NameEdit
@onready var attr_container: VBoxContainer = %AttrContainer
@onready var add_attr_button: Button = %AddAttrButton


func _ready() -> void:
    name_edit.text = entity_name
    name_edit.text_changed.connect(
        func(t):
            entity_name = t
            _update_name_width()
    )
    _update_name_width()
    var _old_name := [""]
    name_edit.focus_entered.connect(
        func():
            _old_name[0] = entity_name
            EventBus.editing_started.emit()
    )
    name_edit.focus_exited.connect(
        func():
            if entity_name != _old_name[0]:
                if entity_name == "":
                    EventBus.checkpoint_requested.emit("Clear name {e}%s{/e}" % _old_name[0])
                elif _old_name[0] == "":
                    EventBus.checkpoint_requested.emit("Set name to {e}%s{/e}" % entity_name)
                else:
                    EventBus.checkpoint_requested.emit(
                        "Rename {e}%s{/e} to {e}%s{/e}" % [_old_name[0], entity_name]
                    )
                if _old_name[0] != "" and entity_name != "":
                    EventBus.entity_renamed.emit(_old_name[0], entity_name)
    )
    _style_lineedit(name_edit)
    add_attr_button.add_theme_color_override("font_color", Color.LIGHT_GREEN)
    add_attr_button.add_theme_color_override("font_hover_color", Color.GREEN)
    add_attr_button.pressed.connect(_add_attribute)
    _compact_button(add_attr_button)
    drag_handle.gui_input.connect(_on_drag_handle_input)
    var handle_style = StyleBoxFlat.new()
    handle_style.bg_color = Color(0.2, 0.2, 0.25, 1)
    handle_style.corner_radius_top_left = 3
    handle_style.corner_radius_top_right = 3
    drag_handle.add_theme_stylebox_override("panel", handle_style)


func _update_name_width() -> void:
    var font = name_edit.get_theme_font("font")
    var font_size = name_edit.get_theme_font_size("font_size")
    var text_width = font.get_string_size(entity_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
    name_edit.custom_minimum_size.x = maxf(120.0, text_width + 20.0)


func _compact_button(btn: Button) -> void:
    btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    var style = StyleBoxFlat.new()
    style.bg_color = Color(0.24, 0.24, 0.28, 1)
    style.content_margin_left = 4.0
    style.content_margin_right = 4.0
    style.content_margin_top = 1.0
    style.content_margin_bottom = 1.0
    style.corner_radius_top_left = 3
    style.corner_radius_top_right = 3
    style.corner_radius_bottom_right = 3
    style.corner_radius_bottom_left = 3
    btn.add_theme_stylebox_override("normal", style)
    btn.add_theme_stylebox_override("hover", style)
    btn.add_theme_stylebox_override("pressed", style)


func _style_lineedit(line: LineEdit) -> void:
    line.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
    var placeholder = line.placeholder_text
    line.focus_entered.connect(
        func():
            line.remove_theme_stylebox_override("normal")
            line.placeholder_text = ""
    )
    line.focus_exited.connect(
        func():
            line.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
            line.placeholder_text = placeholder
    )
    line.text_submitted.connect(func(_t): line.release_focus())


func _add_attribute() -> void:
    attributes.append("")
    is_identifier.append(false)
    _rebuild_attrs()
    var children = attr_container.get_children()
    if children.size() > 0:
        children[children.size() - 1].focus()
    EventBus.checkpoint_requested.emit("Add attribute to {e}%s{/e}" % entity_name)


func _rebuild_attrs() -> void:
    _rebuilding = true
    for child in attr_container.get_children():
        attr_container.remove_child(child)
        child.free()
    for i in range(attributes.size()):
        var row = AttributeRowScene.instantiate()
        attr_container.add_child(row)
        var idx = i
        row.setup(attributes[i], is_identifier[i])
        row.text_changed.connect(func(t): attributes[idx] = t)
        row.id_toggled.connect(func(): _toggle_identifier(idx))
        row.deleted.connect(func(): _remove_attribute(idx))
        row.move_up.connect(func(): _move_attribute(idx, -1))
        row.move_down.connect(func(): _move_attribute(idx, 1))
        var old_val := [attributes[i]]
        row.line_edit.focus_entered.connect(
            func():
                old_val[0] = attributes[idx] if idx < attributes.size() else ""
                EventBus.editing_started.emit()
        )
        row.line_edit.focus_exited.connect(
            func():
                if _rebuilding:
                    return
                var val = attributes[idx] if idx < attributes.size() else ""
                if val != old_val[0]:
                    if val == "":
                        EventBus.checkpoint_requested.emit("Clear attribute {a}%s{/a}" % old_val[0])
                    elif old_val[0] == "":
                        EventBus.checkpoint_requested.emit("Set attribute to {a}%s{/a}" % val)
                    else:
                        EventBus.checkpoint_requested.emit(
                            "Edit {a}%s{/a} to {a}%s{/a}" % [old_val[0], val]
                        )
                    if old_val[0] != "" and val != "":
                        EventBus.attribute_renamed.emit(entity_name, old_val[0], val)
        )
    _rebuilding = false


func _toggle_identifier(index: int) -> void:
    is_identifier[index] = not is_identifier[index]
    _rebuild_attrs()
    var attr_name = attributes[index] if attributes[index] != "" else "(unnamed)"
    if is_identifier[index]:
        EventBus.checkpoint_requested.emit(
            "{a}%s{/a} added to {e}%s{/e} identity" % [attr_name, entity_name]
        )
    else:
        EventBus.checkpoint_requested.emit(
            "{a}%s{/a} removed from {e}%s{/e} identity" % [attr_name, entity_name]
        )


func _remove_attribute(index: int) -> void:
    var removed_name = attributes[index] if attributes[index] != "" else "(empty)"
    attributes.remove_at(index)
    is_identifier.remove_at(index)
    _rebuild_attrs()
    EventBus.checkpoint_requested.emit(
        "Remove {a}%s{/a} from {e}%s{/e}" % [removed_name, entity_name]
    )


func _move_attribute(index: int, direction: int) -> void:
    var target = index + direction
    if target < 0 or target >= attributes.size():
        return
    var tmp_attr = attributes[index]
    attributes[index] = attributes[target]
    attributes[target] = tmp_attr
    var tmp_id = is_identifier[index]
    is_identifier[index] = is_identifier[target]
    is_identifier[target] = tmp_id
    _rebuild_attrs()
    EventBus.checkpoint_requested.emit("Reorder attributes on {e}%s{/e}" % entity_name)


func _on_drag_handle_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            _dragging = true
            _drag_offset = get_local_mouse_position()
            set_selected(true)
            selected.emit(self)
        else:
            _dragging = false
    elif event is InputEventMouseMotion and _dragging:
        position += event.relative / get_parent_control().scale.x


func _input(event: InputEvent) -> void:
    if (
        event is InputEventMouseButton
        and event.button_index == MOUSE_BUTTON_LEFT
        and not event.pressed
    ):
        if _dragging:
            EventBus.checkpoint_requested.emit("Move {e}%s{/e}" % entity_name)
        _dragging = false


func set_selected(value: bool) -> void:
    _is_selected = value
    if _is_selected:
        add_theme_stylebox_override("panel", SELECTED_STYLE)
    else:
        remove_theme_stylebox_override("panel")


func get_reading(rels: Array[Node2D] = []) -> String:
    var reading = ReadingGenerator.entity_reading(self, rels)
    var shape = ReadingGenerator.entity_shape(self, rels)
    if shape != "":
        reading += "\n\n[color=#aaaaaa]Shape: [/color][color=#b39ddb]%s[/color]" % shape
    return reading


func serialize() -> Dictionary:
    return {
        "name": entity_name,
        "position": {"x": position.x, "y": position.y},
        "attributes": attributes.duplicate(),
        "is_identifier": is_identifier.duplicate(),
    }


func deserialize(data: Dictionary) -> void:
    entity_name = data.get("name", "")
    position = Vector2(
        data.get("position", {}).get("x", 0),
        data.get("position", {}).get("y", 0),
    )
    var attrs = data.get("attributes", [])
    var ids = data.get("is_identifier", [])
    attributes.assign(attrs)
    is_identifier.assign(ids)
    name_edit.text = entity_name
    _rebuild_attrs()


func highlight_duplicates(duplicate_names: Dictionary) -> void:
    ## Applies or removes error highlighting on name/attribute fields.
    ## duplicate_names is a set (Dictionary with name -> true) of names that appear more than once.
    var error_style = StyleBoxFlat.new()
    error_style.bg_color = Color(0.6, 0.15, 0.15, 0.4)
    error_style.content_margin_left = 4.0
    error_style.content_margin_right = 4.0
    error_style.content_margin_top = 2.0
    error_style.content_margin_bottom = 2.0
    error_style.corner_radius_top_left = 2
    error_style.corner_radius_top_right = 2
    error_style.corner_radius_bottom_right = 2
    error_style.corner_radius_bottom_left = 2
    # Check entity name
    if entity_name != "" and entity_name.to_lower() in duplicate_names:
        name_edit.add_theme_stylebox_override("normal", error_style)
        name_edit.tooltip_text = (
            "Duplicate name: '%s' is used elsewhere in the diagram" % entity_name
        )
    else:
        name_edit.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
        name_edit.tooltip_text = ""
    # Check attribute names
    for row in attr_container.get_children():
        if not is_instance_valid(row):
            continue
        var le = row.line_edit as LineEdit
        var attr_text = le.text
        if attr_text != "" and attr_text.to_lower() in duplicate_names:
            le.add_theme_stylebox_override("normal", error_style)
            le.tooltip_text = "Duplicate name: '%s' is used elsewhere in the diagram" % attr_text
        else:
            le.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
            le.tooltip_text = ""
