extends "res://scripts/astronaut/hand_body.gd"

const GRIP_RULES_014C: Script = preload("res://scripts/physics/grip_rules_014c.gd")

const LATCH_DELAY_SECONDS: float = 0.45
const STATIONARY_WINDOW_SECONDS: float = 0.10
const STATIONARY_WINDOW_MOVEMENT_THRESHOLD_PX: float = 0.50
const CAPTURE_MAX_MOUSE_SPEED_PX_S: float = 1350.0
const FAST_APPROACH_RETREAT_PIXELS: float = 24.0
const SPRING_STIFFNESS_N_PER_M: float = 2200.0
const SPRING_DAMPING_RATIO: float = 0.92
const HAND_COLLISION_RADIUS_M: float = 0.065
const CAPTURE_SENSOR_CLEARANCE_M: float = 0.010
const MAX_SPRING_EXTENSION_M: float = 1.25
const MAX_RELATIVE_HAND_OFFSET_M: float = 0.95
const SLIP_FLASH_SECONDS: float = 0.22

var grip_spring: DampedSpringJoint2D
var is_latched: bool = false
var is_relative_mode: bool = false
var latched_target_world: Vector2 = Vector2.ZERO
var grip_anchor_world: Vector2 = Vector2.ZERO
var grip_anchor_local: Vector2 = Vector2.ZERO
var relative_target_offset_world: Vector2 = Vector2.ZERO
var mouse_hand_ratio: float = 0.10
var mouse_stationary_elapsed: float = 0.0
var latest_mouse_speed_px_s: float = 0.0

var _spring_overload_elapsed: float = 0.0
var _capture_cooldown: float = 0.0
var _stationary_window_elapsed: float = 0.0
var _stationary_window_motion_px: float = 0.0
var _suppressed_capture_target: PhysicsBody2D
var _fast_suppression_waits_for_motion: bool = false
var _fast_suppression_sensor_exited: bool = false
var _fast_suppression_mouse_displacement: Vector2 = Vector2.ZERO

func _ready() -> void:
	super._ready()
	if is_instance_valid(_grab_sensor):
		_grab_sensor.body_entered.connect(_on_grab_sensor_body_entered)
		_grab_sensor.body_exited.connect(_on_grab_sensor_body_exited)
		_grab_sensor.collision_mask = 1
		# Capture just before the hand's physical collision capsule reaches a
		# surface. The base class uses a much larger generic sensor radius.
		var sensor_collision: CollisionShape2D = _grab_sensor.get_child(0) as CollisionShape2D
		if is_instance_valid(sensor_collision) and sensor_collision.shape is CircleShape2D:
			var sensor_shape: CircleShape2D = sensor_collision.shape as CircleShape2D
			sensor_shape.radius = PHYSICS_UNITS.meters_to_pixels(HAND_COLLISION_RADIUS_M + CAPTURE_SENSOR_CLEARANCE_M)
	collision_mask = 1

func set_mouse_hand_ratio(value: float) -> void:
	mouse_hand_ratio = clampf(value, 0.02, 0.75)

func set_control_active(active: bool) -> void:
	is_control_active = active
	if active:
		if not is_latched:
			is_relative_mode = false
			mouse_stationary_elapsed = 0.0
			_stationary_window_elapsed = 0.0
			_stationary_window_motion_px = 0.0
			latest_mouse_speed_px_s = 0.0
	else:
		if not is_latched:
			release_grip()
			is_relative_mode = false
			control_target_world = global_position
		else:
			control_target_world = latched_target_world

func set_control_target(target_world: Vector2) -> void:
	control_target_world = target_world
	if is_latched:
		latched_target_world = target_world

