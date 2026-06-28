class_name ReadingGenerator
extends RefCounted
## Generates LDS reading text for entities and relationships.


static func entity_reading(entity: Control, rels: Array[Node2D] = []) -> String:
    var name = entity.entity_name if entity.entity_name != "" else "(unnamed)"
    var colored_name = "[color=#7ec8e3]%s[/color]" % name
    var remembered: Array[String] = []
    for i in range(entity.attributes.size()):
        if entity.attributes[i] != "":
            remembered.append("[color=#c3e88d]%s[/color]" % entity.attributes[i])
    var id_parts: Array[String] = []
    for i in range(entity.attributes.size()):
        if entity.attributes[i] != "" and entity.is_identifier[i]:
            id_parts.append("[color=#c3e88d]%s[/color]" % entity.attributes[i])
    for rel in rels:
        if not is_instance_valid(rel):
            continue
        var other_name: String = ""
        var is_many: bool = false
        var my_end_mandatory: bool = false
        if rel.entity_a == entity:
            other_name = rel.entity_b.entity_name
            is_many = rel.b_is_many
            my_end_mandatory = rel.a_is_mandatory
        elif rel.entity_b == entity:
            other_name = rel.entity_a.entity_name
            is_many = rel.a_is_many
            my_end_mandatory = rel.b_is_mandatory
        else:
            continue
        if other_name == "":
            other_name = "(unnamed)"
        var display_name = pluralize(other_name) if is_many else other_name
        remembered.append("[color=#7ec8e3]%s[/color]" % display_name)
        if my_end_mandatory:
            id_parts.append("[color=#7ec8e3]%s[/color]" % display_name)
    # Bullet 1
    var bullet1: String
    if remembered.is_empty():
        bullet1 = "About each %s, we can remember nothing yet." % colored_name
    else:
        bullet1 = "About each %s, we can remember %s." % [colored_name, _join_list(remembered)]
    # Bullet 2: identity
    var bullet2: String = ""
    if id_parts.size() == 1:
        bullet2 = "\nEach %s is identified by %s." % [colored_name, id_parts[0]]
    elif id_parts.size() > 1:
        bullet2 = (
            "\nEach %s is identified by the combination of %s."
            % [colored_name, _join_list(id_parts)]
        )
    # Alternate identity section
    var alternate: String = ""
    if id_parts.size() > 0:
        var plural_name = "[color=#7ec8e3]%s[/color]" % pluralize(name)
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


static func relationship_reading(rel: Node2D) -> String:
    var name_a = rel.entity_a.entity_name if rel.entity_a.entity_name != "" else "(unnamed)"
    var name_b = rel.entity_b.entity_name if rel.entity_b.entity_name != "" else "(unnamed)"
    var colored_a = "[color=#7ec8e3]%s[/color]" % name_a
    var colored_b = "[color=#7ec8e3]%s[/color]" % name_b
    var text = "[b]Relationship[/b]: %s - %s\n\n" % [colored_a, colored_b]
    # Memory phrases
    var display_b = pluralize(name_b) if rel.b_is_many else name_b
    var display_a = pluralize(name_a) if rel.a_is_many else name_a
    text += (
        "About each %s, we can remember its [color=#7ec8e3]%s[/color].\n" % [colored_a, display_b]
    )
    text += (
        "About each %s, we can remember its [color=#7ec8e3]%s[/color].\n\n" % [colored_b, display_a]
    )
    # Verb phrases
    if rel.verb_a_to_b != "":
        var card_b = "one or more " if rel.b_is_many else ""
        text += (
            "Each %s [color=#c3e88d]%s[/color] %s%s.\n"
            % [
                name_a,
                rel.verb_a_to_b,
                card_b,
                name_b if not rel.b_is_many else pluralize(name_b),
            ]
        )
    if rel.verb_b_to_a != "":
        var card_a = "one or more " if rel.a_is_many else ""
        text += (
            "Each %s [color=#c3e88d]%s[/color] %s%s.\n"
            % [
                name_b,
                rel.verb_b_to_a,
                card_a,
                name_a if not rel.a_is_many else pluralize(name_a),
            ]
        )
    return text


static func pluralize(word: String) -> String:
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
        if before_y not in [97, 101, 105, 111, 117]:  # a, e, i, o, u
            return word.left(word.length() - 1) + "ies"
    return word + "s"


static func _join_list(items: Array[String]) -> String:
    if items.size() == 1:
        return "its " + items[0]
    elif items.size() == 2:
        return "its " + items[0] + " and its " + items[1]
    else:
        var parts = items.slice(0, items.size() - 1)
        var last = items[items.size() - 1]
        return "its " + ", its ".join(parts) + ", and its " + last


static func _join_list_bare(items: Array[String]) -> String:
    if items.size() == 1:
        return items[0]
    elif items.size() == 2:
        return items[0] + " and " + items[1]
    else:
        var parts = items.slice(0, items.size() - 1)
        var last = items[items.size() - 1]
        return ", ".join(parts) + ", and " + last
