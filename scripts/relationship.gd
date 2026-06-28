extends Node2D

## A visual relationship line between two entities.

var entity_a: Control
var entity_b: Control
var is_selected: bool = false

# Cardinality/optionality per end
var a_is_many: bool = false
var a_is_mandatory: bool = false
var b_is_many: bool = false
var b_is_mandatory: bool = false

# Verb phrases (optional)
var verb_a_to_b: String = ""  # e.g., "places" (A places B)
var verb_b_to_a: String = ""  # e.g., "is placed by" (B is placed by A)

var _label_a_to_b: LineEdit
var _label_b_to_a: LineEdit

const LINE_COLOR := Color(0.7, 0.7, 0.8)
const SELECTED_COLOR := Color(0.2, 0.7, 1.0)
const MANDATORY_COLOR := Color.GOLD
const LINE_WIDTH := 2.0
const HIT_DISTANCE := 8.0
const FOOT_LENGTH := 16.0
const FOOT_SPREAD := 10.0
const BAR_WIDTH := 10.0
const END_CLICK_DISTANCE := 40.0


func setup(a: Control, b: Control) -> void:
    entity_a = a
    entity_b = b
    entity_a.tree_exiting.connect(queue_free)
    entity_b.tree_exiting.connect(queue_free)
    _create_verb_labels()


func _create_verb_labels() -> void:
    var flat_style = StyleBoxEmpty.new()
    flat_style.content_margin_left = 2.0
    flat_style.content_margin_right = 2.0
    flat_style.content_margin_top = 1.0
    flat_style.content_margin_bottom = 1.0
    _label_a_to_b = LineEdit.new()
    _label_a_to_b.placeholder_text = "verb"
    _label_a_to_b.add_theme_font_size_override("font_size", 11)
    _label_a_to_b.add_theme_stylebox_override("normal", flat_style)
    _label_a_to_b.add_theme_stylebox_override("read_only", flat_style)
    _label_a_to_b.add_theme_color_override("font_color", Color(0.75, 0.85, 0.75))
    _label_a_to_b.add_theme_color_override("font_placeholder_color", Color(0.4, 0.4, 0.4))
    _label_a_to_b.custom_minimum_size = Vector2(40, 0)
    _label_a_to_b.expand_to_text_length = true
    _label_a_to_b.text_changed.connect(
        func(t):
            verb_a_to_b = t
            _notify_dirty()
    )
    _label_a_to_b.text_submitted.connect(func(_t): _label_a_to_b.release_focus())
    var _old_verb_a := [""]
    _label_a_to_b.focus_entered.connect(
        func():
            _old_verb_a[0] = verb_a_to_b
            EventBus.editing_started.emit()
    )
    _label_a_to_b.focus_exited.connect(
        func():
            if verb_a_to_b != _old_verb_a[0]:
                if verb_a_to_b == "":
                    EventBus.checkpoint_requested.emit("Remove verb {a}%s{/a}" % _old_verb_a[0])
                else:
                    EventBus.checkpoint_requested.emit("Set verb to {a}%s{/a}" % verb_a_to_b)
    )
    add_child(_label_a_to_b)
    _label_b_to_a = LineEdit.new()
    _label_b_to_a.placeholder_text = "verb"
    _label_b_to_a.add_theme_font_size_override("font_size", 11)
    _label_b_to_a.add_theme_stylebox_override("normal", flat_style)
    _label_b_to_a.add_theme_stylebox_override("read_only", flat_style)
    _label_b_to_a.add_theme_color_override("font_color", Color(0.75, 0.85, 0.75))
    _label_b_to_a.add_theme_color_override("font_placeholder_color", Color(0.4, 0.4, 0.4))
    _label_b_to_a.custom_minimum_size = Vector2(40, 0)
    _label_b_to_a.expand_to_text_length = true
    _label_b_to_a.text_changed.connect(
        func(t):
            verb_b_to_a = t
            _notify_dirty()
    )
    _label_b_to_a.text_submitted.connect(func(_t): _label_b_to_a.release_focus())
    var _old_verb_b := [""]
    _label_b_to_a.focus_entered.connect(
        func():
            _old_verb_b[0] = verb_b_to_a
            EventBus.editing_started.emit()
    )
    _label_b_to_a.focus_exited.connect(
        func():
            if verb_b_to_a != _old_verb_b[0]:
                if verb_b_to_a == "":
                    EventBus.checkpoint_requested.emit("Remove verb {a}%s{/a}" % _old_verb_b[0])
                else:
                    EventBus.checkpoint_requested.emit("Set verb to {a}%s{/a}" % verb_b_to_a)
    )
    add_child(_label_b_to_a)


