extends Control

const EntityScene = preload("res://scenes/entity.tscn")
const RelationshipScene = preload("res://scenes/relationship.tscn")

var _frames := 0
var _setup_done := false


func _ready() -> void:
    var entity_a = EntityScene.instantiate()
    entity_a.position = Vector2(50, 50)
    add_child(entity_a)

    var entity_b = EntityScene.instantiate()
    entity_b.position = Vector2(350, 150)
    add_child(entity_b)


func _process(_delta: float) -> void:
    _frames += 1
    if _frames == 2 and not _setup_done:
        _setup_done = true
        var entity_a = get_child(0)
        var entity_b = get_child(1)
        entity_a.entity_name = "Customer"
        if entity_a.name_edit:
            entity_a.name_edit.text = "Customer"
        entity_a.attributes = ["name", "email"] as Array[String]
        entity_a.is_identifier = [true, false] as Array[bool]
        entity_a._rebuild_attrs()

        entity_b.entity_name = "Order"
        if entity_b.name_edit:
            entity_b.name_edit.text = "Order"
        entity_b.attributes = ["order_id", "date"] as Array[String]
        entity_b.is_identifier = [true, false] as Array[bool]
        entity_b._rebuild_attrs()

        # Create a relationship with cardinality markers
        var rel = RelationshipScene.instantiate()
        rel.setup(entity_a, entity_b)
        rel.a_is_mandatory = true  # Customer must place
        rel.b_cardinality = 2  # one or more Orders
        rel.b_is_mandatory = true
        add_child(rel)
        move_child(rel, 0)

    if _frames == 5:
        var image = get_viewport().get_texture().get_image()
        if image:
            image.save_png("/project/test_screenshot.png")
            print("Screenshot saved!")
        else:
            print("ERROR: Could not get viewport image")
        get_tree().quit()
