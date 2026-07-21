extends PanelContainer

signal selected(note: Control)

var note_text: String = ""
var note_size: Vector2 = Vector2(180, 120)
var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _resizing: bool = false
var _resize_start_size: Vector2 = Vector2.ZERO
var _resize_start_mouse: Vector2 = Vector2.ZERO
var _is_selected: bool = false

const NOTE_BG_COLOR := Color(0.35, 0.30, 0.10, 1.0)
const NOTE_HANDLE_COLOR := Color(0.45, 0.38, 0.12, 1.0)
const RESIZE_HANDLE_SIZE := 14.0

@onready var drag_handle: PanelContainer = %DragHandle
@onready var text_edit: TextEdit = %TextEdit
var resize_corner: Control

var _text_before_edit: String = ""


func _ready() -> void:
    custom_minimum_size = note_size
    size = note_size
    text_edit.text = note_text
    text_edit.scroll_fit_content_height = true
    text_edit.text_changed.connect(_on_text_changed)
    text_edit.focus_entered.connect(_on_text_focus_entered)
    text_edit.focus_exited.connect(_on_text_focus_exited)
    drag_handle.gui_input.connect(_on_drag_handle_input)
    _create_resize_corner()
    _apply_note_style()


func _create_resize_corner() -> void:
    resize_corner = Control.new()
    resize_corner.mouse_filter = Control.MOUSE_FILTER_STOP
    resize_corner.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
    resize_corner.set_meta("_edit_layout_mode", 0)
    add_child(resize_corner, false, Node.INTERNAL_MODE_FRONT)
    resize_corner.gui_input.connect(_on_resize_corner_input)


func _notification(what: int) -> void:
    if what == NOTIFICATION_RESIZED and resize_corner:
        resize_corner.position = Vector2(size.x - RESIZE_HANDLE_SIZE, size.y - RESIZE_HANDLE_SIZE)
        resize_corner.size = Vector2(RESIZE_HANDLE_SIZE, RESIZE_HANDLE_SIZE)


func _apply_note_style() -> void:
    var panel_style = StyleBoxFlat.new()
    panel_style.bg_color = NOTE_BG_COLOR
    panel_style.corner_radius_top_left = 4
    panel_style.corner_radius_top_right = 4
    panel_style.corner_radius_bottom_right = 4
    panel_style.corner_radius_bottom_left = 4
    add_theme_stylebox_override("panel", panel_style)

    var handle_style = StyleBoxFlat.new()
    handle_style.bg_color = NOTE_HANDLE_COLOR
    handle_style.corner_radius_top_left = 3
    handle_style.corner_radius_top_right = 3
    drag_handle.add_theme_stylebox_override("panel", handle_style)

    var text_style = StyleBoxFlat.new()
    text_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
    text_edit.add_theme_stylebox_override("normal", text_style)
    text_edit.add_theme_stylebox_override("focus", text_style)
    text_edit.add_theme_stylebox_override("read_only", text_style)
    text_edit.add_theme_color_override("font_color", Color(0.95, 0.90, 0.70, 1.0))
    text_edit.add_theme_color_override("font_placeholder_color", Color(0.7, 0.65, 0.45, 0.6))


func _on_text_focus_entered() -> void:
    _text_before_edit = note_text
    EventBus.editing_started.emit()


func _on_text_focus_exited() -> void:
    note_text = text_edit.text
    if note_text.strip_edges() != _text_before_edit.strip_edges():
        EventBus.checkpoint_requested.emit("Edit note")


func _on_text_changed() -> void:
    note_text = text_edit.text
    _auto_grow()


func _auto_grow() -> void:
    await get_tree().process_frame
    var content_height = text_edit.get_content_height() + 40
    if content_height > note_size.y:
        note_size.y = content_height
        custom_minimum_size = note_size
        size = note_size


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
            EventBus.checkpoint_requested.emit("Move note")
        _dragging = false
        if _resizing:
            _resizing = false
            EventBus.checkpoint_requested.emit("Resize note")


func _on_resize_corner_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            _resizing = true
            _resize_start_size = size
            _resize_start_mouse = get_global_mouse_position()
            set_selected(true)
            selected.emit(self)
        else:
            _resizing = false
    elif event is InputEventMouseMotion and _resizing:
        var delta = (
            (get_global_mouse_position() - _resize_start_mouse) / get_parent_control().scale.x
        )
        var new_size = _resize_start_size + delta
        new_size.x = maxf(new_size.x, 100.0)
        new_size.y = maxf(new_size.y, 60.0)
        note_size = new_size
        custom_minimum_size = note_size
        size = note_size


func set_selected(value: bool) -> void:
    _is_selected = value
    if _is_selected:
        var selected_style = StyleBoxFlat.new()
        selected_style.bg_color = NOTE_BG_COLOR
        selected_style.border_width_left = 2
        selected_style.border_width_top = 2
        selected_style.border_width_right = 2
        selected_style.border_width_bottom = 2
        selected_style.border_color = Color(0.3, 0.65, 1, 1)
        selected_style.corner_radius_top_left = 4
        selected_style.corner_radius_top_right = 4
        selected_style.corner_radius_bottom_right = 4
        selected_style.corner_radius_bottom_left = 4
        add_theme_stylebox_override("panel", selected_style)
    else:
        _apply_note_style()


func serialize() -> Dictionary:
    return {
        "text": note_text.strip_edges(),
        "position": {"x": position.x, "y": position.y},
        "size": {"w": note_size.x, "h": note_size.y},
    }


func deserialize(data: Dictionary) -> void:
    note_text = data.get("text", "")
    position = Vector2(
        data.get("position", {}).get("x", 0),
        data.get("position", {}).get("y", 0),
    )
    var sz = data.get("size", {})
    note_size = Vector2(sz.get("w", 180), sz.get("h", 120))
    custom_minimum_size = note_size
    size = note_size
    text_edit.text = note_text
