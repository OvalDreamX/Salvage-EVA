extends Node
## One physical leg controller. IK chooses joint targets; the existing joint
## servos apply all articulation torque. No body transform or impulse is used.

const TwoBoneIKScript = preload("res://scripts/astronaut/two_bone_ik.gd")

const STATE_REST: String = "REST"
const STATE_ALIGN: String = "ALIGN"
const STATE_PROBE: String = "PROBE"
const STATE_KICK_READY: String = "KICK_READY"
const STATE_PUSH_OFF: String = "PUSH_OFF"
const STATE_RETRACT: String = "RETRACT"

const ALIGN_TIME_SECONDS: float = 0.10
const PROBE_TIME_SECONDS: float = 0.42
const READY_CONFIRM_SECONDS: float = 0.05
const PUSH_OFF_TIME_SECONDS: float = 0.28
const RETRACT_TIME_SECONDS: float = 0.32
const CONTACT_ALIGNMENT_TOLERANCE_DEGREES: float = 65.0
const PUSH_INTO_SURFACE_PX: float = 24.0

# Limits are angular offsets from a deliberately narrowed neutral/rest pose.
# The hip envelope prevents near-sideways splay or folding back toward the head.
const HIP_LIMIT_DEGREES: Vector2 = Vector2(-45.0, 45.0)
const LEFT_KNEE_LIMIT_DEGREES: Vector2 = Vector2(-15.0, 110.0)
const RIGHT_KNEE_LIMIT_DEGREES: Vector2 = Vector2(-110.0, 15.0)
const LEFT_ANKLE_LIMIT_DEGREES: Vector2 = Vector2(-45.0, 45.0)
const RIGHT_ANKLE_LIMIT_DEGREES: Vector2 = Vector2(-45.0, 45.0)

# Relative joint angles for a 17-degree outward thigh rest pose, a slight
# inward shank angle, and a near-axis foot orientation.
const LEFT_REST_RELATIVE_ANGLES_DEGREES: Vector3 = Vector3(-163.0, -27.0, 25.0)
const RIGHT_REST_RELATIVE_ANGLES_DEGREES: Vector3 = Vector3(163.0, 27.0, -25.0)

var _rig: Node2D
var _side: String
var _torso: RigidBody2D
var _thigh: RigidBody2D
var _lower_leg: RigidBody2D
var _foot: RigidBody2D
var _hip_servo: Node
var _knee_servo: Node
var _ankle_servo: Node
var _hip_anchor_local: Vector2
var _thigh_proximal_local: Vector2
var _thigh_distal_local: Vector2
var _lower_proximal_local: Vector2
var _lower_distal_local: Vector2
var _foot_proximal_local: Vector2
var _foot_distal_local: Vector2
var _thigh_length_px: float
var _lower_length_px: float
var _foot_length_px: float
var _state: String = STATE_REST
var _state_elapsed: float = 0.0
var _probe_start_world: Vector2 = Vector2.ZERO
var _target_world: Vector2 = Vector2.ZERO
var _push_target_world: Vector2 = Vector2.ZERO
var _push_direction_world: Vector2 = Vector2.ZERO
var _input_active: bool = false
var _requires_input_release: bool = false
var _contact_valid: bool = false
var _contact_alignment: float = 0.0
var _contact_world: Vector2 = Vector2.ZERO
var _contact_normal_world: Vector2 = Vector2.ZERO
var _contact_collider_name: String = ""
var _last_ik_solution: Dictionary = {}