func apply_mouse_motion(screen_delta: Vector2, world_delta: Vector2, screen_velocity: Vector2) -> void:
	if not is_control_active or is_latched:
		return
	# Accumulate mouse motion over a short window so repeated sub-pixel input
	# cannot be mistaken for a stationary pointer.
	_stationary_window_motion_px += screen_delta.length()
	if _stationary_window_motion_px >= STATIONARY_WINDOW_MOVEMENT_THRESHOLD_PX:
		mouse_stationary_elapsed = 0.0
	if _fast_suppression_waits_for_motion and is_instance_valid(_suppressed_capture_target):
		_fast_suppression_mouse_displacement += screen_delta
		_try_clear_fast_approach_suppression()
	latest_mouse_speed_px_s = screen_velocity.length() if screen_velocity.length() > 0.0 else screen_delta.length() * 60.0
	if is_relative_mode:
		relative_target_offset_world += world_delta * mouse_hand_ratio
		var max_offset_px: float = MAX_RELATIVE_HAND_OFFSET_M * 100.0
		relative_target_offset_world = relative_target_offset_world.limit_length(max_offset_px)
		control_target_world = get_current_grip_anchor_world() + relative_target_offset_world

func tick_stationary_latch(delta: float) -> void:
	if not is_control_active or is_latched:
		return
	if latest_mouse_speed_px_s > 0.0:
		latest_mouse_speed_px_s = move_toward(latest_mouse_speed_px_s, 0.0, 5000.0 * delta)
	mouse_stationary_elapsed += delta
	_stationary_window_elapsed += delta
	if _stationary_window_elapsed >= STATIONARY_WINDOW_SECONDS:
		_stationary_window_elapsed = 0.0
		_stationary_window_motion_px = 0.0
	if mouse_stationary_elapsed >= LATCH_DELAY_SECONDS:
		latch_current_target()

func latch_current_target() -> void:
	if is_latched:
		return
	if is_gripping:
		latched_target_world = get_current_grip_anchor_world() + relative_target_offset_world
	else:
		latched_target_world = control_target_world
	is_latched = true
	is_relative_mode = false
	mouse_stationary_elapsed = LATCH_DELAY_SECONDS
	control_target_world = latched_target_world

func unlock_latch() -> void:
	if is_gripping:
		_suppress_current_target_until_sensor_exit()
		release_grip()
		_capture_cooldown = 0.20

func _suppress_current_target_until_sensor_exit() -> void:
	if not is_instance_valid(grip_target):
		return
	_suppressed_capture_target = grip_target
	_fast_suppression_waits_for_motion = false
	_fast_suppression_sensor_exited = false
	_fast_suppression_mouse_displacement = Vector2.ZERO
	is_latched = false
	is_relative_mode = false
	is_control_active = false
	mouse_stationary_elapsed = 0.0
	_stationary_window_elapsed = 0.0
	_stationary_window_motion_px = 0.0
	control_target_world = global_position
	latched_target_world = global_position
	relative_target_offset_world = Vector2.ZERO

func get_current_grip_anchor_world() -> Vector2:
	if is_instance_valid(grip_target):
		return grip_target.to_global(grip_anchor_local)
	return grip_anchor_world

func get_effective_target_world() -> Vector2:
	if is_gripping and (is_relative_mode or is_latched):
		return get_current_grip_anchor_world() + relative_target_offset_world
	if is_latched:
		return latched_target_world
	return control_target_world

