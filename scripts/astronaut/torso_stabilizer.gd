extends Node
## Applies game-assisted, torque-limited heading stabilization to the torso body.
## It reads grip and foot support state but does not take ownership of any joint.

const PhysicsUnitsScript = preload("res://scripts/physics/physics_units.gd")

const DEFAULT_HEADING_ROTATION_RATE_DEG_S: float = 120.0
const DEFAULT_FOOT_CONTACT_DWELL_SECONDS: float = 0.05
const DEFAULT_FREE_FLOATING_STRENGTH: float = 0.25
const DEFAULT_BRACED_STRENGTH: float = 1.0
const DEFAULT_OVERALL_STRENGTH: float = 1.0
const DEFAULT_STIFFNESS_NM_PER_RAD: float = 75.0
const DEFAULT_DAMPING_NMS_PER_RAD: float = 30.0
const DEFAULT_MAXIMUM_TORQUE_NM: float = 45.0
const SUPPORT_POINTS_FOR_FULL_STRENGTH: float = 2.0

var _rig: Node
var _torso: RigidBody2D
var _left_foot: RigidBody2D
var _right_foot: RigidBody2D
var _heading_local_axis: Vector2 = Vector2.DOWN
var _desired_heading_rad: float = 0.0
var _configured: bool = false
var _q_held: bool = false
var _e_held: bool = false
var _left_foot_contact_elapsed: float = 0.0
var _right_foot_contact_elapsed: float = 0.0
var _left_foot_braced: bool = false
var _right_foot_braced: bool = false

var enabled: bool = true
var heading_rotation_rate_deg_s: float = DEFAULT_HEADING_ROTATION_RATE_DEG_S
var overall_strength: float = DEFAULT_OVERALL_STRENGTH
var free_floating_strength: float = DEFAULT_FREE_FLOATING_STRENGTH
var braced_strength: float = DEFAULT_BRACED_STRENGTH
var stiffness_nm_per_rad: float = DEFAULT_STIFFNESS_NM_PER_RAD
var damping_nms_per_rad: float = DEFAULT_DAMPING_NMS_PER_RAD
var maximum_torque_nm: float = DEFAULT_MAXIMUM_TORQUE_NM

var last_heading_error_rad: float = 0.0
var last_raw_pd_torque_nm: float = 0.0
var last_scaled_torque_request_nm: float = 0.0
var last_applied_torque_nm: float = 0.0
var last_effective_maximum_torque_nm: float = 0.0
var last_support_points: int = 0
var last_support_strength: float = DEFAULT_FREE_FLOATING_STRENGTH

func _ready() -> void:
	process_physics_priority = -30
	set_physics_process(true)
	call_deferred("_configure_from_parent")

func _configure_from_parent() -> void:
	_rig = get_parent()
	if not is_instance_valid(_rig) or not _rig.has_method("get_body"):
		push_error("TorsoStabilizer requires an AstronautRig parent.")
		return

	_torso = _rig.call("get_body", "torso") as RigidBody2D
	var head: RigidBody2D = _rig.call("get_body", "head_neck") as RigidBody2D
	_left_foot = _rig.call("get_body", "left_foot") as RigidBody2D
	_right_foot = _rig.call("get_body", "right_foot") as RigidBody2D

	if not is_instance_valid(_torso) or not is_instance_valid(head):
		push_error("TorsoStabilizer could not resolve the torso and head bodies.")
		return
	if not is_instance_valid(_left_foot) or not is_instance_valid(_right_foot):
		push_error("TorsoStabilizer could not resolve both foot bodies.")
		return

	# Capture the actual torso-local direction from the torso origin toward the
	# head at initialization. This makes the desired heading match the visible
	# head-facing axis without assuming a particular authored rotation value.
	var initial_head_axis_local: Vector2 = _torso.to_local(head.global_position)
	if initial_head_axis_local.length_squared() > 0.0001:
		_heading_local_axis = initial_head_axis_local.normalized()
	_desired_heading_rad = get_actual_heading_rad()
	_configured = true