func configure(
	rig: Node2D,
	side: String,
	torso: RigidBody2D,
	thigh: RigidBody2D,
	lower_leg: RigidBody2D,
	foot: RigidBody2D,
	hip_servo: Node,
	knee_servo: Node,
	ankle_servo: Node,
	hip_anchor_local: Vector2,
	thigh_proximal_local: Vector2,
	thigh_distal_local: Vector2,
	lower_proximal_local: Vector2,
	lower_distal_local: Vector2,
	foot_proximal_local: Vector2,
	foot_distal_local: Vector2
) -> void:
	_rig = rig
	_side = side
	_torso = torso
	_thigh = thigh
	_lower_leg = lower_leg
	_foot = foot
	_hip_servo = hip_servo
	_knee_servo = knee_servo
	_ankle_servo = ankle_servo
	_hip_anchor_local = hip_anchor_local
	_thigh_proximal_local = thigh_proximal_local
	_thigh_distal_local = thigh_distal_local
	_lower_proximal_local = lower_proximal_local
	_lower_distal_local = lower_distal_local
	_foot_proximal_local = foot_proximal_local
	_foot_distal_local = foot_distal_local
	_thigh_length_px = maxf(1.0, thigh_proximal_local.distance_to(thigh_distal_local))
	_lower_length_px = maxf(1.0, lower_proximal_local.distance_to(lower_distal_local))
	_foot_length_px = maxf(1.0, foot_proximal_local.distance_to(foot_distal_local))
	_configure_narrow_rest_pose()
	_apply_joint_limits()
	process_physics_priority = -20
	set_physics_process(true)
	_set_motor_active(false)

func _configure_narrow_rest_pose() -> void:
	## Rebase servo neutral angles so the chain returns to a 17-degree
	## outward thigh pose. No rigid-body transform or velocity is assigned.
	var rest_angles: Vector3 = get_rest_relative_angles_degrees(_side)
	for joint_data in [[_hip_servo, rest_angles.x], [_knee_servo, rest_angles.y], [_ankle_servo, rest_angles.z]]:
		var servo: Node = joint_data[0] as Node
		if is_instance_valid(servo) and servo.has_method("set_neutral_relative_angle"):
			servo.call("set_neutral_relative_angle", deg_to_rad(float(joint_data[1])))
		else:
			push_error("LegController %s could not set its narrow neutral pose." % _side)

func _apply_joint_limits() -> void:
	for joint_name in ["hip", "knee", "ankle"]:
		var servo: Node = _get_joint_servo(joint_name)
		if not is_instance_valid(servo) or not servo.has_method("set_angle_limits"):
			push_error("LegController %s could not configure the %s joint soft limits." % [_side, joint_name])
			continue
		var limits_degrees: Vector2 = get_joint_limit_degrees(_side, joint_name)
		servo.call("set_angle_limits", deg_to_rad(limits_degrees.x), deg_to_rad(limits_degrees.y))

func _get_joint_servo(joint_name: String) -> Node:
	match joint_name:
		"hip":
			return _hip_servo
		"knee":
			return _knee_servo
		"ankle":
			return _ankle_servo
	return null

func set_aim_input(active: bool, target_world: Vector2) -> void:
	if not active:
		_input_active = false
		_requires_input_release = false
		if _state == STATE_ALIGN or _state == STATE_PROBE:
			_begin_retract()
		return

	# One kick per continuous CTRL hold. Releasing and pressing again rearms
	# the leg, preventing repeated servo loading against the same surface.
	if _requires_input_release:
		_input_active = false
		return

	_input_active = true
	_target_world = target_world
	if _state == STATE_REST:
		_begin_align()

