extends Node
## Single motor authority for one physical pin joint.
## Applies equal-and-opposite PD torque and soft angular-range correction.
## Native PinJoint2D angular limits are deliberately unused due their reported
## reliability issues in current Godot 4.x 2D physics; see release notes.

const PhysicsUnitsScript = preload("res://scripts/physics/physics_units.gd")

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
var last_torque_nm: float = 0.0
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
	target_angle_offset_rad = clampf(
		target_offset_rad,
		minimum_angle_offset_rad,
		maximum_angle_offset_rad
	)

func set_maximum_target_angular_velocity(maximum_rad_per_second: float) -> void:
	maximum_target_angular_velocity_rad_s = maxf(0.0, maximum_rad_per_second)

func set_target_relative_angle(target_relative_angle_rad: float) -> void:
	## Accepts a desired child-minus-parent world-relative angle.
	## Converts it to this servo's offset from the captured neutral pose.
	var target_offset: float = wrapf(
		target_relative_angle_rad - _neutral_relative_angle_rad,
		-PI,
		PI
	)
	set_target_angle_offset(target_offset)

func get_neutral_relative_angle() -> float:
	return _neutral_relative_angle_rad

func set_enabled(should_enable: bool) -> void:
	enabled = should_enable
	if not enabled:
		last_torque_nm = 0.0

func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(_body_a) or not is_instance_valid(_body_b):
		last_torque_nm = 0.0
		return

	if maximum_target_angular_velocity_rad_s > 0.0:
		var target_difference: float = target_angle_offset_rad - commanded_target_angle_offset_rad
		var maximum_target_step: float = maximum_target_angular_velocity_rad_s * delta
		commanded_target_angle_offset_rad += clampf(target_difference, -maximum_target_step, maximum_target_step)
	else:
		commanded_target_angle_offset_rad = target_angle_offset_rad

	commanded_target_angle_offset_rad = clampf(
		commanded_target_angle_offset_rad,
		minimum_angle_offset_rad,
		maximum_angle_offset_rad
	)

	var relative_angle: float = wrapf(
		_body_b.global_rotation - _body_a.global_rotation,
		-PI,
		PI
	)
	current_angle_offset_rad = wrapf(relative_angle - _neutral_relative_angle_rad, -PI, PI)
	var clamped_target: float = clampf(
		commanded_target_angle_offset_rad,
		minimum_angle_offset_rad,
		maximum_angle_offset_rad
	)
	var angle_error: float = wrapf(clamped_target - current_angle_offset_rad, -PI, PI)
	var relative_angular_velocity: float = _body_b.angular_velocity - _body_a.angular_velocity
	var requested_torque_nm: float = stiffness_nm_per_rad * angle_error - damping_nms_per_rad * relative_angular_velocity
	last_torque_nm = clampf(requested_torque_nm, -maximum_torque_nm, maximum_torque_nm)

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
		"last_torque_nm": last_torque_nm,
		"enabled": enabled
	}
