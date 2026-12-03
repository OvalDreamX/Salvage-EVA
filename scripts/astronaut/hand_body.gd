extends "res://scripts/astronaut/articulated_body.gd"

const GRIP_RULES: Script = preload("res://scripts/physics/grip_rules.gd")
const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")
const HUMAN_MASS: Script = preload("res://scripts/astronaut/human_mass_profile.gd")

## Virtual hand-target spring, expressed in SI units.
const LOAD_ESTIMATE_STIFFNESS_N_PER_M: float = 900.0
const LOAD_ESTIMATE_DAMPING_NS_PER_M: float = 130.0
const MAX_ESTIMATED_LOAD_N: float = 3000.0
const GRIP_OVERLOAD_TIME: float = 0.14
const GRAB_COOLDOWN_AFTER_SLIP: float = 0.24
const SLIP_FLASH_DURATION: float = 0.22

var character_root: Node2D
var torso_body: RigidBody2D
var rest_local_offset: Vector2 = Vector2.ZERO
var control_target_world: Vector2 = Vector2.ZERO
var is_control_active: bool = false
var is_gripping: bool = false
var estimated_grip_load: Vector2 = Vector2.ZERO
var grip_strength: float = 0.0
var grip_target: PhysicsBody2D
var grip_joint: PinJoint2D

var _grab_sensor: Area2D
var _overload_time: float = 0.0
var _grab_cooldown: float = 0.0
var _slip_flash_time: float = 0.0

func configure(owner_root: Node2D, torso: RigidBody2D, rest_offset: Vector2) -> void:
	character_root = owner_root
	torso_body = torso
	rest_local_offset = rest_offset

func _ready() -> void:
	mass = HUMAN_MASS.segment_mass("hand", 2)
	gravity_scale = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	collision_layer = 2
	collision_mask = 3

	var hand_shape := CircleShape2D.new()
	hand_shape.radius = PHYSICS_UNITS.meters_to_pixels(0.065)
	var hand_collision := CollisionShape2D.new()
	hand_collision.shape = hand_shape
	add_child(hand_collision)

	_grab_sensor = Area2D.new()
	_grab_sensor.name = "GrabSensor"
	_grab_sensor.collision_layer = 0
	_grab_sensor.collision_mask = 1
	_grab_sensor.monitoring = true
	_grab_sensor.monitorable = false
	var sensor_shape := CircleShape2D.new()
	sensor_shape.radius = PHYSICS_UNITS.meters_to_pixels(0.13)
	var sensor_collision := CollisionShape2D.new()
	sensor_collision.shape = sensor_shape
	_grab_sensor.add_child(sensor_collision)
	add_child(_grab_sensor)

func set_control_active(active: bool) -> void:
	is_control_active = active
	if not active:
		control_target_world = global_position

func set_control_target(target_world: Vector2) -> void:
	control_target_world = target_world

func get_rest_target_world() -> Vector2:
	if is_instance_valid(torso_body):
		return torso_body.to_global(rest_local_offset)
	return global_position

func estimate_hand_load(target_world: Vector2) -> Vector2:
	var position_error_m: Vector2 = PHYSICS_UNITS.vector_pixels_to_meters(target_world - global_position)
	var velocity_m_s: Vector2 = PHYSICS_UNITS.pixels_per_second_to_meters_per_second(linear_velocity)
	var requested_force_n: Vector2 = (
		position_error_m * LOAD_ESTIMATE_STIFFNESS_N_PER_M
		- velocity_m_s * LOAD_ESTIMATE_DAMPING_NS_PER_M
	)
	return requested_force_n.limit_length(MAX_ESTIMATED_LOAD_N)

func try_grab_body(target: PhysicsBody2D) -> bool:
	if is_gripping or not is_instance_valid(target):
		return false
	if not GRIP_RULES.can_grab(target):
		return false
	if character_root == null or not character_root.is_inside_tree():
		return false

	var joint := PinJoint2D.new()
	joint.name = "GripJoint_" + name
	character_root.add_child(joint)
	joint.global_position = global_position
	joint.node_a = get_path()
	joint.node_b = target.get_path()
	joint.disable_collision = true
	joint.softness = 0.0

	grip_joint = joint
	grip_target = target
	grip_strength = GRIP_RULES.get_strength(target)
	is_gripping = true
	_overload_time = 0.0
	return true

func release_grip(show_slip_flash: bool = false) -> void:
	if is_instance_valid(grip_joint):
		grip_joint.queue_free()
	grip_joint = null
	grip_target = null
	grip_strength = 0.0
	is_gripping = false
	_overload_time = 0.0
	if show_slip_flash:
		_slip_flash_time = SLIP_FLASH_DURATION

func is_slip_flashing() -> bool:
	return _slip_flash_time > 0.0

func _physics_process(delta: float) -> void:
	if _grab_cooldown > 0.0:
		_grab_cooldown = maxf(0.0, _grab_cooldown - delta)
	if is_gripping and not is_instance_valid(grip_target):
		release_grip()

	var target_world: Vector2 = control_target_world
	if not is_control_active:
		target_world = get_rest_target_world()
	estimated_grip_load = estimate_hand_load(target_world)

	if is_gripping and is_control_active:
		var break_force_n: float = GRIP_RULES.get_break_force(grip_strength)
		if estimated_grip_load.length() > break_force_n:
			_overload_time += delta
		else:
			_overload_time = maxf(0.0, _overload_time - delta * 2.0)
		if _overload_time >= GRIP_OVERLOAD_TIME:
			release_grip(true)
			_grab_cooldown = GRAB_COOLDOWN_AFTER_SLIP
	elif is_control_active and _grab_cooldown <= 0.0:
		_try_auto_grab()

func _process(delta: float) -> void:
	_slip_flash_time = maxf(0.0, _slip_flash_time - delta)

func _try_auto_grab() -> void:
	if not is_instance_valid(_grab_sensor):
		return
	var best_target: PhysicsBody2D
	var best_distance: float = INF
	for candidate in _grab_sensor.get_overlapping_bodies():
		if not (candidate is PhysicsBody2D):
			continue
		var candidate_body := candidate as PhysicsBody2D
		if not GRIP_RULES.can_grab(candidate_body):
			continue
		var distance: float = global_position.distance_squared_to(candidate_body.global_position)
		if distance < best_distance:
			best_distance = distance
			best_target = candidate_body
	if is_instance_valid(best_target):
		try_grab_body(best_target)