func _physics_process(delta: float) -> void:
	if not _references_valid():
		return
	var step: float = maxf(delta, 0.0)
	_state_elapsed += step

	match _state:
		STATE_REST:
			_set_motor_active(false)
		STATE_ALIGN:
			if _input_active:
				_update_leg_ik(_target_world)
				if _state_elapsed >= ALIGN_TIME_SECONDS:
					_state = STATE_PROBE
					_state_elapsed = 0.0
					_probe_start_world = _get_foot_tip_world()
			else:
				_begin_retract()
		STATE_PROBE:
			if not _input_active:
				_begin_retract()
				return
			var probe_fraction: float = clampf(_state_elapsed / PROBE_TIME_SECONDS, 0.0, 1.0)
			var probe_target: Vector2 = _probe_start_world.lerp(_target_world, probe_fraction)
			_update_leg_ik(probe_target)
			var assessment: Dictionary = _assess_physical_contacts()
			_contact_valid = bool(assessment.get("valid", false))
			_contact_alignment = float(assessment.get("alignment", 0.0))
			if _contact_valid:
				_begin_kick_ready(assessment)
		STATE_KICK_READY:
			var ready_assessment: Dictionary = _assess_physical_contacts()
			if not bool(ready_assessment.get("valid", false)):
				_contact_valid = false
				if _input_active:
					_state = STATE_PROBE
					_state_elapsed = 0.0
				else:
					_begin_retract()
			else:
				_contact_valid = true
				_contact_alignment = float(ready_assessment.get("alignment", 0.0))
				if _state_elapsed >= READY_CONFIRM_SECONDS:
					_begin_push_off(ready_assessment)
		STATE_PUSH_OFF:
			var remaining_contacts: Array[Dictionary] = _foot.call("get_contact_snapshot")
			if remaining_contacts.is_empty():
				_begin_retract()
			else:
				_update_leg_ik(_push_target_world)
				if _state == STATE_PUSH_OFF and _state_elapsed >= PUSH_OFF_TIME_SECONDS:
					_begin_retract()
		STATE_RETRACT:
			_set_rest_targets()
			if _state_elapsed >= RETRACT_TIME_SECONDS:
				_state = STATE_REST
				_state_elapsed = 0.0
				_input_active = false
				_contact_valid = false
				_set_motor_active(false)

func _begin_align() -> void:
	_state = STATE_ALIGN
	_state_elapsed = 0.0
	_contact_valid = false
	_contact_alignment = 0.0
	_contact_collider_name = ""
	_set_motor_active(true)
	_update_leg_ik(_target_world)

func _begin_kick_ready(assessment: Dictionary) -> void:
	_state = STATE_KICK_READY
	_state_elapsed = 0.0
	_contact_world = Vector2(assessment["contact_world"])
	_contact_normal_world = Vector2(assessment["push_direction_world"])
	_contact_collider_name = String(assessment.get("collider_name", ""))

func _begin_push_off(assessment: Dictionary) -> void:
	_state = STATE_PUSH_OFF
	_state_elapsed = 0.0
	_requires_input_release = true
	_input_active = false
	_contact_world = Vector2(assessment["contact_world"])
	_push_direction_world = Vector2(assessment["push_direction_world"]).normalized()
	_contact_normal_world = _push_direction_world
	_contact_collider_name = String(assessment.get("collider_name", ""))
	# Move the commanded foot point slightly through the contacted surface.
	# The collision solver prevents penetration and supplies the reaction force.
	# This is a servo target, not a positional correction or impulse.
	_push_target_world = _contact_world - _push_direction_world * PUSH_INTO_SURFACE_PX

func _begin_retract() -> void:
	if _state == STATE_REST or _state == STATE_RETRACT:
		return
	_state = STATE_RETRACT
	_state_elapsed = 0.0
	_set_motor_active(true)
	_set_rest_targets()

func _set_rest_targets() -> void:
	if is_instance_valid(_hip_servo):
		_hip_servo.call("set_target_angle_offset", 0.0)
	if is_instance_valid(_knee_servo):
		_knee_servo.call("set_target_angle_offset", 0.0)
	if is_instance_valid(_ankle_servo):
		_ankle_servo.call("set_target_angle_offset", 0.0)

func _set_motor_active(active: bool) -> void:
	for servo in [_hip_servo, _knee_servo, _ankle_servo]:
		if is_instance_valid(servo):
			servo.call("set_control_mode", active)

