extends Node

## Global event bus for decoupled communication between components.

signal deselect_all
signal editing_started
signal diagram_changed
signal checkpoint_requested(description: String)

var show_zones: bool = false
var show_verb_labels: bool = false
