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
## Raw requested target, before the configured soft range is applied.
var requested_target_angle_offset_rad: float = 0.0
var target_angle_offset_rad: float = 0.0
var minimum_angle_offset_rad: float = -PI
var maximum_angle_offset_rad: float = PI
## Enabled only for joints that explicitly configure a bounded soft range.
## Unconfigured legacy joints retain their previous wrapped-angle behavior.
var bounded_angle_control_enabled: bool = false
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
	bounded_angle_control_enabled = false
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
	requested_target_angle_offset_rad = 0.0
	target_angle_offset_rad = 0.0
	commanded_target_angle_offset_rad = 0.0
	set_physics_process(true)

## Replaces the configured soft range without changing the captured neutral pose.
## Limits are offsets from the neutral relative angle, not absolute world angles.
func set_angle_limits(minimum_offset_rad: float, maximum_offset_rad: float) -> void:
	minimum_angle_offset_rad = minf(minimum_offset_rad, maximum_offset_rad)
	maximum_angle_offset_rad = maxf(minimum_offset_rad, maximum_offset_rad)
	bounded_angle_control_enabled = true
	target_angle_offset_rad = clamp_angle_offset(requested_target_angle_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)
	commanded_target_angle_offset_rad = clamp_angle_offset(commanded_target_angle_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)

func set_target_angle_offset(target_offset_rad: float) -> void:
	requested_target_angle_offset_rad = target_offset_rad
	target_angle_offset_rad = clamp_angle_offset(target_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)

func set_maximum_target_angular_velocity(maximum_rad_per_second: float) -> void:
	maximum_target_angular_velocity_rad_s = maxf(0.0, maximum_rad_per_second)

func set_target_relative_angle(target_relative_angle_rad: float) -> void:
	## Accepts a desired child-minus-parent world-relative angle.
	## Converts it to this servo's offset from the captured neutral pose.
	var target_offset: float = wrapf(target_relative_angle_rad - _neutral_relative_angle_rad, -PI, PI)
	set_target_angle_offset(target_offset)

## Rebase the reference pose without teleporting either connected rigid body.
## The existing PD servo moves the joint toward this neutral through torque.
func set_neutral_relative_angle(relative_angle_rad: float) -> void:
	_neutral_relative_angle_rad = wrapf(relative_angle_rad, -PI, PI)
	requested_target_angle_offset_rad = 0.0
	target_angle_offset_rad = 0.0
	commanded_target_angle_offset_rad = 0.0
	current_angle_offset_rad = wrapf(
		_body_b.global_rotation - _body_a.global_rotation - _neutral_relative_angle_rad,
		-PI,
		PI
	) if is_instance_valid(_body_a) and is_instance_valid(_body_b) else 0.0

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
	if bounded_angle_control_enabled:
		angle_error = calculate_bounded_angle_error(
			commanded_target_angle_offset_rad,
			current_angle_offset_rad,
			minimum_angle_offset_rad,
			maximum_angle_offset_rad
		)
	var relative_angular_velocity: float = _body_b.angular_velocity - _body_a.angular_velocity
	var raw_pd_request: float = calculate_pd_request(angle_error, relative_angular_velocity, stiffness_nm_per_rad, damping_nms_per_rad)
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
	var limit_error_rad: float = calculate_limit_restoring_error(current_angle_offset_rad, minimum_angle_offset_rad, maximum_angle_offset_rad)
	return {
		"requested_target_angle_offset_rad": requested_target_angle_offset_rad,
		"target_angle_offset_rad": target_angle_offset_rad,
		"target_clipped": is_target_saturated(requested_target_angle_offset_rad, target_angle_offset_rad),
		"current_angle_outside_limits": not is_zero_approx(limit_error_rad),
		"limit_error_rad": limit_error_rad,
		"commanded_target_angle_offset_rad": commanded_target_angle_offset_rad,
		"maximum_target_angular_velocity_rad_s": maximum_target_angular_velocity_rad_s,
		"current_angle_offset_rad": current_angle_offset_rad,
		"minimum_angle_offset_rad": minimum_angle_offset_rad,
		"maximum_angle_offset_rad": maximum_angle_offset_rad,
		"bounded_angle_control_enabled": bounded_angle_control_enabled,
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

## Returns an offset clamped to the sorted soft-limit interval.
static func clamp_angle_offset(value_rad: float, minimum_rad: float, maximum_rad: float) -> float:
	return clampf(value_rad, minf(minimum_rad, maximum_rad), maxf(minimum_rad, maximum_rad))

static func is_target_saturated(requested_rad: float, accepted_rad: float, tolerance_rad: float = 0.0001) -> bool:
	return absf(requested_rad - accepted_rad) > maxf(0.0, tolerance_rad)

## Signed amount required to return an out-of-range physical joint to its nearest limit.
## Zero means the current pose is inside the configured interval.
static func calculate_limit_restoring_error(current_rad: float, minimum_rad: float, maximum_rad: float) -> float:
	var lower: float = minf(minimum_rad, maximum_rad)
	var upper: float = maxf(minimum_rad, maximum_rad)
	if current_rad < lower:
		return lower - current_rad
	if current_rad > upper:
		return upper - current_rad
	return 0.0

static func calculate_bounded_angle_error(
	target_rad: float,
	current_rad: float,
	minimum_rad: float,
	maximum_rad: float
) -> float:
	var lower: float = minf(minimum_rad, maximum_rad)
	var upper: float = maxf(minimum_rad, maximum_rad)
	# If an external load has pushed the joint out of range, first drive it
	# toward the nearest permitted boundary. Do not wrap this correction.
	if current_rad < lower:
		return lower - current_rad
	if current_rad > upper:
		return upper - current_rad
	# Within a bounded interval, use the direct difference. Wrapping here could
	# choose the shorter route through the forbidden side of the angular range.
	return clamp_angle_offset(target_rad, lower, upper) - current_rad

static func calculate_pd_request(angle_error_rad: float, relative_angular_velocity_rad_s: float, stiffness: float, damping: float) -> float:
	return maxf(0.0, stiffness) * angle_error_rad - maxf(0.0, damping) * relative_angular_velocity_rad_s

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