func _update_leg_ik(target_world: Vector2) -> void:
	var hip_world: Vector2 = _torso.to_global(_hip_anchor_local)
	var requested: Vector2 = target_world - hip_world
	var fallback_direction: Vector2 = Vector2.DOWN.rotated(_torso.global_rotation)
	var aim_direction: Vector2 = requested.normalized() if requested.length_squared() > 0.0001 else fallback_direction
	var ankle_target_world: Vector2 = target_world - aim_direction * (_foot_length_px * 0.78)
	var bend_sign: float = bend_sign_for_aim(_side, aim_direction, _torso.global_rotation)
	var solution: Dictionary = TwoBoneIKScript.solve(
		hip_world,
		ankle_target_world,
		_thigh_length_px,
		_lower_length_px,
		bend_sign
	)
	if solution.is_empty():
		_last_ik_solution = {"valid": false, "reason": "Invalid leg link lengths."}
		return

	var knee_world: Vector2 = Vector2(solution["elbow"])
	var ankle_world: Vector2 = Vector2(solution["target"])
	var thigh_direction: Vector2 = (knee_world - hip_world).normalized()
	var lower_direction: Vector2 = (ankle_world - knee_world).normalized()
	var foot_direction: Vector2 = (target_world - ankle_world).normalized()
	if foot_direction.length_squared() <= 0.0001:
		foot_direction = lower_direction
	var desired_thigh_rotation: float = Vector2.UP.angle_to(thigh_direction)
	var desired_lower_rotation: float = Vector2.UP.angle_to(lower_direction)
	var desired_foot_rotation: float = Vector2.UP.angle_to(foot_direction)
	var desired_hip_relative: float = wrapf(desired_thigh_rotation - _torso.global_rotation, -PI, PI)
	var desired_knee_relative: float = wrapf(desired_lower_rotation - desired_thigh_rotation, -PI, PI)
	var desired_ankle_relative: float = wrapf(desired_foot_rotation - desired_lower_rotation, -PI, PI)
	_hip_servo.call("set_target_relative_angle", desired_hip_relative)
	_knee_servo.call("set_target_relative_angle", desired_knee_relative)
	_ankle_servo.call("set_target_relative_angle", desired_ankle_relative)
	var hip_limits: Dictionary = _get_joint_limit_debug(_hip_servo)
	var knee_limits: Dictionary = _get_joint_limit_debug(_knee_servo)
	var ankle_limits: Dictionary = _get_joint_limit_debug(_ankle_servo)
	var any_target_clipped: bool = bool(hip_limits.get("target_clipped", false)) or bool(knee_limits.get("target_clipped", false)) or bool(ankle_limits.get("target_clipped", false))
	var any_actual_outside: bool = bool(hip_limits.get("current_angle_outside_limits", false)) or bool(knee_limits.get("current_angle_outside_limits", false)) or bool(ankle_limits.get("current_angle_outside_limits", false))
	_last_ik_solution = {
		"valid": true,
		"hip_world": hip_world,
		"knee_world": knee_world,
		"ankle_world": ankle_world,
		"foot_target_world": target_world,
		"desired_hip_relative_rad": desired_hip_relative,
		"desired_knee_relative_rad": desired_knee_relative,
		"desired_ankle_relative_rad": desired_ankle_relative,
		"joint_limits": {"hip": hip_limits, "knee": knee_limits, "ankle": ankle_limits},
		"target_clipped": any_target_clipped,
		"actual_outside_limits": any_actual_outside,
		"limit_saturated": any_target_clipped or any_actual_outside
	}

func _get_joint_limit_debug(servo: Node) -> Dictionary:
	if not is_instance_valid(servo) or not servo.has_method("get_debug_state"):
		return {}
	var servo_state: Dictionary = servo.call("get_debug_state")
	return {
		"minimum_deg": rad_to_deg(float(servo_state.get("minimum_angle_offset_rad", 0.0))),
		"maximum_deg": rad_to_deg(float(servo_state.get("maximum_angle_offset_rad", 0.0))),
		"requested_deg": rad_to_deg(float(servo_state.get("requested_target_angle_offset_rad", 0.0))),
		"target_deg": rad_to_deg(float(servo_state.get("target_angle_offset_rad", 0.0))),
		"actual_deg": rad_to_deg(float(servo_state.get("current_angle_offset_rad", 0.0))),
		"target_clipped": bool(servo_state.get("target_clipped", false)),
		"current_angle_outside_limits": bool(servo_state.get("current_angle_outside_limits", false)),
		"limit_error_deg": rad_to_deg(float(servo_state.get("limit_error_rad", 0.0)))
	}

