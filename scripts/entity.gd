extends PanelContainer

signal selected(entity: Control)

var entity_name: String = ""
var attributes: Array[String] = []
var is_identifier: Array[bool] = []
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _is_selected: bool = false

const AttributeRowScene = preload("res://scenes/attribute_row.tscn")
const SELECTED_STYLE := preload("res://styles/entity_selected.tres")
const FLAT_LINEEDIT := preload("res://styles/lineedit_flat.tres")

@onready var drag_handle: PanelContainer = %DragHandle
@onready var name_edit: LineEdit = %NameEdit
@onready var attr_container: VBoxContainer = %AttrContainer
@onready var add_attr_button: Button = %AddAttrButton


func _ready() -> void:
    name_edit.text = entity_name
    name_edit.text_changed.connect(func(t): entity_name = t)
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


func _rebuild_attrs() -> void:
    for child in attr_container.get_children():
        child.queue_free()
    for i in range(attributes.size()):
        var row = AttributeRowScene.instantiate()
        attr_container.add_child(row)
        var idx = i
        row.setup(attributes[i], is_identifier[i])
        row.text_changed.connect(func(t): attributes[idx] = t)
        row.id_toggled.connect(func(): _toggle_identifier(idx))
        row.deleted.connect(func(): _remove_attribute(idx))


func _toggle_identifier(index: int) -> void:
    is_identifier[index] = not is_identifier[index]
    _rebuild_attrs()


func _remove_attribute(index: int) -> void:
    attributes.remove_at(index)
    is_identifier.remove_at(index)
    _rebuild_attrs()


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
        position += event.relative
        # Clamp within parent bounds
        var parent_size = get_parent_control().size
        position.x = clampf(position.x, -size.x + 20, parent_size.x - 20)
        position.y = clampf(position.y, -size.y + 20, parent_size.y - 20)


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
        set_selected(true)
        selected.emit(self)


func _input(event: InputEvent) -> void:
    if (
        event is InputEventMouseButton
        and event.button_index == MOUSE_BUTTON_LEFT
        and not event.pressed
    ):
        _dragging = false


func set_selected(value: bool) -> void:
    _is_selected = value
    if _is_selected:
        add_theme_stylebox_override("panel", SELECTED_STYLE)
    else:
        remove_theme_stylebox_override("panel")


func get_reading(rels: Array[Node2D] = []) -> String:
    var name = entity_name if entity_name != "" else "(unnamed)"
    var colored_name = "[color=#7ec8e3]%s[/color]" % name
    # Collect all remembered things (attributes + related entities)
    var remembered: Array[String] = []
    for i in range(attributes.size()):
        if attributes[i] != "":
            remembered.append("[color=#c3e88d]%s[/color]" % attributes[i])
    # Collect identity components
    var id_parts: Array[String] = []
    for i in range(attributes.size()):
        if attributes[i] != "" and is_identifier[i]:
            id_parts.append("[color=#c3e88d]%s[/color]" % attributes[i])
    # Collect related entities
    for rel in rels:
        if not is_instance_valid(rel):
            continue
        var other_name: String = ""
        var is_many: bool = false
        var my_end_mandatory: bool = false
        if rel.entity_a == self:
            other_name = rel.entity_b.entity_name
            is_many = rel.b_is_many
            my_end_mandatory = rel.a_is_mandatory
        elif rel.entity_b == self:
            other_name = rel.entity_a.entity_name
            is_many = rel.a_is_many
            my_end_mandatory = rel.b_is_mandatory
        else:
            continue
        if other_name == "":
            other_name = "(unnamed)"
        var display_name = _pluralize(other_name) if is_many else other_name
        remembered.append("[color=#7ec8e3]%s[/color]" % display_name)
        if my_end_mandatory:
            id_parts.append("[color=#7ec8e3]%s[/color]" % display_name)
    # Build bullet 1: what we remember
    var bullet1: String
    if remembered.is_empty():
        bullet1 = "About each %s, we remember nothing yet." % colored_name
    else:
        bullet1 = "About each %s, we remember %s." % [colored_name, _join_list(remembered)]
    # Build bullet 2: identity
    var bullet2: String = ""
    if id_parts.size() == 1:
        bullet2 = "\nEach %s is identified by %s." % [colored_name, id_parts[0]]
    elif id_parts.size() > 1:
        bullet2 = (
            "\nEach %s is identified by the combination of %s."
            % [colored_name, _join_list(id_parts)]
        )
    # Build alternate identity section
    var alternate: String = ""
    if id_parts.size() > 0:
        var plural_name = "[color=#7ec8e3]%s[/color]" % _pluralize(name)
        alternate = "\n[/ul]\n\nOr:\n[ul]"
        alternate += bullet1
        if id_parts.size() == 1:
            alternate += (
                "\nAbout each %s, we must remember %s." % [colored_name, _join_list(id_parts)]
            )
            alternate += "\nNo two %s can have the same %s." % [plural_name, id_parts[0]]
        else:
            alternate += (
                "\nAbout each %s, we must remember %s." % [colored_name, _join_list(id_parts)]
            )
            alternate += (
                "\nNo two %s can have the same values for %s."
                % [plural_name, _join_list_bare(id_parts)]
            )
            alternate += (
                "\nAny two %s can have the same values for any %d of %s."
                % [plural_name, id_parts.size() - 1, _join_list_bare(id_parts)]
            )
    return "[ul]%s%s%s[/ul]" % [bullet1, bullet2, alternate]


func _join_list(items: Array[String]) -> String:
    if items.size() == 1:
        return "its " + items[0]
    elif items.size() == 2:
        return "its " + items[0] + " and its " + items[1]
    else:
        var parts = items.slice(0, items.size() - 1)
        var last = items[items.size() - 1]
        return "its " + ", its ".join(parts) + ", and its " + last


func _join_list_bare(items: Array[String]) -> String:
    if items.size() == 1:
        return items[0]
    elif items.size() == 2:
        return items[0] + " and " + items[1]
    else:
        var parts = items.slice(0, items.size() - 1)
        var last = items[items.size() - 1]
        return ", ".join(parts) + ", and " + last


func refresh_visual() -> void:
    pass


static func _pluralize(word: String) -> String:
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
        # Consonant + y → ies (but vowel + y → just s)
        if before_y not in [97, 101, 105, 111, 117]:  # a, e, i, o, u
            return word.left(word.length() - 1) + "ies"
    return word + "s"
