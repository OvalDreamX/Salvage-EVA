extends Node
## One independent arm target controller. IK computes targets; joint servos apply torque.

const ArmIKSolverScript = preload("res://scripts/astronaut/arm_ik_solver.gd")

const DEFAULT_REACH_ARC_DEGREES: float = 200.0
const MIN_LINK_LENGTH_PX: float = 0.5
const HEAD_CLEARANCE_MARGIN_PX: float = 0.25
const MAX_HAND_ORIENTATION_ADJUSTMENT_DEGREES: float = 60.0
const CURSOR_FILTER_TIME_SECONDS: float = 0.025

var _rig: Node2D
var _side: String = "left"
var _side_sign: float = -1.0
var _torso: RigidBody2D
var _head: RigidBody2D
var _upper_arm: RigidBody2D
var _forearm: RigidBody2D
var _hand: RigidBody2D
var _shoulder_servo: Node
var _elbow_servo: Node
var _wrist_servo: Node
var _shoulder_anchor_local: Vector2
var _elbow_anchor_local: Vector2
var _wrist_anchor_local: Vector2
var _hand_grip_local: Vector2
var _upper_arm_length_px: float = 0.0
var _forearm_length_px: float = 0.0
var _hand_length_px: float = 0.0
var _head_visual_radius_px: float = 0.0
var _upper_arm_visual_radius_px: float = 0.0
var _forearm_visual_radius_px: float = 0.0
var _hand_visual_radius_px: float = 0.0
var _reaching: bool = false
var _cursor_target_world: Vector2 = Vector2.ZERO
var _requested_cursor_target_world: Vector2 = Vector2.ZERO
var _has_cursor_target: bool = false
var _has_filtered_cursor_target: bool = false
var _previous_desired_elbow_local: Vector2 = Vector2.ZERO
var _has_previous_desired_elbow: bool = false
var _previous_hand_orientation_offset_rad: float = 0.0
var _last_solution: Dictionary = {}
var reach_arc_degrees: float = DEFAULT_REACH_ARC_DEGREES

func configure(
	rig: Node2D,
	side: String,
	side_sign: float,
	torso: RigidBody2D,
	head: RigidBody2D,
	upper_arm: RigidBody2D,
	forearm: RigidBody2D,
	hand: RigidBody2D,
	shoulder_servo: Node,
	elbow_servo: Node,
	wrist_servo: Node,
	shoulder_anchor_local: Vector2,
	elbow_anchor_local: Vector2,
	wrist_anchor_local: Vector2,
	hand_grip_local: Vector2,
	upper_arm_length_px: float,
	forearm_length_px: float,
	hand_length_px: float
) -> void:
	_rig = rig
	_side = side
	_side_sign = signf(side_sign)
	_torso = torso
	_head = head
	_upper_arm = upper_arm
	_forearm = forearm
	_hand = hand
	_shoulder_servo = shoulder_servo
	_elbow_servo = elbow_servo
	_wrist_servo = wrist_servo
	_shoulder_anchor_local = shoulder_anchor_local
	_elbow_anchor_local = elbow_anchor_local
	_wrist_anchor_local = wrist_anchor_local
	_hand_grip_local = hand_grip_local
	_upper_arm_length_px = maxf(MIN_LINK_LENGTH_PX, upper_arm_length_px)
	_forearm_length_px = maxf(MIN_LINK_LENGTH_PX, forearm_length_px)
	_hand_length_px = maxf(MIN_LINK_LENGTH_PX, hand_length_px)
	_head_visual_radius_px = _get_visual_radius_px(_head, 12.5)
	_upper_arm_visual_radius_px = _get_visual_radius_px(_upper_arm, 5.5)
	_forearm_visual_radius_px = _get_visual_radius_px(_forearm, 4.5)
	_hand_visual_radius_px = _get_visual_radius_px(_hand, 4.0)
	# Slew-rate limits smooth commanded articulation. These limit motor reference
	# rate, not physical motion caused by external impacts.
	_shoulder_servo.call("set_maximum_target_angular_velocity", 4.0)
	_elbow_servo.call("set_maximum_target_angular_velocity", 5.5)
	_wrist_servo.call("set_maximum_target_angular_velocity", 7.0)
	process_physics_priority = -10

