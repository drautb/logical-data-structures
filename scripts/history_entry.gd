extends PanelContainer
## A single entry in the undo history panel.

signal clicked

const COLOR_ENTITY := "#5bc0de"
const COLOR_ATTR := "#8cd790"
const COLOR_IDENTITY := "#ffd700"
const BG_EVEN := Color(0.16, 0.16, 0.18, 1.0)
const BG_ODD := Color(0.13, 0.13, 0.15, 1.0)
const BG_CURRENT := Color(0.24, 0.2, 0.1, 1.0)

enum State { PAST, CURRENT, FUTURE }


func setup(description: String, state: State, row_index: int) -> void:
    var bg = StyleBoxFlat.new()
    bg.content_margin_left = 6.0
    bg.content_margin_right = 6.0
    bg.content_margin_top = 3.0
    bg.content_margin_bottom = 3.0
    match state:
        State.CURRENT:
            bg.bg_color = BG_CURRENT
        _:
            bg.bg_color = BG_EVEN if row_index % 2 == 0 else BG_ODD
    add_theme_stylebox_override("panel", bg)
    var label = $Label as RichTextLabel
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var desc = _colorize(description)
    match state:
        State.CURRENT:
            label.append_text("\u25b8 %s" % desc)
        State.FUTURE:
            label.append_text("[color=#666666]  %s[/color]" % desc)
        State.PAST:
            label.append_text("  %s" % desc)
    mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        clicked.emit()


static func _colorize(desc: String) -> String:
    var result = desc.replace("{e}", "[color=%s]" % COLOR_ENTITY).replace("{/e}", "[/color]")
    result = result.replace("{a}", "[color=%s]" % COLOR_ATTR).replace("{/a}", "[/color]")
    result = result.replace("identity", "[color=%s]identity[/color]" % COLOR_IDENTITY)
    return result
