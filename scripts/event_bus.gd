extends Node

## Global event bus for decoupled communication between components.

signal deselect_all
signal editing_started
signal diagram_changed
signal checkpoint_requested(description: String)
signal entity_renamed(old_name: String, new_name: String)
signal attribute_renamed(entity_name: String, old_attr: String, new_attr: String)

var show_zones: bool = false
var show_verb_labels: bool = false
