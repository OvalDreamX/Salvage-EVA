extends Node2D
## Routes Q/E to torso heading, CTRL to articulated leg probing, and keeps
## the latter on the same shared world-space cursor as the hand controllers.

const LegControllerScript = preload("res://scripts/astronaut/leg_controller.gd")
const FootContactBodyScript = preload("res://scripts/astronaut/foot_contact_body.gd")

const BOTH_LEGS_CONE_DEGREES: float = 15.0

var _rig: Node2D
var _stabilizer: Node
var _q_held: bool = false
var _e_held: bool = false
var _ctrl_held: bool = false
var _leg_controllers: Dictionary = {}
var _selected_sides: Array[String] = []
var _aim_target_world: Vector2 = Vector2.ZERO

func _ready() -> void:
	z_index = 110
	set_physics_process(true)
	set_process_unhandled_key_input(true)
	process_physics_priority = -40
	call_deferred("_configure_from_parent")

func _configure_from_parent() -> void:
	_rig = get_parent() as Node2D
	if not is_instance_valid(_rig) or not _rig.has_method("get_body"):
		push_error("TorsoHeadingInputController requires an AstronautRig parent.")
		return
	_stabilizer = _rig.get_node_or_null("TorsoStabilizer")
	if not is_instance_valid(_stabilizer):
		push_error("TorsoHeadingInputController could not find TorsoStabilizer sibling.")

	for side in ["left", "right"]:
		var foot: RigidBody2D = _rig.call("get_body", side + "_foot") as RigidBody2D
		if not is_instance_valid(foot):
			push_error("Leg input could not resolve %s foot." % side)
			continue
		# This is a one-time rig initialization step, before the first leg input.
		# Feet already use the correct external collision mask and contact monitor.
		foot.set_script(FootContactBodyScript)
		foot.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
		var controller: Node = LegControllerScript.new()
		controller.name = side.capitalize() + "LegController"
		add_child(controller)
		if not _configure_leg_controller(controller, side):
			controller.queue_free()
			continue
		_leg_controllers[side] = controller

func _configure_leg_controller(controller: Node, side: String) -> bool:
	var torso: RigidBody2D = _rig.call("get_body", "torso") as RigidBody2D
	var thigh: RigidBody2D = _rig.call("get_body", side + "_thigh") as RigidBody2D
	var lower_leg: RigidBody2D = _rig.call("get_body", side + "_lower_leg") as RigidBody2D
	var foot: RigidBody2D = _rig.call("get_body", side + "_foot") as RigidBody2D
	var hip_joint: PinJoint2D = _rig.call("get_joint", side + "_hip") as PinJoint2D
	var knee_joint: PinJoint2D = _rig.call("get_joint", side + "_knee") as PinJoint2D
	var ankle_joint: PinJoint2D = _rig.call("get_joint", side + "_ankle") as PinJoint2D
	if not is_instance_valid(torso) or not is_instance_valid(thigh) or not is_instance_valid(lower_leg) or not is_instance_valid(foot):
		return false
	if not is_instance_valid(hip_joint) or not is_instance_valid(knee_joint) or not is_instance_valid(ankle_joint):
		return false
	controller.call(
		"configure",
		_rig,
		side,
		torso,
		thigh,
		lower_leg,
		foot,
		_rig.call("get_servo", side + "_hip"),
		_rig.call("get_servo", side + "_knee"),
		_rig.call("get_servo", side + "_ankle"),
		Vector2(hip_joint.get_meta("body_a_anchor_local")),
		Vector2(hip_joint.get_meta("body_b_anchor_local")),
		Vector2(knee_joint.get_meta("body_a_anchor_local")),
		Vector2(knee_joint.get_meta("body_b_anchor_local")),
		Vector2(ankle_joint.get_meta("body_a_anchor_local")),
		Vector2(ankle_joint.get_meta("body_b_anchor_local")),
		Vector2(foot.get_meta("distal_local"))
	)
	return true

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event.echo:
		return
	var handled: bool = false
	if key_event.keycode == KEY_Q:
		_q_held = key_event.pressed
		handled = true
	elif key_event.keycode == KEY_E:
		_e_held = key_event.pressed
		handled = true
	elif key_event.keycode == KEY_CTRL:
		_ctrl_held = key_event.pressed
		handled = true
	if handled:
		_sync_stabilizer()
		get_viewport().set_input_as_handled()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_rig):
		return
	_sync_arm_motor_modes()
	var torso: RigidBody2D = _rig.call("get_body", "torso") as RigidBody2D
	var head: RigidBody2D = _rig.call("get_body", "head_neck") as RigidBody2D
	if not is_instance_valid(torso) or not is_instance_valid(head):
		return

	var input_state: Dictionary = _rig.call("get_input_debug_state")
	var cursor_world: Vector2 = resolve_shared_cursor(_rig.get_global_mouse_position(), input_state)
	_aim_target_world = cursor_world
	_selected_sides.clear()

	if _ctrl_held and not _leg_controllers.is_empty():
		var head_forward: Vector2 = (head.global_position - torso.global_position).normalized()
		var cursor_offset: Vector2 = cursor_world - torso.global_position
		var left_controller: Node = _leg_controllers.get("left") as Node
		var right_controller: Node = _leg_controllers.get("right") as Node
		var left_target: Vector2 = Vector2(left_controller.call("get_opposite_aim_target", cursor_world)) if is_instance_valid(left_controller) else cursor_world
		var right_target: Vector2 = Vector2(right_controller.call("get_opposite_aim_target", cursor_world)) if is_instance_valid(right_controller) else cursor_world
		var left_cost: float = float(left_controller.call("get_target_cost", left_target)) if is_instance_valid(left_controller) else INF
		var right_cost: float = float(right_controller.call("get_target_cost", right_target)) if is_instance_valid(right_controller) else INF
		_selected_sides = choose_leg_sides(cursor_offset, head_forward, left_cost, right_cost, BOTH_LEGS_CONE_DEGREES)
		for side in ["left", "right"]:
			var controller: Node = _leg_controllers.get(side) as Node
			if not is_instance_valid(controller):
				continue
			var selected: bool = _selected_sides.has(side)
			var target: Vector2 = left_target if side == "left" else right_target
			controller.call("set_aim_input", selected, target)
	else:
		for controller_variant in _leg_controllers.values():
			var controller: Node = controller_variant as Node
			if is_instance_valid(controller):
				controller.call("set_aim_input", false, cursor_world)
	queue_redraw()