func _physics_process(delta: float) -> void:
	if not _configured or not is_instance_valid(_torso):
		return

	var turn_direction: float = get_turn_direction(_q_held, _e_held)
	if not is_zero_approx(turn_direction):
		_desired_heading_rad = advance_heading_target(
			_desired_heading_rad,
			turn_direction,
			heading_rotation_rate_deg_s,
			delta
		)

	_update_foot_bracing(delta)
	last_support_points = _count_support_points()
	last_support_strength = calculate_support_strength(
		last_support_points,
		free_floating_strength,
		braced_strength
	)

	last_heading_error_rad = wrapf(_desired_heading_rad - get_actual_heading_rad(), -PI, PI)
	var output: Dictionary = calculate_torque_output(
		last_heading_error_rad,
		_torso.angular_velocity,
		stiffness_nm_per_rad,
		damping_nms_per_rad,
		maximum_torque_nm,
		last_support_strength * overall_strength
	)
	last_raw_pd_torque_nm = float(output["raw_pd_torque_nm"])
	last_scaled_torque_request_nm = float(output["scaled_request_nm"])
	last_effective_maximum_torque_nm = float(output["effective_maximum_torque_nm"])
	last_applied_torque_nm = float(output["applied_torque_nm"]) if enabled else 0.0

	if enabled and not is_zero_approx(last_applied_torque_nm):
		var engine_torque: float = PhysicsUnitsScript.newton_meters_to_engine_torque(last_applied_torque_nm)
		_torso.apply_torque(engine_torque)

func _update_foot_bracing(delta: float) -> void:
	_left_foot_contact_elapsed = advance_contact_dwell(
		_left_foot_contact_elapsed,
		_has_external_contact(_left_foot),
		delta
	)
	_right_foot_contact_elapsed = advance_contact_dwell(
		_right_foot_contact_elapsed,
		_has_external_contact(_right_foot),
		delta
	)
	_left_foot_braced = is_foot_braced(_left_foot_contact_elapsed, DEFAULT_FOOT_CONTACT_DWELL_SECONDS)
	_right_foot_braced = is_foot_braced(_right_foot_contact_elapsed, DEFAULT_FOOT_CONTACT_DWELL_SECONDS)

func _has_external_contact(foot: RigidBody2D) -> bool:
	if not is_instance_valid(foot) or not foot.contact_monitor or foot.max_contacts_reported <= 0:
		return false
	# get_colliding_bodies() is real rigid-body contact reporting, not Area2D
	# overlap. All astronaut segments share this group and are excluded.
	var colliding_bodies: Array[Node2D] = foot.get_colliding_bodies()
	return contains_external_contact(colliding_bodies)

func _count_support_points() -> int:
	var active_grips: int = 0
	if is_instance_valid(_rig) and _rig.has_method("get_active_grip_count"):
		active_grips = int(_rig.call("get_active_grip_count"))
	return calculate_support_points(active_grips, _left_foot_braced, _right_foot_braced)

func get_actual_heading_rad() -> float:
	if not is_instance_valid(_torso):
		return _desired_heading_rad
	return _heading_local_axis.rotated(_torso.global_rotation).angle()

func get_desired_heading_rad() -> float:
	return _desired_heading_rad

func set_desired_heading_rad(value_rad: float) -> void:
	_desired_heading_rad = wrapf(value_rad, -PI, PI)

func set_turn_keys(q_held: bool, e_held: bool) -> void:
	_q_held = q_held
	_e_held = e_held

func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		last_applied_torque_nm = 0.0

func set_heading_rotation_rate(value_deg_s: float) -> void:
	heading_rotation_rate_deg_s = clampf(value_deg_s, 10.0, 360.0)

func set_overall_strength(value: float) -> void:
	overall_strength = clampf(value, 0.0, 2.0)

func set_free_floating_strength(value: float) -> void:
	free_floating_strength = clampf(value, 0.0, 1.0)

func set_braced_strength(value: float) -> void:
	braced_strength = clampf(value, 0.0, 1.0)

