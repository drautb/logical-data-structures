extends Node2D

## A visual relationship line between two entities.

var entity_a: Control
var entity_b: Control
var is_selected: bool = false

# Cardinality per end: UNKNOWN=0, ONE=1, MANY=2
enum Cardinality { UNKNOWN = 0, ONE = 1, MANY = 2 }

var a_cardinality: int = Cardinality.UNKNOWN
var a_is_mandatory: bool = false
var b_cardinality: int = Cardinality.UNKNOWN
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
const REFLEXIVE_OFFSET := 40.0  # Distance the loop extends from entity edge
const REFLEXIVE_SPREAD := 30.0  # Vertical distance between the two stubs
const PARALLEL_SPACING := 20.0  # Perpendicular offset between parallel lines


func is_reflexive() -> bool:
    return entity_a == entity_b


static func _cardinality_label(c: int) -> String:
    match c:
        Cardinality.UNKNOWN:
            return "unknown"
        Cardinality.ONE:
            return "one"
        Cardinality.MANY:
            return "many"
    return ""


func _get_reflexive_side() -> int:
    ## Returns 0=right, 1=bottom, 2=left, 3=top based on fewest connections on that side.
    if not is_instance_valid(entity_a):
        return 0
    var rect = entity_a.get_global_rect()
    var center = rect.get_center()
    var side_counts = [0, 0, 0, 0]  # right, bottom, left, top
    # Count other relationships by which side they exit from
    var parent = get_parent()
    if parent:
        for child in parent.get_children():
            if child == self or not (child is Node2D) or not child.has_method("hit_test"):
                continue
            if not is_instance_valid(child.entity_a) or not is_instance_valid(child.entity_b):
                continue
            var other: Control = null
            if child.entity_a == entity_a and child.entity_b != entity_a:
                other = child.entity_b
            elif child.entity_b == entity_a and child.entity_a != entity_a:
                other = child.entity_a
            else:
                continue
            var other_center = other.get_global_rect().get_center()
            var diff = other_center - center
            if absf(diff.x) > absf(diff.y):
                if diff.x > 0:
                    side_counts[0] += 1  # right
                else:
                    side_counts[2] += 1  # left
            else:
                if diff.y > 0:
                    side_counts[1] += 1  # bottom
                else:
                    side_counts[3] += 1  # top
    # Pick side with fewest connections (prefer right > bottom > left > top)
    var min_count = side_counts[0]
    var best_side = 0
    var preference = [0, 1, 2, 3]
    for side in preference:
        if side_counts[side] < min_count:
            min_count = side_counts[side]
            best_side = side
    return best_side


func _get_reflexive_points() -> Array[Vector2]:
    ## Returns [endpoint_a, corner1, corner2, endpoint_b] in global coords for reflexive drawing.
    var rect = entity_a.get_global_rect()
    var center = rect.get_center()
    var side = _get_reflexive_side()
    var stub_a: Vector2
    var stub_b: Vector2
    var corner_a: Vector2
    var corner_b: Vector2
    match side:
        0:  # right
            stub_a = Vector2(rect.end.x, center.y - REFLEXIVE_SPREAD)
            stub_b = Vector2(rect.end.x, center.y + REFLEXIVE_SPREAD)
            corner_a = Vector2(rect.end.x + REFLEXIVE_OFFSET, center.y - REFLEXIVE_SPREAD)
            corner_b = Vector2(rect.end.x + REFLEXIVE_OFFSET, center.y + REFLEXIVE_SPREAD)
        1:  # bottom
            stub_a = Vector2(center.x - REFLEXIVE_SPREAD, rect.end.y)
            stub_b = Vector2(center.x + REFLEXIVE_SPREAD, rect.end.y)
            corner_a = Vector2(center.x - REFLEXIVE_SPREAD, rect.end.y + REFLEXIVE_OFFSET)
            corner_b = Vector2(center.x + REFLEXIVE_SPREAD, rect.end.y + REFLEXIVE_OFFSET)
        2:  # left
            stub_a = Vector2(rect.position.x, center.y - REFLEXIVE_SPREAD)
            stub_b = Vector2(rect.position.x, center.y + REFLEXIVE_SPREAD)
            corner_a = Vector2(rect.position.x - REFLEXIVE_OFFSET, center.y - REFLEXIVE_SPREAD)
            corner_b = Vector2(rect.position.x - REFLEXIVE_OFFSET, center.y + REFLEXIVE_SPREAD)
        3:  # top
            stub_a = Vector2(center.x - REFLEXIVE_SPREAD, rect.position.y)
            stub_b = Vector2(center.x + REFLEXIVE_SPREAD, rect.position.y)
            corner_a = Vector2(center.x - REFLEXIVE_SPREAD, rect.position.y - REFLEXIVE_OFFSET)
            corner_b = Vector2(center.x + REFLEXIVE_SPREAD, rect.position.y - REFLEXIVE_OFFSET)
    return [stub_a, corner_a, corner_b, stub_b] as Array[Vector2]