func _assess_physical_contacts() -> Dictionary:
	if not is_instance_valid(_foot) or not _foot.has_method("get_contact_snapshot"):
		return {"valid": false, "contact": false, "alignment": 0.0}
	var records: Array[Dictionary] = _foot.call("get_contact_snapshot")
	if records.is_empty():
		return {"valid": false, "contact": false, "alignment": 0.0}
	var hip_world: Vector2 = _torso.to_global(_hip_anchor_local)
	var best: Dictionary = {}
	var best_alignment: float = -1.0
	for record in records:
		var contact_world: Vector2 = Vector2(record.get("contact_world", _foot.global_position))
		var raw_normal: Vector2 = Vector2(record.get("normal_world", Vector2.ZERO)).normalized()
		var hip_direction: Vector2 = (hip_world - contact_world).normalized()
		if raw_normal.length_squared() <= 0.0001 or hip_direction.length_squared() <= 0.0001:
			if best.is_empty():
				best = {"valid": false, "contact": true, "alignment": 0.0}
			continue
		# Normal sign depends on contact ordering, so use the absolute projection
		# for geometry quality, then orient the push direction toward the astronaut.
		var alignment: float = absf(raw_normal.dot(hip_direction))
		if alignment > best_alignment:
			best_alignment = alignment
			var push_direction: Vector2 = raw_normal if raw_normal.dot(hip_direction) >= 0.0 else -raw_normal
			var collider_object: Object = record.get("collider") as Object
			var collider_name: String = String((collider_object as Node).name) if collider_object is Node else "external surface"
			best = {
				"valid": is_contact_alignment_valid(raw_normal, hip_direction),
				"contact": true,
				"alignment": alignment,
				"contact_world": contact_world,
				"push_direction_world": push_direction,
				"collider_name": collider_name
			}
	if best.is_empty():
		return {"valid": false, "contact": false, "alignment": 0.0}
	return best

func get_opposite_aim_target(mouse_world: Vector2) -> Vector2:
	## Reflect the mouse through the hip: feet -> hip -> mouse lie on one line.
	if not is_instance_valid(_torso):
		return mouse_world
	var hip_world: Vector2 = _torso.to_global(_hip_anchor_local)
	var headward_fallback: Vector2 = Vector2.UP.rotated(_torso.global_rotation)
	return calculate_opposite_aim_target(mouse_world, hip_world, headward_fallback)

static func calculate_opposite_aim_target(mouse_world: Vector2, hip_world: Vector2, headward_fallback: Vector2 = Vector2.UP) -> Vector2:
	var mouse_from_hip: Vector2 = mouse_world - hip_world
	if mouse_from_hip.length_squared() <= 0.0001:
		var fallback: Vector2 = headward_fallback.normalized()
		if fallback.length_squared() <= 0.0001:
			fallback = Vector2.UP
		return hip_world - fallback * 100.0
	return hip_world - mouse_from_hip

static func get_rest_relative_angles_degrees(side: String) -> Vector3:
	if side == "left":
		return LEFT_REST_RELATIVE_ANGLES_DEGREES
	if side == "right":
		return RIGHT_REST_RELATIVE_ANGLES_DEGREES
	return Vector3.ZERO

func get_target_cost(target_world: Vector2) -> float:
	if not _references_valid():
		return INF
	var hip_world: Vector2 = _torso.to_global(_hip_anchor_local)
	var tip_world: Vector2 = _get_foot_tip_world()
	var total_reach: float = _thigh_length_px + _lower_length_px + _foot_length_px
	var requested_reach: float = hip_world.distance_to(target_world)
	var reach_penalty: float = absf(requested_reach - total_reach * 0.72) * 0.35
	return tip_world.distance_to(target_world) + reach_penalty

func _get_foot_tip_world() -> Vector2:
	return _foot.to_global(_foot_distal_local) if is_instance_valid(_foot) else Vector2.ZERO

func _references_valid() -> bool:
	return (
		is_instance_valid(_rig)
		and is_instance_valid(_torso)
		and is_instance_valid(_thigh)
		and is_instance_valid(_lower_leg)
		and is_instance_valid(_foot)
		and is_instance_valid(_hip_servo)
		and is_instance_valid(_knee_servo)
		and is_instance_valid(_ankle_servo)
	)

