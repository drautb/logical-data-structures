extends HBoxContainer

signal text_changed(new_text: String)
signal id_toggled
signal deleted
signal move_up
signal move_down

var is_id: bool = false

@onready var line_edit: LineEdit = %LineEdit
@onready var id_button: Button = %IdButton
@onready var delete_button: Button = %DeleteButton
@onready var move_up_button: Button = %MoveUpButton
@onready var move_down_button: Button = %MoveDownButton

const FLAT_LINEEDIT := preload("res://styles/lineedit_flat.tres")
const BTN_SIZE := Vector2(20, 20)


func setup(text: String, identifier: bool) -> void:
    is_id = identifier
    line_edit.text = text
    _update_id_style()
    if is_id:
        _create_underline()


func _ready() -> void:
    line_edit.text_changed.connect(func(t): text_changed.emit(t))
    id_button.pressed.connect(func(): id_toggled.emit())
    delete_button.pressed.connect(func(): deleted.emit())
    move_up_button.pressed.connect(func(): move_up.emit())
    move_down_button.pressed.connect(func(): move_down.emit())
    _style_lineedit()
    _color_button(delete_button, Color.INDIAN_RED)
    _compact_button(id_button)
    _compact_button(delete_button)
    _compact_button(move_up_button)
    _compact_button(move_down_button)
    move_up_button.add_theme_font_size_override("font_size", 7)
    move_down_button.add_theme_font_size_override("font_size", 7)
    id_button.custom_minimum_size = BTN_SIZE
    id_button.add_theme_font_size_override("font_size", 10)
    delete_button.custom_minimum_size = BTN_SIZE


func focus() -> void:
    line_edit.grab_focus()


func _style_lineedit() -> void:
    line_edit.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
    var placeholder = line_edit.placeholder_text
    line_edit.focus_entered.connect(
        func():
            line_edit.remove_theme_stylebox_override("normal")
            line_edit.placeholder_text = ""
    )
    line_edit.focus_exited.connect(
        func():
            line_edit.add_theme_stylebox_override("normal", FLAT_LINEEDIT)
            line_edit.placeholder_text = placeholder
    )
    line_edit.text_submitted.connect(func(_t): line_edit.release_focus())


func _color_button(btn: Button, color: Color) -> void:
    btn.add_theme_color_override("font_color", color)
    btn.add_theme_color_override("font_hover_color", color.lightened(0.3))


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


func _update_id_style() -> void:
    var color = Color.GOLD if is_id else Color(0.5, 0.5, 0.5)
    id_button.add_theme_color_override("font_color", color)
    id_button.add_theme_color_override("font_hover_color", color.lightened(0.3))


func _create_underline() -> void:
    var underline = ColorRect.new()
    underline.name = "Underline"
    underline.color = Color.GOLD
    underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
    line_edit.add_child(underline)
    var update = func():
        var font = line_edit.get_theme_font("font")
        var font_size = line_edit.get_theme_font_size("font_size")
        var text_w = (
            font.get_string_size(line_edit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
        )
        if text_w < 4.0:
            text_w = 30.0
        underline.position = Vector2(roundf(6.0), roundf(line_edit.size.y - 3.0))
        underline.size = Vector2(roundf(text_w), 1.0)
    line_edit.text_changed.connect(func(_t): update.call())
    line_edit.resized.connect(update)
    line_edit.ready.connect(update)