func _process(_delta: float) -> void:
    queue_redraw()
    _update_label_positions()


func _draw() -> void:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return
    var from = to_local(_get_edge_point(entity_a, entity_b))
    var to = to_local(_get_edge_point(entity_b, entity_a))
    var color = SELECTED_COLOR if is_selected else LINE_COLOR
    draw_line(from, to, color, LINE_WIDTH)
    # Draw end markers
    # inward_dir points from the edge toward the center of the line
    var dir_a_to_b = (to - from).normalized()
    _draw_end_markers(from, dir_a_to_b, a_is_many, a_is_mandatory, color)
    _draw_end_markers(to, -dir_a_to_b, b_is_many, b_is_mandatory, color)
    # Debug: show clickable areas if enabled
    if EventBus.show_zones:
        draw_arc(from, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)
        draw_arc(to, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)


func _draw_end_markers(
    point: Vector2, inward_dir: Vector2, is_many: bool, is_mandatory: bool, color: Color
) -> void:
    var perp = Vector2(-inward_dir.y, inward_dir.x)
    # Markers draw outward from point (toward the line center)
    if is_many:
        # Crow's foot: three lines from a base point fanning toward the entity edge
        var base = point + inward_dir * FOOT_LENGTH
        draw_line(base, point + perp * FOOT_SPREAD, color, LINE_WIDTH)
        draw_line(base, point, color, LINE_WIDTH)
        draw_line(base, point - perp * FOOT_SPREAD, color, LINE_WIDTH)
    if is_mandatory:
        # Bar perpendicular to the line, offset inward from edge
        var bar_offset = FOOT_LENGTH + 8.0
        var bar_center = point + inward_dir * bar_offset
        draw_line(
            bar_center + perp * BAR_WIDTH,
            bar_center - perp * BAR_WIDTH,
            MANDATORY_COLOR,
            LINE_WIDTH,
        )


func handle_click(global_pos: Vector2, button: int) -> String:
    ## Returns a description if handled, empty string if not.
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return ""
    var from = _get_edge_point(entity_a, entity_b)
    var to = _get_edge_point(entity_b, entity_a)
    var near_a = global_pos.distance_to(from) <= END_CLICK_DISTANCE
    var near_b = global_pos.distance_to(to) <= END_CLICK_DISTANCE
    if not near_a and not near_b:
        return ""
    var name_a = entity_a.entity_name if entity_a.entity_name != "" else "(unnamed)"
    var name_b = entity_b.entity_name if entity_b.entity_name != "" else "(unnamed)"
    if button == MOUSE_BUTTON_LEFT:
        if near_a:
            a_is_many = not a_is_many
            if a_is_many:
                return "{e}%s{/e} to {e}%s{/e} changed to many" % [name_a, name_b]
            else:
                return "{e}%s{/e} to {e}%s{/e} changed to single" % [name_a, name_b]
        else:
            b_is_many = not b_is_many
            if b_is_many:
                return "{e}%s{/e} to {e}%s{/e} changed to many" % [name_b, name_a]
            else:
                return "{e}%s{/e} to {e}%s{/e} changed to single" % [name_b, name_a]
    elif button == MOUSE_BUTTON_RIGHT:
        if near_a:
            a_is_mandatory = not a_is_mandatory
            if a_is_mandatory:
                return "{e}%s{/e} added to {e}%s{/e} identity" % [name_b, name_a]
            else:
                return "{e}%s{/e} removed from {e}%s{/e} identity" % [name_b, name_a]
        else:
            b_is_mandatory = not b_is_mandatory
            if b_is_mandatory:
                return "{e}%s{/e} added to {e}%s{/e} identity" % [name_a, name_b]
            else:
                return "{e}%s{/e} removed from {e}%s{/e} identity" % [name_a, name_b]
    return ""


func hit_test(global_pos: Vector2) -> bool:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return false
    var from = _get_edge_point(entity_a, entity_b)
    var to = _get_edge_point(entity_b, entity_a)
    return _point_to_segment_distance(global_pos, from, to) <= HIT_DISTANCE