func _get_parallel_offset() -> float:
    ## Returns the perpendicular offset for this line among parallel siblings.
    ## Distributes lines evenly across the shorter entity edge.
    if is_reflexive():
        return 0.0
    var parent = get_parent()
    if not parent:
        return 0.0
    var siblings: Array = []
    for child in parent.get_children():
        if not (child is Node2D) or not child.has_method("is_reflexive"):
            continue
        if child.is_reflexive():
            continue
        if not is_instance_valid(child.entity_a) or not is_instance_valid(child.entity_b):
            continue
        if (
            (child.entity_a == entity_a and child.entity_b == entity_b)
            or (child.entity_a == entity_b and child.entity_b == entity_a)
        ):
            siblings.append(child)
    if siblings.size() <= 1:
        return 0.0
    var my_index = siblings.find(self)
    if my_index == -1:
        return 0.0
    # Calculate available span: use shorter entity edge perpendicular to line direction
    var center_a = entity_a.get_global_rect().get_center()
    var center_b = entity_b.get_global_rect().get_center()
    var dir = (center_b - center_a).normalized()
    var perp = Vector2(-dir.y, dir.x)
    # Find the perpendicular extent of both entities
    var size_a = entity_a.size
    var size_b = entity_b.size
    var span_a = absf(perp.x) * size_a.x + absf(perp.y) * size_a.y
    var span_b = absf(perp.x) * size_b.x + absf(perp.y) * size_b.y
    var available_span = minf(span_a, span_b)  # Use full edge span
    # Distribute evenly: n+1 gaps for n lines
    var n = siblings.size()
    var spacing = available_span / (n + 1)
    var center_offset = (n - 1) / 2.0
    return (my_index - center_offset) * spacing


func _get_offset_endpoints() -> Array[Vector2]:
    ## Returns [from, to] with parallel offset applied.
    var from = _get_edge_point(entity_a, entity_b)
    var to = _get_edge_point(entity_b, entity_a)
    var offset = _get_parallel_offset()
    if offset != 0.0:
        var dir = (to - from).normalized()
        var perp = Vector2(-dir.y, dir.x)
        from += perp * offset
        to += perp * offset
    return [from, to] as Array[Vector2]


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


var _last_pos_a: Vector2 = Vector2.ZERO
var _last_pos_b: Vector2 = Vector2.ZERO
var _last_size_a: Vector2 = Vector2.ZERO


func _process(_delta: float) -> void:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return
    var pos_a = entity_a.position
    var pos_b = entity_b.position
    var size_a = entity_a.size
    if pos_a != _last_pos_a or pos_b != _last_pos_b or size_a != _last_size_a:
        _last_pos_a = pos_a
        _last_pos_b = pos_b
        _last_size_a = size_a
        queue_redraw()
        _update_label_positions()


func _draw() -> void:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return
    var color = SELECTED_COLOR if is_selected else LINE_COLOR
    if is_reflexive():
        _draw_reflexive(color)
    else:
        _draw_normal(color)