func set_reaching(should_reach: bool) -> void:
	if _reaching == should_reach:
		return
	_reaching = should_reach
	if _reaching and _references_valid():
		_previous_desired_elbow_local = _torso.to_local(_upper_arm.to_global(_elbow_anchor_local))
		_has_previous_desired_elbow = true
		_previous_hand_orientation_offset_rad = 0.0
	elif not _reaching:
		_has_cursor_target = false
		_has_filtered_cursor_target = false
		_has_previous_desired_elbow = false
		_previous_hand_orientation_offset_rad = 0.0
		_set_rest_targets()

func set_cursor_target_world(target_world: Vector2, immediate: bool = false) -> void:
	_requested_cursor_target_world = target_world
	if immediate or not _has_filtered_cursor_target:
		_cursor_target_world = target_world
		_has_filtered_cursor_target = true
	_has_cursor_target = true

func is_reaching() -> bool:
	return _reaching

func get_link_lengths_px() -> Dictionary:
	return {
		"upper_arm": _upper_arm_length_px,
		"forearm": _forearm_length_px,
		"hand": _hand_length_px,
		"total": _upper_arm_length_px + _forearm_length_px + _hand_length_px
	}

func _physics_process(delta: float) -> void:
	if not _reaching or not _has_cursor_target or not _references_valid():
		return
	# Filter at physics rate, not render rate. A 25 ms time constant removes
	# small mouse/input discontinuities without materially changing reach intent.
	var filter_alpha: float = calculate_cursor_filter_alpha(delta, CURSOR_FILTER_TIME_SECONDS)
	_cursor_target_world = _cursor_target_world.lerp(_requested_cursor_target_world, filter_alpha)
	_update_arm_targets()

static func calculate_cursor_filter_alpha(delta: float, time_constant: float) -> float:
	if time_constant <= 0.0:
		return 1.0
	return clampf(1.0 - exp(-maxf(delta, 0.0) / time_constant), 0.0, 1.0)

func _references_valid() -> bool:
	return (
		is_instance_valid(_rig)
		and is_instance_valid(_torso)
		and is_instance_valid(_head)
		and is_instance_valid(_upper_arm)
		and is_instance_valid(_forearm)
		and is_instance_valid(_hand)
		and is_instance_valid(_shoulder_servo)
		and is_instance_valid(_elbow_servo)
		and is_instance_valid(_wrist_servo)
	)