func get_debug_state() -> Dictionary:
	var assessment: Dictionary = _assess_physical_contacts()
	var joint_limits_debug: Dictionary = _last_ik_solution.get("joint_limits", {})
	var status: String = _state
	if _state == STATE_PROBE and bool(assessment.get("contact", false)) and not bool(assessment.get("valid", false)):
		status = "CONTACT BUT POOR ALIGNMENT"
	elif (_state == STATE_PROBE or _state == STATE_ALIGN) and bool(_last_ik_solution.get("limit_saturated", false)):
		status = "LIMITED REACH"
	elif _state == STATE_PROBE or _state == STATE_ALIGN:
		status = "SEARCHING"
	return {
		"side": _side,
		"state": _state,
		"status": status,
		"input_active": _input_active,
		"requires_input_release": _requires_input_release,
		"contact": bool(assessment.get("contact", false)),
		"contact_valid": bool(assessment.get("valid", false)),
		"contact_alignment": float(assessment.get("alignment", 0.0)),
		"contact_world": _contact_world,
		"push_direction_world": _push_direction_world,
		"collider_name": _contact_collider_name,
		"foot_tip_world": _get_foot_tip_world(),
		"target_world": _target_world,
		"rest_relative_angles_degrees": get_rest_relative_angles_degrees(_side),
		"push_target_world": _push_target_world,
		"joint_limits": joint_limits_debug.duplicate(true),
		"limit_saturated": bool(_last_ik_solution.get("limit_saturated", false)),
		"ik": _last_ik_solution.duplicate(true)
	}

static func get_joint_limit_degrees(side: String, joint_name: String) -> Vector2:
	match joint_name:
		"hip":
			return HIP_LIMIT_DEGREES
		"knee":
			if side == "left":
				return LEFT_KNEE_LIMIT_DEGREES
			if side == "right":
				return RIGHT_KNEE_LIMIT_DEGREES
			return Vector2.ZERO
		"ankle":
			if side == "left":
				return LEFT_ANKLE_LIMIT_DEGREES
			if side == "right":
				return RIGHT_ANKLE_LIMIT_DEGREES
			return Vector2.ZERO
	return Vector2.ZERO

static func bend_sign_for_aim(side: String, aim_direction_world: Vector2, torso_rotation_rad: float) -> float:
	if aim_direction_world.length_squared() <= 0.0001:
		return 1.0 if side == "left" else -1.0
	var outward_sign: float = -1.0 if side == "left" else 1.0
	var outward_direction: Vector2 = Vector2.RIGHT.rotated(torso_rotation_rad) * outward_sign
	# TwoBoneIK's positive branch bends 90 degrees clockwise from the aim
	# direction. Choose the branch that places the knee on the astronaut's
	# outward side. At the exact sideways tie, retain a deterministic side bias.
	var positive_branch_direction: Vector2 = aim_direction_world.normalized().rotated(PI * 0.5)
	var outward_alignment: float = positive_branch_direction.dot(outward_direction)
	if absf(outward_alignment) <= 0.0001:
		return -outward_sign
	return 1.0 if outward_alignment > 0.0 else -1.0

static func is_contact_alignment_valid(normal_world: Vector2, hip_to_contact: Vector2, tolerance_degrees: float = CONTACT_ALIGNMENT_TOLERANCE_DEGREES) -> bool:
	if normal_world.length_squared() <= 0.0001 or hip_to_contact.length_squared() <= 0.0001:
		return false
	var alignment: float = absf(normal_world.normalized().dot(hip_to_contact.normalized()))
	return alignment >= cos(deg_to_rad(clampf(tolerance_degrees, 0.0, 90.0)))

static func make_push_target(contact_world: Vector2, push_direction_world: Vector2, penetration_px: float = PUSH_INTO_SURFACE_PX) -> Vector2:
	return contact_world - push_direction_world.normalized() * maxf(0.0, penetration_px)