func try_grab_body(target: PhysicsBody2D) -> bool:
	# A hand latched in free space may finish its approach after the button is
	# released. A non-latched hand must still be actively controlled.
	if is_gripping or (not is_control_active and not is_latched) or _capture_cooldown > 0.0:
		return false
	if not is_instance_valid(target) or target == _suppressed_capture_target or not GRIP_RULES_014C.can_grab(target):
		return false
	if not can_capture_approach_014c(latest_mouse_speed_px_s):
		_suppress_fast_approach(target)
		return false
	if character_root == null or not character_root.is_inside_tree():
		return false
	var spring := DampedSpringJoint2D.new()
	spring.name = "GripSpring_" + name
	character_root.add_child(spring)
	spring.global_position = global_position
	spring.node_a = get_path()
	spring.node_b = target.get_path()
	spring.rest_length = 0.0
	spring.length = MAX_SPRING_EXTENSION_M * 100.0
	spring.stiffness = SPRING_STIFFNESS_N_PER_M
	spring.damping = SPRING_DAMPING_RATIO

	grip_spring = spring
	grip_target = target
	grip_strength = GRIP_RULES_014C.get_strength(target)
	grip_anchor_world = global_position
	grip_anchor_local = target.to_local(global_position)
	# If the hand latched in free space before reaching the object, preserve
	# its latched world target as an offset from the new spring anchor.
	if is_latched:
		relative_target_offset_world = latched_target_world - grip_anchor_world
	else:
		relative_target_offset_world = Vector2.ZERO
	control_target_world = grip_anchor_world + relative_target_offset_world
	is_relative_mode = true
	is_gripping = true
	_spring_overload_elapsed = 0.0
	collision_layer = 0
	collision_mask = 0
	return true

func release_grip(show_slip_flash: bool = false) -> void:
	if is_instance_valid(grip_spring):
		grip_spring.queue_free()
	grip_spring = null
	grip_target = null
	grip_strength = 0.0
	is_gripping = false
	is_relative_mode = false
	_spring_overload_elapsed = 0.0
	collision_layer = 2
	collision_mask = 1
	if show_slip_flash:
		_slip_flash_time = SLIP_FLASH_SECONDS

func estimate_spring_load_n() -> float:
	if not is_gripping or not is_instance_valid(grip_target):
		return 0.0
	var anchor_world: Vector2 = grip_target.to_global(grip_anchor_local)
	var offset: Vector2 = global_position - anchor_world
	var extension_m: float = maxf(0.0, offset.length() / 100.0)
	if extension_m <= 0.0:
		return 0.0
	var radial_direction: Vector2 = offset.normalized()
	var target_velocity: Vector2 = Vector2.ZERO
	var target_mass_kg: float = 0.0
	if grip_target is RigidBody2D:
		var target_rigid: RigidBody2D = grip_target as RigidBody2D
		target_velocity = target_rigid.linear_velocity
		if not target_rigid.freeze:
			target_mass_kg = target_rigid.mass
		var anchor_offset: Vector2 = anchor_world - target_rigid.global_position
		target_velocity += target_rigid.angular_velocity * Vector2(-anchor_offset.y, anchor_offset.x)
	var relative_velocity_m_s: float = (
		PHYSICS_UNITS.pixels_per_second_to_meters_per_second(linear_velocity - target_velocity)
	).dot(radial_direction)
	var effective_mass_kg: float = mass
	if target_mass_kg > 0.0:
		effective_mass_kg = mass * target_mass_kg / (mass + target_mass_kg)
	var damping_coefficient: float = spring_damping_coefficient_ns_per_m_014c(
		effective_mass_kg, SPRING_STIFFNESS_N_PER_M, SPRING_DAMPING_RATIO
	)
	var spring_force_n: float = SPRING_STIFFNESS_N_PER_M * extension_m
	var damping_force_n: float = damping_coefficient * relative_velocity_m_s
	return clampf(maxf(0.0, spring_force_n + damping_force_n), 0.0, MAX_ESTIMATED_LOAD_N)

static func spring_damping_coefficient_ns_per_m_014c(
	effective_mass_kg: float,
	stiffness_n_per_m: float,
	damping_ratio: float
) -> float:
	if effective_mass_kg <= 0.0 or stiffness_n_per_m <= 0.0:
		return 0.0
	return 2.0 * clampf(damping_ratio, 0.0, 1.0) * sqrt(effective_mass_kg * stiffness_n_per_m)

