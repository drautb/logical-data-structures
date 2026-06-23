extends RefCounted
## Handles serialization and deserialization of diagram state.


static func serialize_diagram(canvas: Control, relationships: Array[Node2D]) -> Dictionary:
    var entities_data: Array[Dictionary] = []
    var entity_map: Dictionary = {}  # Control -> index

    for child in canvas.get_children():
        if child is PanelContainer:
            entity_map[child] = entities_data.size()
            (
                entities_data
                . append(
                    {
                        "name": child.entity_name,
                        "position": {"x": child.position.x, "y": child.position.y},
                        "attributes": child.attributes.duplicate(),
                        "is_identifier": child.is_identifier.duplicate(),
                    }
                )
            )

    var rels_data: Array[Dictionary] = []
    for rel in relationships:
        if not is_instance_valid(rel):
            continue
        if rel.entity_a not in entity_map or rel.entity_b not in entity_map:
            continue
        (
            rels_data
            . append(
                {
                    "entity_a_index": entity_map[rel.entity_a],
                    "entity_b_index": entity_map[rel.entity_b],
                    "a_is_many": rel.a_is_many,
                    "a_is_mandatory": rel.a_is_mandatory,
                    "b_is_many": rel.b_is_many,
                    "b_is_mandatory": rel.b_is_mandatory,
                    "verb_a_to_b": rel.verb_a_to_b,
                    "verb_b_to_a": rel.verb_b_to_a,
                }
            )
        )

    return {"entities": entities_data, "relationships": rels_data}


static func serialize_to_json(canvas: Control, relationships: Array[Node2D]) -> String:
    return JSON.stringify(serialize_diagram(canvas, relationships), "  ")


static func deserialize_diagram(
    data: Dictionary,
    canvas: Control,
    entity_scene: PackedScene,
    relationship_scene: PackedScene,
    entity_selected_callback: Callable,
) -> Array[Node2D]:
    ## Clears canvas and rebuilds from data. Returns new relationships array.
    # Clear existing
    for child in canvas.get_children():
        child.queue_free()

    # Wait one frame for queue_free to process
    # (caller should await if needed, but instantiate happens same frame)

    var entities: Array[Control] = []
    for e_data in data.get("entities", []):
        var entity = entity_scene.instantiate()
        entity.entity_name = e_data.get("name", "")
        entity.position = Vector2(
            e_data.get("position", {}).get("x", 0),
            e_data.get("position", {}).get("y", 0),
        )
        var attrs = e_data.get("attributes", [])
        var ids = e_data.get("is_identifier", [])
        entity.attributes.assign(attrs)
        entity.is_identifier.assign(ids)
        entity.selected.connect(entity_selected_callback)
        canvas.add_child(entity)
        entity.name_edit.text = entity.entity_name
        entity._rebuild_attrs()
        entities.append(entity)

    var new_relationships: Array[Node2D] = []
    for r_data in data.get("relationships", []):
        var idx_a: int = r_data.get("entity_a_index", 0)
        var idx_b: int = r_data.get("entity_b_index", 0)
        if idx_a >= entities.size() or idx_b >= entities.size():
            continue
        var rel = relationship_scene.instantiate()
        rel.setup(entities[idx_a], entities[idx_b])
        rel.a_is_many = r_data.get("a_is_many", false)
        rel.a_is_mandatory = r_data.get("a_is_mandatory", false)
        rel.b_is_many = r_data.get("b_is_many", false)
        rel.b_is_mandatory = r_data.get("b_is_mandatory", false)
        rel.verb_a_to_b = r_data.get("verb_a_to_b", "")
        rel.verb_b_to_a = r_data.get("verb_b_to_a", "")
        rel._label_a_to_b.set_block_signals(true)
        rel._label_b_to_a.set_block_signals(true)
        rel._label_a_to_b.text = rel.verb_a_to_b
        rel._label_b_to_a.text = rel.verb_b_to_a
        rel._label_a_to_b.set_block_signals(false)
        rel._label_b_to_a.set_block_signals(false)
        canvas.add_child(rel)
        canvas.move_child(rel, 0)
        new_relationships.append(rel)
        rel.tree_exiting.connect(func(): new_relationships.erase(rel))

    return new_relationships


static func deserialize_from_json(
    json_string: String,
    canvas: Control,
    entity_scene: PackedScene,
    relationship_scene: PackedScene,
    entity_selected_callback: Callable,
) -> Array[Node2D]:
    var parsed = JSON.parse_string(json_string)
    if parsed == null or not parsed is Dictionary:
        return []
    return deserialize_diagram(
        parsed, canvas, entity_scene, relationship_scene, entity_selected_callback
    )
