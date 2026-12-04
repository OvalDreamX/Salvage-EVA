extends Node2D
## Coordinates both independent hands and owns the one shared captured/virtual cursor.

const DEFAULT_MOUSE_SENSITIVITY: float = 0.10

var _rig: Node2D
var _input_routed: Dictionary = {"left": false, "right": false}
var _mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var _mouse_captured: bool = false
var _virtual_cursor_world: Vector2 = Vector2.ZERO

func _ready() -> void:
	z_index = 200
	set_process(true)
	set_process_input(true)

func configure(rig: Node2D) -> void:
	_rig = rig
	if is_instance_valid(_rig):
		_virtual_cursor_world = _rig.get_global_mouse_position()

func _input(event: InputEvent) -> void:
	if not is_instance_valid(_rig):
		return

	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		var side: String = _side_for_button(mouse_button.button_index)
		if side.is_empty():
			return
		if mouse_button.pressed:
			if bool(_input_routed[side]):
				return
			if not _mouse_captured and _is_pointer_over_gui():
				return
			_input_routed[side] = true
			_rig.call("set_hand_input_held", side, true, mouse_button.shift_pressed)
			get_viewport().set_input_as_handled()
		else:
			if not bool(_input_routed[side]):
				return
			_input_routed[side] = false
			_rig.call("set_hand_input_held", side, false, false)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion and _mouse_captured:
		var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
		var world_delta: Vector2 = screen_delta_to_world(
			mouse_motion.screen_relative,
			get_viewport().get_final_transform(),
			get_viewport().get_canvas_transform()
		)
		_virtual_cursor_world += world_delta
		for side in ["left", "right"]:
			var grip_controller: Node = _get_grip_controller(side)
			if not is_instance_valid(grip_controller):
				continue
			if bool(grip_controller.call("is_gripped")):
				_rig.call("add_hand_relative_mouse_delta", side, world_delta * _mouse_sensitivity)
			elif bool(grip_controller.call("is_input_held")) and not bool(grip_controller.call("is_blocked_until_release")):
				_rig.call("set_hand_absolute_target", side, _virtual_cursor_world)
		get_viewport().set_input_as_handled()
		queue_redraw()

func _process(_delta: float) -> void:
	if not is_instance_valid(_rig):
		return

	if not _mouse_captured:
		_virtual_cursor_world = _rig.get_global_mouse_position()

	var should_capture: bool = int(_rig.call("get_active_grip_count")) > 0
	if should_capture != _mouse_captured:
		if should_capture:
			# Synchronize the virtual cursor to the first hand's actual distal
			# grip-point reference at acquisition. Later grips do not recenter it.
			_virtual_cursor_world = _get_capture_cursor_reference_world()
		_set_mouse_capture(should_capture)

	for side in ["left", "right"]:
		var grip_controller: Node = _get_grip_controller(side)
		if not is_instance_valid(grip_controller):
			continue
		if bool(grip_controller.call("is_input_held")) and not bool(grip_controller.call("is_gripped")) and not bool(grip_controller.call("is_blocked_until_release")):
			_rig.call("set_hand_absolute_target", side, _virtual_cursor_world)
	queue_redraw()

func _get_capture_cursor_reference_world() -> Vector2:
	var grip_debug_records: Array = []
	for side in ["left", "right"]:
		var grip_controller: Node = _get_grip_controller(side)
		if is_instance_valid(grip_controller):
			# Use the controller's raw world-space state. The rig's overlay accessor
			# deliberately converts these positions to rig-local drawing coordinates.
			grip_debug_records.append(grip_controller.call("get_debug_state"))
	return choose_capture_cursor_reference(grip_debug_records, _virtual_cursor_world)

func _set_mouse_capture(should_capture: bool) -> void:
	_mouse_captured = should_capture
	if _mouse_captured:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		# The captured OS cursor is centered by Godot. Restore it to the current
		# virtual cursor position, accounting for canvas and viewport scaling.
		var viewport_to_window: Transform2D = get_viewport().get_final_transform()
		var restore_position: Vector2 = viewport_to_window * get_viewport().get_canvas_transform() * _virtual_cursor_world
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.warp_mouse(restore_position)

func _is_pointer_over_gui() -> bool:
	var hovered_control: Control = get_viewport().gui_get_hovered_control()
	return is_instance_valid(hovered_control) and hovered_control.is_visible_in_tree()

func _side_for_button(button_index: int) -> String:
	if button_index == MOUSE_BUTTON_LEFT:
		return "left"
	if button_index == MOUSE_BUTTON_RIGHT:
		return "right"
	return ""

func _get_grip_controller(side: String) -> Node:
	return _rig.call("get_hand_grip_controller", side) as Node if is_instance_valid(_rig) else null

static func choose_capture_cursor_reference(grip_debug_data: Array, fallback_world: Vector2) -> Vector2:
	for record_variant in grip_debug_data:
		if not (record_variant is Dictionary):
			continue
		var record: Dictionary = record_variant
		if bool(record.get("is_gripped", false)):
			return Vector2(record.get("desired_hand_target_world", fallback_world))
	return fallback_world

static func screen_delta_to_world(
	screen_delta: Vector2,
	viewport_final_transform: Transform2D,
	canvas_transform: Transform2D
) -> Vector2:
	## screen_relative is in unscaled window/screen pixels. Convert through both
	## the viewport's stretch transform and the world-to-viewport canvas transform.
	var world_to_window: Transform2D = viewport_final_transform * canvas_transform
	return world_to_window.affine_inverse().basis_xform(screen_delta)

func set_mouse_sensitivity(value: float) -> void:
	_mouse_sensitivity = clampf(value, 0.01, 0.50)

func get_mouse_sensitivity() -> float:
	return _mouse_sensitivity

func get_debug_state() -> Dictionary:
	return {
		"mouse_captured": _mouse_captured,
		"mouse_sensitivity": _mouse_sensitivity,
		"virtual_cursor_world": _virtual_cursor_world,
		"left_input_routed": bool(_input_routed["left"]),
		"right_input_routed": bool(_input_routed["right"])
	}

func release_all(restore_cursor: bool = true) -> void:
	for side in ["left", "right"]:
		if bool(_input_routed[side]):
			_rig.call("set_hand_input_held", side, false, false)
		_input_routed[side] = false
	if _mouse_captured:
		if restore_cursor:
			_set_mouse_capture(false)
		else:
			_mouse_captured = false
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(_rig):
		release_all(false)

func _exit_tree() -> void:
	if _mouse_captured:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _draw() -> void:
	if not _mouse_captured:
		return
	var cursor_local: Vector2 = to_local(_virtual_cursor_world)
	draw_circle(cursor_local, 7.0, Color(0.35, 0.95, 1.0, 0.95), false, 1.5)
	draw_line(cursor_local + Vector2(-12.0, 0.0), cursor_local + Vector2(-4.0, 0.0), Color(0.35, 0.95, 1.0, 0.95), 1.5)
	draw_line(cursor_local + Vector2(4.0, 0.0), cursor_local + Vector2(12.0, 0.0), Color(0.35, 0.95, 1.0, 0.95), 1.5)
	draw_line(cursor_local + Vector2(0.0, -12.0), cursor_local + Vector2(0.0, -4.0), Color(0.35, 0.95, 1.0, 0.95), 1.5)
	draw_line(cursor_local + Vector2(0.0, 4.0), cursor_local + Vector2(0.0, 12.0), Color(0.35, 0.95, 1.0, 0.95), 1.5)