func _draw_normal(color: Color) -> void:
    var pts = _get_offset_endpoints()
    var from = to_local(pts[0])
    var to = to_local(pts[1])
    draw_line(from, to, color, LINE_WIDTH)
    var dir_a_to_b = (to - from).normalized()
    _draw_end_markers(from, dir_a_to_b, a_cardinality, a_is_mandatory, color)
    _draw_end_markers(to, -dir_a_to_b, b_cardinality, b_is_mandatory, color)
    if EventBus.show_zones:
        draw_arc(from, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)
        draw_arc(to, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)


func _draw_reflexive(color: Color) -> void:
    var pts = _get_reflexive_points()
    var a = to_local(pts[0])
    var ca = to_local(pts[1])
    var cb = to_local(pts[2])
    var b = to_local(pts[3])
    # Draw 3 segments: stub_a → corner_a, corner_a → corner_b, corner_b → stub_b
    draw_line(a, ca, color, LINE_WIDTH)
    draw_line(ca, cb, color, LINE_WIDTH)
    draw_line(cb, b, color, LINE_WIDTH)
    # End markers — direction points inward (from edge toward loop)
    var dir_a = (ca - a).normalized()
    var dir_b = (cb - b).normalized()
    _draw_end_markers(a, dir_a, a_cardinality, a_is_mandatory, color)
    _draw_end_markers(b, dir_b, b_cardinality, b_is_mandatory, color)
    if EventBus.show_zones:
        draw_arc(a, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)
        draw_arc(b, END_CLICK_DISTANCE, 0, TAU, 32, Color(1, 1, 1, 0.15), 1.0)


func _draw_end_markers(
    point: Vector2, inward_dir: Vector2, cardinality: int, is_mandatory: bool, color: Color
) -> void:
    var perp = Vector2(-inward_dir.y, inward_dir.x)
    # Markers draw outward from point (toward the line center)
    match cardinality:
        Cardinality.MANY:
            # Crow's foot: three lines from a base point fanning toward the entity edge
            var base = point + inward_dir * FOOT_LENGTH
            draw_line(base, point + perp * FOOT_SPREAD, color, LINE_WIDTH)
            draw_line(base, point, color, LINE_WIDTH)
            draw_line(base, point - perp * FOOT_SPREAD, color, LINE_WIDTH)
        Cardinality.UNKNOWN:
            # Question mark drawn to the side of the line at the endpoint
            var q_pos = point + inward_dir * (FOOT_LENGTH * 0.5)
            var q_offset = perp * 12.0
            draw_string(
                ThemeDB.fallback_font,
                q_pos + q_offset - Vector2(4, -5),
                "?",
                HORIZONTAL_ALIGNMENT_LEFT,
                -1,
                14,
                color,
            )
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
    var from: Vector2
    var to: Vector2
    if is_reflexive():
        var pts = _get_reflexive_points()
        from = pts[0]
        to = pts[3]
    else:
        var pts = _get_offset_endpoints()
        from = pts[0]
        to = pts[1]
    var near_a = global_pos.distance_to(from) <= END_CLICK_DISTANCE
    var near_b = global_pos.distance_to(to) <= END_CLICK_DISTANCE
    if not near_a and not near_b:
        return ""
    var name_a = entity_a.entity_name if entity_a.entity_name != "" else "(unnamed)"
    var name_b = entity_b.entity_name if entity_b.entity_name != "" else "(unnamed)"
    if button == MOUSE_BUTTON_LEFT:
        if near_a:
            a_cardinality = (a_cardinality + 1) % 3
            return (
                "{e}%s{/e} to {e}%s{/e} changed to %s"
                % [name_a, name_b, _cardinality_label(a_cardinality)]
            )
        else:
            b_cardinality = (b_cardinality + 1) % 3
            return (
                "{e}%s{/e} to {e}%s{/e} changed to %s"
                % [name_b, name_a, _cardinality_label(b_cardinality)]
            )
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
    if is_reflexive():
        var pts = _get_reflexive_points()
        return (
            _point_to_segment_distance(global_pos, pts[0], pts[1]) <= HIT_DISTANCE
            or _point_to_segment_distance(global_pos, pts[1], pts[2]) <= HIT_DISTANCE
            or _point_to_segment_distance(global_pos, pts[2], pts[3]) <= HIT_DISTANCE
        )
    var pts = _get_offset_endpoints()
    return _point_to_segment_distance(global_pos, pts[0], pts[1]) <= HIT_DISTANCE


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
    queue_redraw()
    # Redraw siblings so parallel offsets stay consistent
    _redraw_siblings()


