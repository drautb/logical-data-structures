extends RefCounted
## Handles serialization and deserialization of diagram state.


static func serialize_diagram(canvas: Control, relationships: Array[Node2D]) -> Dictionary:
    var entities_data: Array[Dictionary] = []
    var notes_data: Array[Dictionary] = []
    var entity_map: Dictionary = {}  # Control -> index

    for child in canvas.get_children():
        if child is PanelContainer:
            if "note_text" in child:
                notes_data.append(child.serialize())
            else:
                entity_map[child] = entities_data.size()
                entities_data.append(child.serialize())

    var rels_data: Array[Dictionary] = []
    for rel in relationships:
        if not is_instance_valid(rel):
            continue
        if rel.entity_a not in entity_map or rel.entity_b not in entity_map:
            continue
        rels_data.append(rel.serialize(entity_map))

    var result = {"entities": entities_data, "relationships": rels_data}
    if not notes_data.is_empty():
        result["notes"] = notes_data
    return result


static func serialize_to_json(canvas: Control, relationships: Array[Node2D]) -> String:
    return JSON.stringify(serialize_diagram(canvas, relationships), "  ")


static func deserialize_diagram(
    data: Dictionary,
    canvas: Control,
    entity_scene: PackedScene,
    relationship_scene: PackedScene,
    entity_selected_callback: Callable,
    note_scene: PackedScene = null,
    note_selected_callback: Callable = Callable(),
) -> Array[Node2D]:
    ## Clears canvas and rebuilds from data. Returns new relationships array.
    var old_children = canvas.get_children()
    for child in old_children:
        canvas.remove_child(child)
        child.free()

    var entities: Array[Control] = []
    for e_data in data.get("entities", []):
        var entity = entity_scene.instantiate()
        entity.selected.connect(entity_selected_callback)
        canvas.add_child(entity)
        entity.deserialize(e_data)
        entities.append(entity)

    var new_relationships: Array[Node2D] = []
    for r_data in data.get("relationships", []):
        var idx_a: int = r_data.get("entity_a_index", 0)
        var idx_b: int = r_data.get("entity_b_index", 0)
        if idx_a >= entities.size() or idx_b >= entities.size():
            continue
        var rel = relationship_scene.instantiate()
        rel.setup(entities[idx_a], entities[idx_b])
        rel.deserialize(r_data)
        canvas.add_child(rel)
        canvas.move_child(rel, 0)
        new_relationships.append(rel)
        rel.tree_exiting.connect(func(): new_relationships.erase(rel))

    if note_scene and note_selected_callback.is_valid():
        for n_data in data.get("notes", []):
            var note = note_scene.instantiate()
            note.selected.connect(note_selected_callback)
            canvas.add_child(note)
            note.deserialize(n_data)

    return new_relationships