func _update_arm_targets() -> void:
	var shoulder_world: Vector2 = _torso.to_global(_shoulder_anchor_local)
	var head_forward: Vector2 = Vector2.UP.rotated(_head.global_rotation)
	var outward_direction: Vector2 = head_forward.rotated(_side_sign * PI * 0.5).normalized()
	var raw_direction: Vector2 = _cursor_target_world - shoulder_world
	if raw_direction.length_squared() <= 0.0001:
		raw_direction = outward_direction
	var clamped_direction: Vector2 = ArmIKSolverScript.clamp_direction_to_arc(raw_direction, outward_direction, reach_arc_degrees)

	var minimum_grip_reach: float = absf(_upper_arm_length_px - _forearm_length_px) + _hand_length_px + 1.0
	var maximum_grip_reach: float = _upper_arm_length_px + _forearm_length_px + _hand_length_px - 1.0
	var requested_distance: float = _cursor_target_world.distance_to(shoulder_world)
	var reachable_grip_distance: float = clampf(requested_distance, minimum_grip_reach, maximum_grip_reach)
	var requested_grip_world: Vector2 = shoulder_world + clamped_direction * reachable_grip_distance

	var preferred_bend_direction: Vector2 = outward_direction
	var previous_elbow_world: Vector2 = _torso.to_global(_previous_desired_elbow_local) if _has_previous_desired_elbow else _upper_arm.to_global(_elbow_anchor_local)
	var solution: Dictionary = ArmIKSolverScript.solve_grip_target_clear_of_head(
		shoulder_world,
		requested_grip_world,
		clamped_direction,
		_upper_arm_length_px,
		_forearm_length_px,
		_hand_length_px,
		preferred_bend_direction,
		previous_elbow_world,
		_has_previous_desired_elbow,
		_previous_hand_orientation_offset_rad,
		_head.global_position,
		_head_visual_radius_px,
		_upper_arm_visual_radius_px,
		_forearm_visual_radius_px,
		_hand_visual_radius_px,
		HEAD_CLEARANCE_MARGIN_PX,
		MAX_HAND_ORIENTATION_ADJUSTMENT_DEGREES
	)
	if not bool(solution.get("valid", false)):
		_last_solution = {"valid": false, "reason": String(solution.get("reason", "IK failed."))}
		return

	var elbow_world: Vector2 = Vector2(solution["elbow_position"])
	var wrist_world: Vector2 = Vector2(solution["wrist_position"])
	var hand_direction: Vector2 = Vector2(solution["hand_direction"])
	_previous_desired_elbow_local = _torso.to_local(elbow_world)
	_has_previous_desired_elbow = true
	_previous_hand_orientation_offset_rad = float(solution["hand_orientation_offset_rad"])

	var upper_direction: Vector2 = (elbow_world - shoulder_world).normalized()
	var forearm_direction: Vector2 = (wrist_world - elbow_world).normalized()
	if upper_direction.length_squared() <= 0.0001 or forearm_direction.length_squared() <= 0.0001:
		_last_solution = {"valid": false, "reason": "IK produced a degenerate link direction."}
		return

	var desired_upper_rotation: float = Vector2.UP.angle_to(upper_direction)
	var desired_forearm_rotation: float = Vector2.UP.angle_to(forearm_direction)
	var desired_hand_rotation: float = Vector2.UP.angle_to(hand_direction)
	var desired_shoulder_relative: float = wrapf(desired_upper_rotation - _torso.global_rotation, -PI, PI)
	var desired_elbow_relative: float = wrapf(desired_forearm_rotation - desired_upper_rotation, -PI, PI)
	var desired_wrist_relative: float = wrapf(desired_hand_rotation - desired_forearm_rotation, -PI, PI)
	_shoulder_servo.call("set_target_relative_angle", desired_shoulder_relative)
	_elbow_servo.call("set_target_relative_angle", desired_elbow_relative)
	_wrist_servo.call("set_target_relative_angle", desired_wrist_relative)

	_last_solution = solution.duplicate(true)
	_last_solution["side"] = _side
	_last_solution["reaching"] = true
	_last_solution["raw_cursor_target"] = _requested_cursor_target_world
	_last_solution["filtered_cursor_target"] = _cursor_target_world
	_last_solution["target_filter_error_px"] = _requested_cursor_target_world.distance_to(_cursor_target_world)
	_last_solution["shoulder_world"] = shoulder_world
	_last_solution["actual_elbow_world"] = _upper_arm.to_global(_elbow_anchor_local)
	_last_solution["actual_wrist_world"] = _forearm.to_global(_wrist_anchor_local)
	_last_solution["actual_grip_world"] = _hand.to_global(_hand_grip_local)
	_last_solution["desired_grip_world"] = Vector2(solution["grip_position"])
	_last_solution["requested_grip_world"] = requested_grip_world
	_last_solution["effective_requested_grip_world"] = Vector2(solution["effective_requested_grip_position"])
	_last_solution["head_center_world"] = _head.global_position
	_last_solution["head_clearance_px"] = float(solution["head_clearance_px"])
	_last_solution["head_clearance_unresolved"] = bool(solution["head_clearance_unresolved"])
	_last_solution["head_target_projected"] = bool(solution["head_target_projected"])
	_last_solution["hand_orientation_offset_rad"] = float(solution["hand_orientation_offset_rad"])
	_last_solution["hand_orientation_offset_degrees"] = float(solution["hand_orientation_offset_degrees"])
	_last_solution["hand_direction"] = hand_direction
	_last_solution["grip_solver_error_px"] = float(solution["grip_error_px"])
	_last_solution["desired_shoulder_relative_rad"] = desired_shoulder_relative
	_last_solution["desired_elbow_relative_rad"] = desired_elbow_relative
	_last_solution["desired_wrist_relative_rad"] = desired_wrist_relative
	_last_solution["outward_direction"] = outward_direction
	_last_solution["preferred_bend_direction"] = preferred_bend_direction
	_last_solution["arc_center_angle_rad"] = outward_direction.angle()
	_last_solution["reach_arc_degrees"] = reach_arc_degrees
	_last_solution["reach_distance_px"] = requested_distance
	_last_solution["maximum_grip_reach_px"] = maximum_grip_reach
	_last_solution["minimum_grip_reach_px"] = minimum_grip_reach
	_last_solution["requested_grip_error_px"] = _requested_cursor_target_world.distance_to(_last_solution["desired_grip_world"])
	_last_solution["clearance_adjusted"] = bool(solution["head_target_projected"]) or absf(float(solution["hand_orientation_offset_degrees"])) > 0.01