func _redraw_siblings() -> void:
    var parent = get_parent()
    if not parent or is_reflexive():
        return
    for child in parent.get_children():
        if child == self:
            continue
        if not (child is Node2D) or not child.has_method("is_reflexive"):
            continue
        if child.is_reflexive():
            continue
        if not is_instance_valid(child.entity_a) or not is_instance_valid(child.entity_b):
            continue
        if (
            (child.entity_a == entity_a and child.entity_b == entity_b)
            or (child.entity_a == entity_b and child.entity_b == entity_a)
        ):
            child.queue_redraw()


func _notify_dirty() -> void:
    EventBus.diagram_changed.emit()


func _update_label_positions() -> void:
    if not is_instance_valid(entity_a) or not is_instance_valid(entity_b):
        return
    if is_reflexive():
        _update_label_positions_reflexive()
    else:
        _update_label_positions_normal()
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


func _update_label_positions_normal() -> void:
    var pts = _get_offset_endpoints()
    var from = to_local(pts[0])
    var to = to_local(pts[1])
    var dir = (to - from).normalized()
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


func _update_label_positions_reflexive() -> void:
    var pts = _get_reflexive_points()
    var a = to_local(pts[0])
    var ca = to_local(pts[1])
    var cb = to_local(pts[2])
    var b = to_local(pts[3])
    # A label on first stub (midpoint of stub_a → corner_a)
    var mid_a = (a + ca) / 2.0
    var stub_dir_a = (ca - a).normalized()
    var perp_a = Vector2(-stub_dir_a.y, stub_dir_a.x)
    _label_a_to_b.position = (
        mid_a + perp_a * 12.0 - Vector2(_label_a_to_b.size.x / 2.0, _label_a_to_b.size.y / 2.0)
    )
    # B label on second stub (midpoint of corner_b → stub_b)
    var mid_b = (cb + b) / 2.0
    var stub_dir_b = (b - cb).normalized()
    var perp_b = Vector2(-stub_dir_b.y, stub_dir_b.x)
    _label_b_to_a.position = (
        mid_b - perp_b * 12.0 - Vector2(_label_b_to_a.size.x / 2.0, _label_b_to_a.size.y / 2.0)
    )


func serialize(entity_map: Dictionary) -> Dictionary:
    return {
        "entity_a_index": entity_map[entity_a],
        "entity_b_index": entity_map[entity_b],
        "a_cardinality": a_cardinality,
        "a_is_mandatory": a_is_mandatory,
        "b_cardinality": b_cardinality,
        "b_is_mandatory": b_is_mandatory,
        "verb_a_to_b": verb_a_to_b,
        "verb_b_to_a": verb_b_to_a,
    }


func deserialize(data: Dictionary) -> void:
    # Backward compatible: old bool a_is_many → new int a_cardinality
    if data.has("a_cardinality"):
        a_cardinality = data["a_cardinality"]
    elif data.has("a_is_many"):
        a_cardinality = Cardinality.MANY if data["a_is_many"] else Cardinality.ONE
    if data.has("b_cardinality"):
        b_cardinality = data["b_cardinality"]
    elif data.has("b_is_many"):
        b_cardinality = Cardinality.MANY if data["b_is_many"] else Cardinality.ONE
    a_is_mandatory = data.get("a_is_mandatory", false)
    b_is_mandatory = data.get("b_is_mandatory", false)
    verb_a_to_b = data.get("verb_a_to_b", "")
    verb_b_to_a = data.get("verb_b_to_a", "")
    _label_a_to_b.set_block_signals(true)
    _label_b_to_a.set_block_signals(true)
    _label_a_to_b.text = verb_a_to_b
    _label_b_to_a.text = verb_b_to_a
    _label_a_to_b.set_block_signals(false)
    _label_b_to_a.set_block_signals(false)