func _physics_process(delta: float) -> void:
	if _suppressed_capture_target != null and not is_instance_valid(_suppressed_capture_target):
		_suppressed_capture_target = null
		_fast_suppression_waits_for_motion = false
		_fast_suppression_sensor_exited = false
		_fast_suppression_mouse_displacement = Vector2.ZERO
	if is_gripping and is_instance_valid(grip_target) and (is_relative_mode or is_latched):
		control_target_world = get_current_grip_anchor_world() + relative_target_offset_world
		if is_latched:
			latched_target_world = control_target_world
	if _capture_cooldown > 0.0:
		_capture_cooldown = maxf(0.0, _capture_cooldown - delta)
	if is_gripping and not is_instance_valid(grip_target):
		release_grip()
	if is_gripping:
		var load_n: float = estimate_spring_load_n()
		var direction: Vector2 = (
			global_position - grip_target.to_global(grip_anchor_local)
		).normalized()
		estimated_grip_load = direction * load_n
		if load_n > GRIP_RULES_014C.get_break_force(grip_strength):
			_spring_overload_elapsed += delta
		else:
			_spring_overload_elapsed = maxf(0.0, _spring_overload_elapsed - delta * 2.0)
		if _spring_overload_elapsed >= GRIP_OVERLOAD_TIME:
			_suppress_current_target_until_sensor_exit()
			release_grip(true)
			_capture_cooldown = GRAB_COOLDOWN_AFTER_SLIP
	else:
		estimated_grip_load = estimate_hand_load(control_target_world)
	if is_control_active and not is_gripping and _capture_cooldown <= 0.0:
		_try_capture_overlapping_bodies()

func _try_capture_overlapping_bodies() -> void:
	if not is_instance_valid(_grab_sensor) or (not is_control_active and not is_latched):
		return
	var best_target: PhysicsBody2D
	var best_distance: float = INF
	for candidate in _grab_sensor.get_overlapping_bodies():
		if not (candidate is PhysicsBody2D):
			continue
		var candidate_body := candidate as PhysicsBody2D
		if candidate_body == _suppressed_capture_target or not GRIP_RULES_014C.can_grab(candidate_body):
			continue
		var distance: float = global_position.distance_squared_to(candidate_body.global_position)
		if distance < best_distance:
			best_distance = distance
			best_target = candidate_body
	if is_instance_valid(best_target):
		try_grab_body(best_target)

func _on_grab_sensor_body_entered(body: Node2D) -> void:
	if (not is_control_active and not is_latched) or is_gripping or _capture_cooldown > 0.0:
		return
	if body == _suppressed_capture_target:
		return
	if not (body is PhysicsBody2D):
		return
	if not GRIP_RULES_014C.can_grab(body):
		return
	if not can_capture_approach_014c(latest_mouse_speed_px_s):
		_suppress_fast_approach(body as PhysicsBody2D)
		return
	call_deferred("try_grab_body", body)


func _on_grab_sensor_body_exited(body: Node2D) -> void:
	if body != _suppressed_capture_target:
		return
	if _fast_suppression_waits_for_motion:
		_fast_suppression_sensor_exited = true
		_try_clear_fast_approach_suppression()
	else:
		_suppressed_capture_target = null

func _suppress_fast_approach(target: PhysicsBody2D) -> void:
	_suppressed_capture_target = target
	_fast_suppression_waits_for_motion = true
	_fast_suppression_sensor_exited = false
	_fast_suppression_mouse_displacement = Vector2.ZERO

func _try_clear_fast_approach_suppression() -> void:
	if not _fast_suppression_waits_for_motion or not _fast_suppression_sensor_exited:
		return
	if _fast_suppression_mouse_displacement.length() < FAST_APPROACH_RETREAT_PIXELS:
		return
	_suppressed_capture_target = null
	_fast_suppression_waits_for_motion = false
	_fast_suppression_sensor_exited = false
	_fast_suppression_mouse_displacement = Vector2.ZERO

static func can_capture_approach_014c(mouse_speed_px_s: float) -> bool:
	return mouse_speed_px_s <= CAPTURE_MAX_MOUSE_SPEED_PX_S