func _sync_arm_motor_modes() -> void:
	# ArmController remains the authority for whether an arm is reaching.
	# This router mirrors that state into each arm's single joint-servo authority.
	for side in ["left", "right"]:
		var arm: Node = _rig.call("get_arm_controller", side) as Node
		var is_active: bool = is_instance_valid(arm) and bool(arm.call("is_reaching"))
		for joint_id in [side + "_shoulder", side + "_elbow", side + "_wrist"]:
			var servo: Node = _rig.call("get_servo", joint_id) as Node
			if is_instance_valid(servo):
				servo.call("set_control_mode", is_active)

func set_turn_keys(q_held: bool, e_held: bool) -> void:
	_q_held = q_held
	_e_held = e_held
	_sync_stabilizer()

func _sync_stabilizer() -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_turn_keys", _q_held, _e_held)

func get_leg_controller(side: String) -> Node:
	return _leg_controllers.get(side) as Node

func get_leg_controller_count() -> int:
	return _leg_controllers.size()

func get_debug_state() -> Dictionary:
	var states: Array[Dictionary] = []
	for side in ["left", "right"]:
		var controller: Node = _leg_controllers.get(side) as Node
		if is_instance_valid(controller):
			states.append(controller.call("get_debug_state"))
	return {
		"q_held": _q_held,
		"e_held": _e_held,
		"ctrl_held": _ctrl_held,
		"aim_target_world": _aim_target_world,
		"selected_sides": _selected_sides.duplicate(),
		"legs": states
	}

func _draw() -> void:
	if not _ctrl_held:
		return
	for side in _selected_sides:
		var controller: Node = _leg_controllers.get(side) as Node
		if not is_instance_valid(controller):
			continue
		var state: Dictionary = controller.call("get_debug_state")
		var foot_tip: Vector2 = to_local(Vector2(state.get("foot_tip_world", Vector2.ZERO)))
		var target: Vector2 = to_local(Vector2(state.get("target_world", _aim_target_world)))
		var status: String = String(state.get("status", "SEARCHING"))
		var line_color: Color = Color(0.3, 0.88, 1.0, 0.9)
		if status == "CONTACT BUT POOR ALIGNMENT" or status == "LIMITED REACH":
			line_color = Color(1.0, 0.55, 0.25, 0.95)
		elif status == "KICK_READY" or status == "PUSH_OFF":
			line_color = Color(0.35, 1.0, 0.5, 0.95)
		draw_line(foot_tip, target, line_color, 2.0, true)
		draw_circle(target, 7.0, line_color, false, 1.8)
		draw_string(ThemeDB.fallback_font, target + Vector2(10.0, -10.0), "%s  %s" % [side.to_upper(), status], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, line_color)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_q_held = false
		_e_held = false
		_ctrl_held = false
		_sync_stabilizer()
		for controller_variant in _leg_controllers.values():
			var controller: Node = controller_variant as Node
			if is_instance_valid(controller):
				controller.call("set_aim_input", false, _aim_target_world)

static func choose_leg_sides(
	cursor_from_torso: Vector2,
	head_forward: Vector2,
	left_cost: float,
	right_cost: float,
	both_legs_cone_degrees: float = BOTH_LEGS_CONE_DEGREES
) -> Array[String]:
	var selected: Array[String] = []
	if cursor_from_torso.length_squared() <= 0.0001 or head_forward.length_squared() <= 0.0001:
		selected.append("left")
		selected.append("right")
		return selected
	var angle_degrees: float = absf(rad_to_deg(head_forward.normalized().angle_to(cursor_from_torso.normalized())))
	if angle_degrees <= maxf(0.0, both_legs_cone_degrees):
		selected.append("left")
		selected.append("right")
		return selected
	selected.append("left" if left_cost <= right_cost else "right")
	return selected

static func resolve_shared_cursor(mouse_world: Vector2, input_state: Dictionary) -> Vector2:
	if bool(input_state.get("mouse_captured", false)):
		return Vector2(input_state.get("virtual_cursor_world", mouse_world))
	return mouse_world
