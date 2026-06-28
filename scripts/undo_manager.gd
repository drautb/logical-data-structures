class_name UndoManager
extends RefCounted
## Manages undo/redo history as diagram state snapshots.

signal history_changed

var _history: Array[Dictionary] = []  # [{state: Dictionary, description: String}]
var _current_index: int = -1
var _max_depth: int = 50


func checkpoint(state: Dictionary, description: String) -> void:
    # If viewing a past state, truncate future
    if _current_index < _history.size() - 1:
        _history.resize(_current_index + 1)
    # Add new entry
    _history.append({"state": state, "description": description})
    _current_index = _history.size() - 1
    # Enforce max depth
    if _history.size() > _max_depth:
        _history.remove_at(0)
        _current_index -= 1
    history_changed.emit()


func undo() -> Dictionary:
    if not can_undo():
        return {}
    _current_index -= 1
    history_changed.emit()
    return _history[_current_index].state


func redo() -> Dictionary:
    if not can_redo():
        return {}
    _current_index += 1
    history_changed.emit()
    return _history[_current_index].state


func jump_to(index: int) -> Dictionary:
    if index < 0 or index >= _history.size():
        return {}
    _current_index = index
    history_changed.emit()
    return _history[_current_index].state


func can_undo() -> bool:
    return _current_index > 0


func can_redo() -> bool:
    return _current_index < _history.size() - 1


func is_at_present() -> bool:
    return _current_index == _history.size() - 1


func get_entries() -> Array[Dictionary]:
    return _history


func get_current_index() -> int:
    return _current_index


func clear() -> void:
    _history.clear()
    _current_index = -1
    history_changed.emit()