func get_debug_state() -> Dictionary:
	return {
		"configured": _configured,
		"enabled": enabled,
		"actual_heading_rad": get_actual_heading_rad(),
		"desired_heading_rad": _desired_heading_rad,
		"heading_error_rad": last_heading_error_rad,
		"angular_velocity_rad_s": _torso.angular_velocity if is_instance_valid(_torso) else 0.0,
		"raw_pd_torque_nm": last_raw_pd_torque_nm,
		"scaled_torque_request_nm": last_scaled_torque_request_nm,
		"applied_torque_nm": last_applied_torque_nm,
		"effective_maximum_torque_nm": last_effective_maximum_torque_nm,
		"maximum_torque_nm": maximum_torque_nm,
		"stiffness_nm_per_rad": stiffness_nm_per_rad,
		"damping_nms_per_rad": damping_nms_per_rad,
		"heading_rotation_rate_deg_s": heading_rotation_rate_deg_s,
		"overall_strength": overall_strength,
		"free_floating_strength": free_floating_strength,
		"braced_strength": braced_strength,
		"support_points": last_support_points,
		"support_strength": last_support_strength,
		"active_grips": int(_rig.call("get_active_grip_count")) if is_instance_valid(_rig) and _rig.has_method("get_active_grip_count") else 0,
		"left_foot_contact_elapsed": _left_foot_contact_elapsed,
		"right_foot_contact_elapsed": _right_foot_contact_elapsed,
		"left_foot_braced": _left_foot_braced,
		"right_foot_braced": _right_foot_braced,
		"q_held": _q_held,
		"e_held": _e_held
	}

static func get_turn_direction(q_held: bool, e_held: bool) -> float:
	# Godot 2D positive angular direction is clockwise (screen Y points down).
	# Q therefore subtracts from the world angle; E adds to it.
	return float(int(e_held) - int(q_held))

static func advance_heading_target(current_rad: float, turn_direction: float, rate_deg_s: float, delta: float) -> float:
	var next_heading: float = current_rad + turn_direction * deg_to_rad(rate_deg_s) * maxf(delta, 0.0)
	return wrapf(next_heading, -PI, PI)

static func advance_contact_dwell(current_elapsed: float, has_contact: bool, delta: float) -> float:
	if not has_contact:
		return 0.0
	return maxf(0.0, current_elapsed) + maxf(0.0, delta)

static func is_foot_braced(contact_elapsed: float, required_dwell_seconds: float = DEFAULT_FOOT_CONTACT_DWELL_SECONDS) -> bool:
	return contact_elapsed >= maxf(0.0, required_dwell_seconds)

static func calculate_support_points(active_grips: int, left_foot_braced: bool, right_foot_braced: bool) -> int:
	return maxi(0, active_grips) + int(left_foot_braced) + int(right_foot_braced)

static func calculate_support_strength(support_points: int, free_strength: float, braced_strength_value: float) -> float:
	var interpolation: float = clampf(float(maxi(0, support_points)) / SUPPORT_POINTS_FOR_FULL_STRENGTH, 0.0, 1.0)
	return lerpf(clampf(free_strength, 0.0, 1.0), clampf(braced_strength_value, 0.0, 1.0), interpolation)

static func calculate_torque_output(
	angle_error_rad: float,
	angular_velocity_rad_s: float,
	stiffness: float,
	damping: float,
	maximum_torque: float,
	effective_strength: float
) -> Dictionary:
	var strength: float = maxf(effective_strength, 0.0)
	var raw_pd: float = maxf(stiffness, 0.0) * angle_error_rad - maxf(damping, 0.0) * angular_velocity_rad_s
	var scaled_request: float = raw_pd * strength
	var effective_limit: float = maxf(maximum_torque, 0.0) * strength
	return {
		"raw_pd_torque_nm": raw_pd,
		"scaled_request_nm": scaled_request,
		"effective_maximum_torque_nm": effective_limit,
		"applied_torque_nm": clampf(scaled_request, -effective_limit, effective_limit)
	}

static func contains_external_contact(colliding_bodies: Array[Node2D]) -> bool:
	for collider in colliding_bodies:
		if is_instance_valid(collider) and not collider.is_in_group("astronaut_body"):
			return true
	return false
