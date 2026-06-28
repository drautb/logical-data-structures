class_name LayoutEngine
extends RefCounted
## Force-directed layout algorithm for entity diagrams.

const REPULSION := 80000.0
const ATTRACTION := 0.01
const DAMPING := 0.9
const MIN_DIST := 50.0
const ITERATIONS := 1000
const CENTER_PULL := 0.001


static func arrange(
    entities: Array[Control], relationships: Array[Node2D], center: Vector2
) -> void:
    if entities.size() < 2:
        return
    for _iter in range(ITERATIONS):
        var forces: Array[Vector2] = []
        forces.resize(entities.size())
        for i in range(entities.size()):
            forces[i] = Vector2.ZERO
        _apply_repulsion(entities, forces)
        _apply_attraction(entities, relationships, forces)
        _apply_centering(entities, forces, center)
        for i in range(entities.size()):
            entities[i].position += forces[i] * DAMPING


static func _apply_repulsion(entities: Array[Control], forces: Array[Vector2]) -> void:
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
            var effective_dist = max(gap + MIN_DIST, 10.0)
            var force = diff.normalized() * (REPULSION / (effective_dist * effective_dist))
            if gap < 20.0:
                force *= 3.0
            forces[i] += force
            forces[j] -= force


static func _apply_attraction(
    entities: Array[Control], relationships: Array[Node2D], forces: Array[Vector2]
) -> void:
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
        var label_width = maxf(rel._label_a_to_b.size.x, rel._label_b_to_a.size.x)
        var min_link_dist = label_width + 150.0
        var dist = diff.length()
        if dist < min_link_dist:
            var push = diff.normalized() * (min_link_dist - dist) * 0.01
            forces[idx_a] -= push
            forces[idx_b] += push
        else:
            forces[idx_a] += diff * ATTRACTION
            forces[idx_b] -= diff * ATTRACTION


static func _apply_centering(
    entities: Array[Control], forces: Array[Vector2], center: Vector2
) -> void:
    for i in range(entities.size()):
        var pos_i = entities[i].position + entities[i].size / 2.0
        forces[i] += (center - pos_i) * CENTER_PULL