func _get_visual_radius_px(body: RigidBody2D, fallback_radius: float) -> float:
	if not is_instance_valid(body):
		return fallback_radius
	var local_radius: float = fallback_radius
	if body.has_meta("visual_radius_px"):
		local_radius = float(body.get_meta("visual_radius_px"))
	else:
		var visual: Polygon2D = body.get_node_or_null("Visual") as Polygon2D
		if is_instance_valid(visual) and not visual.polygon.is_empty():
			for point in visual.polygon:
				local_radius = maxf(local_radius, absf(point.x))
	var body_scale: Vector2 = body.global_scale
	return local_radius * maxf(absf(body_scale.x), absf(body_scale.y))

func _set_rest_targets() -> void:
	if is_instance_valid(_shoulder_servo):
		_shoulder_servo.call("set_target_angle_offset", 0.0)
	if is_instance_valid(_elbow_servo):
		_elbow_servo.call("set_target_angle_offset", 0.0)
	if is_instance_valid(_wrist_servo):
		_wrist_servo.call("set_target_angle_offset", 0.0)
	_last_solution = {"valid": true, "side": _side, "reaching": false, "state": "REST"}

func get_debug_state() -> Dictionary:
	var state: Dictionary = _last_solution.duplicate(true)
	state["side"] = _side
	state["reaching"] = _reaching
	state["reach_arc_degrees"] = reach_arc_degrees
	state["raw_cursor_target"] = _requested_cursor_target_world
	state["filtered_cursor_target"] = _cursor_target_world
	if _references_valid():
		state["shoulder_world"] = _torso.to_global(_shoulder_anchor_local)
		state["actual_elbow_world"] = _upper_arm.to_global(_elbow_anchor_local)
		state["actual_wrist_world"] = _forearm.to_global(_wrist_anchor_local)
		state["actual_grip_world"] = _hand.to_global(_hand_grip_local)
		state["upper_arm_length_px"] = _upper_arm_length_px
		state["forearm_length_px"] = _forearm_length_px
		state["hand_length_px"] = _hand_length_px
		state["head_visual_radius_px"] = _head_visual_radius_px
		state["upper_arm_visual_radius_px"] = _upper_arm_visual_radius_px
		state["forearm_visual_radius_px"] = _forearm_visual_radius_px
		state["hand_visual_radius_px"] = _hand_visual_radius_px
	return state
