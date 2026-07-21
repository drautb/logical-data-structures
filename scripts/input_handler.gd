class_name InputHandler
extends RefCounted
## Routes input events to appropriate actions on the diagram controller.

var main: Control


func _init(main_node: Control) -> void:
    main = main_node


func handle_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed:
        _handle_mouse_pressed(event)
    elif event is InputEventMouseButton and not event.pressed:
        _handle_mouse_released(event)
    elif event is InputEventMouseMotion and main._panning:
        main.diagram_world.position += event.relative
    elif event is InputEventKey and event.pressed:
        _handle_key_pressed(event)


func _handle_mouse_pressed(event: InputEventMouseButton) -> void:
    var gpos = main.get_global_mouse_position()
    if main._is_over_ui(gpos):
        return
    if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
        if not main._is_over_entity(gpos):
            var toggle_desc = main._try_toggle_relationship_end(gpos, event.button_index)
            if toggle_desc != "":
                main._checkpoint(toggle_desc)
                main.get_viewport().set_input_as_handled()
                return
    match event.button_index:
        MOUSE_BUTTON_RIGHT:
            _handle_right_click(gpos)
        MOUSE_BUTTON_LEFT:
            _handle_left_click(gpos)
        MOUSE_BUTTON_WHEEL_UP:
            if main.canvas.get_global_rect().has_point(gpos):
                main._apply_zoom(main.zoom_level + main.ZOOM_STEP, gpos)
        MOUSE_BUTTON_WHEEL_DOWN:
            if main.canvas.get_global_rect().has_point(gpos):
                main._apply_zoom(main.zoom_level - main.ZOOM_STEP, gpos)
        MOUSE_BUTTON_MIDDLE:
            if main.canvas.get_global_rect().has_point(gpos):
                main.zoom_level = 1.0
                main.diagram_world.scale = Vector2.ONE
                main.diagram_world.position = main.canvas.size / 2.0
                main.canvas.queue_redraw()
                main._mark_dirty()


func _handle_right_click(gpos: Vector2) -> void:
    if (
        not main._is_over_entity(gpos)
        and not main._is_over_note(gpos)
        and main.canvas.get_global_rect().has_point(gpos)
    ):
        if Input.is_key_pressed(KEY_CTRL):
            main._place_note(main._screen_to_diagram(gpos))
            main._checkpoint("Place note")
        else:
            main._place_entity(main._screen_to_diagram(gpos))
            main._checkpoint("Place entity")


func _handle_left_click(gpos: Vector2) -> void:
    if main.open_dialog.visible:
        if not main.open_dialog.get_global_rect().has_point(gpos):
            main.open_dialog.visible = false
    var rel = main._get_relationship_at(gpos)
    if rel:
        if rel != main.selected_relationship:
            main._select_relationship(rel)
    elif not main._is_over_entity(gpos) and not main._is_over_note(gpos):
        main._deselect()
        main._connection_start = null
        if (
            not main._resizing_panel
            and not main._resizing_history_panel
            and not main.sample_data_panel._resizing
        ):
            main._panning = true


func _handle_mouse_released(event: InputEventMouseButton) -> void:
    if event.button_index == MOUSE_BUTTON_LEFT:
        main._panning = false


func _handle_key_pressed(event: InputEventKey) -> void:
    # Undo: Ctrl+Z
    if event.keycode == KEY_Z and event.ctrl_pressed and not event.shift_pressed:
        main._undo()
        return
    # Redo: Ctrl+Y or Ctrl+Shift+Z
    if (
        (event.keycode == KEY_Y and event.ctrl_pressed)
        or (event.keycode == KEY_Z and event.ctrl_pressed and event.shift_pressed)
    ):
        main._redo()
        return
    # Delete
    if event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE:
        if main.selected_relationship:
            main._remove_relationship(main.selected_relationship)
            main._checkpoint("Delete relationship")
        elif main.selected_note and is_instance_valid(main.selected_note):
            main.selected_note.get_parent().remove_child(main.selected_note)
            main.selected_note.free()
            main.selected_note = null
            main._mark_dirty()
            main._checkpoint("Delete note")
        elif main.selected_entity and is_instance_valid(main.selected_entity):
            var desc = "Delete {e}%s{/e}" % main.selected_entity.entity_name
            # Remove relationships connected to this entity
            var to_remove: Array[Node2D] = []
            for rel in main.relationships:
                if rel.entity_a == main.selected_entity or rel.entity_b == main.selected_entity:
                    to_remove.append(rel)
            for rel in to_remove:
                main._remove_relationship(rel)
            main.selected_entity.get_parent().remove_child(main.selected_entity)
            main.selected_entity.free()
            main.selected_entity = null
            main._mark_dirty()
            main._checkpoint(desc)