func _get_edge_point(source: Control, target: Control) -> Vector2:
    var source_rect = source.get_global_rect()
    var target_rect = target.get_global_rect()
    var source_center = source_rect.get_center()
    var target_center = target_rect.get_center()
    var dir = (target_center - source_center).normalized()
    var points: Array[Vector2] = []
    if dir.x != 0:
        var t = (source_rect.position.x - source_center.x) / dir.x
        if t > 0:
            var p = source_center + dir * t
            if p.y >= source_rect.position.y and p.y <= source_rect.end.y:
                points.append(p)
        t = (source_rect.end.x - source_center.x) / dir.x
        if t > 0:
            var p = source_center + dir * t
            if p.y >= source_rect.position.y and p.y <= source_rect.end.y:
                points.append(p)
    if dir.y != 0:
        var t = (source_rect.position.y - source_center.y) / dir.y
        if t > 0:
            var p = source_center + dir * t
            if p.x >= source_rect.position.x and p.x <= source_rect.end.x:
                points.append(p)
        t = (source_rect.end.y - source_center.y) / dir.y
        if t > 0:
            var p = source_center + dir * t
            if p.x >= source_rect.position.x and p.x <= source_rect.end.x:
                points.append(p)
    if points.is_empty():
        return source_center
    var best = points[0]
    for p in points:
        if p.distance_to(source_center) < best.distance_to(source_center):
            best = p
    return best


func _point_to_segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
    var ab = b - a
    var ap = point - a
    var t = clampf(ap.dot(ab) / ab.dot(ab), 0.0, 1.0)
    var closest = a + ab * t
    return point.distance_to(closest)


func set_selected(value: bool) -> void:
    is_selected = value


func _notify_dirty() -> void:
    EventBus.diagram_changed.emit()


func _update_label_positions() -> void:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return
    var from = to_local(_get_edge_point(entity_a, entity_b))
    var to = to_local(_get_edge_point(entity_b, entity_a))
    var dir = (to - from).normalized()
    # Right-hand perpendicular (clockwise 90°): right/top side when traveling A→B
    var perp_right = Vector2(-dir.y, dir.x)
    var gap = 4.0
    var angle = dir.angle()
    # A→B label at 25%
    var pos_a = from + (to - from) * 0.20
    var clear_a = (
        (_label_a_to_b.size.x / 2.0) * absf(sin(angle))
        + (_label_a_to_b.size.y / 2.0) * absf(cos(angle))
    )
    var offset_a = perp_right * (gap + clear_a)
    _label_a_to_b.position = (
        pos_a + offset_a - Vector2(_label_a_to_b.size.x / 2.0, _label_a_to_b.size.y / 2.0)
    )
    # B→A label at 75%
    var pos_b = from + (to - from) * 0.80
    var clear_b = (
        (_label_b_to_a.size.x / 2.0) * absf(sin(angle))
        + (_label_b_to_a.size.y / 2.0) * absf(cos(angle))
    )
    var offset_b = -perp_right * (gap + clear_b)
    _label_b_to_a.position = (
        pos_b + offset_b - Vector2(_label_b_to_a.size.x / 2.0, _label_b_to_a.size.y / 2.0)
    )
    # Sync text from variable to label
    if not _label_a_to_b.has_focus():
        _label_a_to_b.set_block_signals(true)
        _label_a_to_b.text = verb_a_to_b
        _label_a_to_b.set_block_signals(false)
    if not _label_b_to_a.has_focus():
        _label_b_to_a.set_block_signals(true)
        _label_b_to_a.text = verb_b_to_a
        _label_b_to_a.set_block_signals(false)
    # Show/hide empty labels based on toggle
    var show_empty = EventBus.show_verb_labels
    _label_a_to_b.visible = verb_a_to_b != "" or show_empty or _label_a_to_b.has_focus()
    _label_b_to_a.visible = verb_b_to_a != "" or show_empty or _label_b_to_a.has_focus()


func serialize(entity_map: Dictionary) -> Dictionary:
    return {
        "entity_a_index": entity_map[entity_a],
        "entity_b_index": entity_map[entity_b],
        "a_is_many": a_is_many,
        "a_is_mandatory": a_is_mandatory,
        "b_is_many": b_is_many,
        "b_is_mandatory": b_is_mandatory,
        "verb_a_to_b": verb_a_to_b,
        "verb_b_to_a": verb_b_to_a,
    }


func deserialize(data: Dictionary) -> void:
    a_is_many = data.get("a_is_many", false)
    a_is_mandatory = data.get("a_is_mandatory", false)
    b_is_many = data.get("b_is_many", false)
    b_is_mandatory = data.get("b_is_mandatory", false)
    verb_a_to_b = data.get("verb_a_to_b", "")
    verb_b_to_a = data.get("verb_b_to_a", "")
    _label_a_to_b.set_block_signals(true)
    _label_b_to_a.set_block_signals(true)
    _label_a_to_b.text = verb_a_to_b
    _label_b_to_a.text = verb_b_to_a
    _label_a_to_b.set_block_signals(false)
    _label_b_to_a.set_block_signals(false)
