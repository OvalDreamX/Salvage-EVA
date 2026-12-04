extends Node
## Single motor authority for one physical pin joint.
## Applies equal-and-opposite PD torque with soft angular-range correction.
## The same controller has explicit ACTIVE and REST gains; it never competes
## with a second controller for ownership of the joint.

const PhysicsUnitsScript = preload("res://scripts/physics/physics_units.gd")

enum ControlMode { REST, ACTIVE }

var _body_a: RigidBody2D
var _body_b: RigidBody2D
var _neutral_relative_angle_rad: float = 0.0
var target_angle_offset_rad: float = 0.0
var minimum_angle_offset_rad: float = -PI
var maximum_angle_offset_rad: float = PI
var stiffness_nm_per_rad: float = 0.0
var damping_nms_per_rad: float = 0.0
var maximum_torque_nm: float = 0.0
## Optional limit on how quickly the commanded joint reference moves.
## Zero preserves the legacy instantaneous reference behavior.
var maximum_target_angular_velocity_rad_s: float = 0.0
var commanded_target_angle_offset_rad: float = 0.0
var enabled: bool = true
var control_mode: int = ControlMode.REST
var muscle_force_multiplier: float = 1.0
var rest_joint_resistance_multiplier: float = 1.0
var last_torque_nm: float = 0.0
var last_requested_torque_nm: float = 0.0
var current_angle_offset_rad: float = 0.0

func configure(
	body_a: RigidBody2D,
	body_b: RigidBody2D,
	stiffness: float,
	damping: float,
	maximum_torque: float,
	minimum_angle_degrees: float,
	maximum_angle_degrees: float
) -> void:
	_body_a = body_a
	_body_b = body_b
	stiffness_nm_per_rad = maxf(0.0, stiffness)
	damping_nms_per_rad = maxf(0.0, damping)
	maximum_torque_nm = maxf(0.0, maximum_torque)
	_neutral_relative_angle_rad = wrapf(body_b.global_rotation - body_a.global_rotation, -PI, PI)
	minimum_angle_offset_rad = deg_to_rad(minimum_angle_degrees)
	maximum_angle_offset_rad = deg_to_rad(maximum_angle_degrees)
	if minimum_angle_offset_rad > maximum_angle_offset_rad:
		var temporary_limit: float = minimum_angle_offset_rad
		minimum_angle_offset_rad = maximum_angle_offset_rad
		maximum_angle_offset_rad = temporary_limit
	target_angle_offset_rad = 0.0
	commanded_target_angle_offset_rad = 0.0
	set_physics_process(true)

func set_target_angle_offset(target_offset_rad: float) -> void:
	target_angle_offset_rad = clampf(target_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)

func set_maximum_target_angular_velocity(maximum_rad_per_second: float) -> void:
	maximum_target_angular_velocity_rad_s = maxf(0.0, maximum_rad_per_second)

func set_target_relative_angle(target_relative_angle_rad: float) -> void:
	## Accepts a desired child-minus-parent world-relative angle.
	## Converts it to this servo's offset from the captured neutral pose.
	var target_offset: float = wrapf(target_relative_angle_rad - _neutral_relative_angle_rad, -PI, PI)
	set_target_angle_offset(target_offset)

func get_neutral_relative_angle() -> float:
	return _neutral_relative_angle_rad

func set_enabled(should_enable: bool) -> void:
	enabled = should_enable
	if not enabled:
		last_torque_nm = 0.0

func set_control_mode(is_active: bool) -> void:
	var next_mode: int = ControlMode.ACTIVE if is_active else ControlMode.REST
	if control_mode == next_mode:
		return
	control_mode = next_mode
	if control_mode == ControlMode.REST:
		set_target_angle_offset(0.0)

func set_strength_multipliers(muscle_force: float, rest_resistance: float) -> void:
	muscle_force_multiplier = clampf(muscle_force, 0.0, 2.0)
	rest_joint_resistance_multiplier = clampf(rest_resistance, 0.0, 2.0)

func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(_body_a) or not is_instance_valid(_body_b):
		last_torque_nm = 0.0
		last_requested_torque_nm = 0.0
		return

	if maximum_target_angular_velocity_rad_s > 0.0:
		var target_difference: float = target_angle_offset_rad - commanded_target_angle_offset_rad
		var maximum_target_step: float = maximum_target_angular_velocity_rad_s * delta
		commanded_target_angle_offset_rad += clampf(target_difference, -maximum_target_step, maximum_target_step)
	else:
		commanded_target_angle_offset_rad = target_angle_offset_rad

	commanded_target_angle_offset_rad = clampf(commanded_target_angle_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)
	var relative_angle: float = wrapf(_body_b.global_rotation - _body_a.global_rotation, -PI, PI)
	current_angle_offset_rad = wrapf(relative_angle - _neutral_relative_angle_rad, -PI, PI)
	var angle_error: float = wrapf(commanded_target_angle_offset_rad - current_angle_offset_rad, -PI, PI)
	var relative_angular_velocity: float = _body_b.angular_velocity - _body_a.angular_velocity
	var raw_pd_request: float = stiffness_nm_per_rad * angle_error - damping_nms_per_rad * relative_angular_velocity
	var mode_output: Dictionary = calculate_mode_output(
		raw_pd_request,
		maximum_torque_nm,
		control_mode == ControlMode.ACTIVE,
		muscle_force_multiplier,
		rest_joint_resistance_multiplier
	)
	last_requested_torque_nm = float(mode_output["requested_torque_nm"])
	last_torque_nm = float(mode_output["applied_torque_nm"])

	var engine_torque: float = PhysicsUnitsScript.newton_meters_to_engine_torque(last_torque_nm)
	_body_a.apply_torque(-engine_torque)
	_body_b.apply_torque(engine_torque)

func get_debug_state() -> Dictionary:
	return {
		"target_angle_offset_rad": target_angle_offset_rad,
		"commanded_target_angle_offset_rad": commanded_target_angle_offset_rad,
		"maximum_target_angular_velocity_rad_s": maximum_target_angular_velocity_rad_s,
		"current_angle_offset_rad": current_angle_offset_rad,
		"minimum_angle_offset_rad": minimum_angle_offset_rad,
		"maximum_angle_offset_rad": maximum_angle_offset_rad,
		"stiffness_nm_per_rad": stiffness_nm_per_rad,
		"damping_nms_per_rad": damping_nms_per_rad,
		"maximum_torque_nm": maximum_torque_nm,
		"last_requested_torque_nm": last_requested_torque_nm,
		"last_torque_nm": last_torque_nm,
		"control_mode": "ACTIVE" if control_mode == ControlMode.ACTIVE else "REST",
		"muscle_force_multiplier": muscle_force_multiplier,
		"rest_joint_resistance_multiplier": rest_joint_resistance_multiplier,
		"enabled": enabled
	}

static func calculate_mode_output(
	requested_torque_nm: float,
	maximum_torque_nm_value: float,
	is_active: bool,
	muscle_force: float,
	rest_resistance: float
) -> Dictionary:
	var multiplier: float = clampf(muscle_force if is_active else rest_resistance, 0.0, 2.0)
	var scaled_request: float = requested_torque_nm * multiplier
	var scaled_limit: float = maxf(maximum_torque_nm_value, 0.0) * multiplier
	return {
		"multiplier": multiplier,
		"requested_torque_nm": scaled_request,
		"maximum_torque_nm": scaled_limit,
		"applied_torque_nm": clampf(scaled_request, -scaled_limit, scaled_limit)
	}
