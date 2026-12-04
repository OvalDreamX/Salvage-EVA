extends Node
## One controller per hand. Owns reach/grip state and the force-limited compliant anchor.

signal grip_state_changed(side: String, is_gripped: bool)

const GripForceModelScript = preload("res://scripts/grip/grip_force_model.gd")

const DEFAULT_STIFFNESS_N_PER_M: float = 1800.0
const DEFAULT_DAMPING_NS_PER_M: float = 90.0
const DEFAULT_OVERLOAD_GRACE_SECONDS: float = 0.08

const STATE_REST: String = "REST"
const STATE_REACHING: String = "REACHING"
const STATE_GRIPPED: String = "GRIPPED"
const STATE_FORCE_RELEASED: String = "FORCE_RELEASED"
const STATE_OVERLOAD_RELEASED: String = "OVERLOAD_RELEASED"

var _rig: Node2D
var _side: String = "left"
var _hand: RigidBody2D
var _sensor: Area2D
var _arm_controller: Node
var _state: String = STATE_REST
var _input_held: bool = false
var _blocked_until_release: bool = false

var _target_body: PhysicsBody2D
var _hand_anchor_local: Vector2 = Vector2.ZERO
var _target_anchor_local: Vector2 = Vector2.ZERO
var _distal_grip_offset_target_local: Vector2 = Vector2.ZERO
var _relative_mouse_displacement_world: Vector2 = Vector2.ZERO
var _reference_grip_force_n: float = 390.0
var _maximum_grip_force_n: float = 390.0
var _stiffness_n_per_m: float = DEFAULT_STIFFNESS_N_PER_M
var _damping_ns_per_m: float = DEFAULT_DAMPING_NS_PER_M
var _overload_grace_seconds: float = DEFAULT_OVERLOAD_GRACE_SECONDS
var _overload_elapsed: float = 0.0
var _candidate_count: int = 0
var _contact_count: int = 0
var _required_force_n: Vector2 = Vector2.ZERO
var _applied_force_n: Vector2 = Vector2.ZERO
var _release_reason: String = ""

func configure(
	rig: Node2D,
	side: String,
	hand_body: RigidBody2D,
	proximity_sensor: Area2D,
	arm_controller: Node,
	reference_grip_strength_n: float
) -> void:
	_rig = rig
	_side = side
	_hand = hand_body
	_sensor = proximity_sensor
	_arm_controller = arm_controller
	_reference_grip_force_n = maxf(reference_grip_strength_n, 0.0)
	_maximum_grip_force_n = _reference_grip_force_n
	process_physics_priority = -20
	set_physics_process(true)

func set_input_held(held: bool, force_release: bool = false) -> void:
	if held:
		if _input_held and not force_release:
			return
		_input_held = true
		if force_release:
			_blocked_until_release = true
			if is_gripped():
				_release_grip("FORCED")
			_state = STATE_FORCE_RELEASED
			_arm_controller.call("set_reaching", false)
			return
		if _blocked_until_release:
			return
		if not is_gripped():
			_state = STATE_REACHING
			_release_reason = ""
			_arm_controller.call("set_reaching", true)
		return

	_input_held = false
	_blocked_until_release = false
	if is_gripped():
		_release_grip("INPUT_RELEASE")
	_state = STATE_REST
	_overload_elapsed = 0.0
	_arm_controller.call("set_reaching", false)

func set_absolute_target_world(target_world: Vector2) -> void:
	if _state == STATE_REACHING and _input_held and not _blocked_until_release:
		_arm_controller.call("set_cursor_target_world", target_world)

func add_relative_mouse_delta(displacement_world: Vector2) -> void:
	if not is_gripped():
		return
	_relative_mouse_displacement_world += displacement_world

func is_gripped() -> bool:
	return _state == STATE_GRIPPED and is_instance_valid(_target_body)

func is_input_held() -> bool:
	return _input_held

func is_blocked_until_release() -> bool:
	return _blocked_until_release

func get_state_name() -> String:
	return _state

func get_target_body() -> PhysicsBody2D:
	return _target_body

func get_relative_mouse_displacement() -> Vector2:
	return _relative_mouse_displacement_world

static func calculate_desired_grip_point_world(
	target_body: Node2D,
	target_anchor_local: Vector2,
	distal_grip_offset_target_local: Vector2,
	relative_mouse_displacement_world: Vector2
) -> Vector2:
	## Preserve the hand's initial distal-grip-point offset from the actual contact
	## point. The offset rotates with a movable target; mouse displacement stays world-relative.
	return target_body.to_global(target_anchor_local + distal_grip_offset_target_local) + relative_mouse_displacement_world

func get_maximum_grip_force_n() -> float:
	return _maximum_grip_force_n

func set_grip_strength_reference(reference_grip_strength_n: float) -> void:
	_reference_grip_force_n = maxf(reference_grip_strength_n, 0.0)
	if not is_gripped():
		_maximum_grip_force_n = _reference_grip_force_n

func set_overload_grace_seconds(value: float) -> void:
	_overload_grace_seconds = maxf(value, 0.0)

func set_attachment_coefficients(stiffness_n_per_m: float, damping_ns_per_m: float) -> void:
	_stiffness_n_per_m = maxf(stiffness_n_per_m, 0.0)
	_damping_ns_per_m = maxf(damping_ns_per_m, 0.0)

func _physics_process(delta: float) -> void:
	_update_candidate_count()
	if is_instance_valid(_hand) and _hand.has_method("get_contact_records"):
		var current_contact_records: Array = _hand.call("get_contact_records")
		_contact_count = current_contact_records.size()
	if _state == STATE_REACHING and _input_held and not _blocked_until_release:
		_try_acquire_grip()
	elif _state == STATE_GRIPPED:
		if not is_instance_valid(_target_body) or not is_instance_valid(_hand):
			_handle_invalid_grip()
		else:
			_update_grip_constraint(delta)

func _update_candidate_count() -> void:
	_candidate_count = 0
	if not is_instance_valid(_sensor):
		return
	for candidate in _sensor.get_overlapping_bodies():
		if not (candidate is PhysicsBody2D):
			continue
		var surface: Node = _get_grabbable_component(candidate as PhysicsBody2D)
		if is_instance_valid(surface) and bool(surface.call("is_grabbable")):
			_candidate_count += 1

func _try_acquire_grip() -> void:
	if not is_instance_valid(_hand) or not _hand.has_method("get_contact_records"):
		return
	var records: Array[Dictionary] = _hand.call("get_contact_records")
	_contact_count = records.size()
	var grip_tip_world: Vector2 = _hand.to_global(Vector2(_hand.get_meta("distal_local")))
	var best_distance_squared: float = INF
	var best_target: PhysicsBody2D
	var best_hand_contact: Vector2 = Vector2.ZERO
	var best_target_contact: Vector2 = Vector2.ZERO
	var best_effective_strength: float = 0.0
	for record in records:
		var collider: Node2D = record.get("collider") as Node2D
		if not is_instance_valid(collider) or not (collider is PhysicsBody2D):
			continue
		var target_body: PhysicsBody2D = collider as PhysicsBody2D
		var surface: Node = _get_grabbable_component(target_body)
		if not is_instance_valid(surface) or not bool(surface.call("is_grabbable")):
			continue
		var multiplier: float = clampf(float(surface.call("get_grip_strength_multiplier")), 0.0, 1.0)
		var effective_strength: float = _reference_grip_force_n * multiplier
		if effective_strength <= 0.0:
			continue
		var hand_contact_world: Vector2 = Vector2(record.get("hand_contact_world", record.get("world_position", _hand.global_position)))
		var target_contact_world: Vector2 = Vector2(record.get("collider_contact_world", record.get("world_position", hand_contact_world)))
		var distance_squared: float = grip_tip_world.distance_squared_to(hand_contact_world)
		if distance_squared < best_distance_squared:
			best_distance_squared = distance_squared
			best_target = target_body
			best_hand_contact = hand_contact_world
			best_target_contact = target_contact_world
			best_effective_strength = effective_strength
	if is_instance_valid(best_target):
		_attach_to_surface(best_target, best_hand_contact, best_target_contact, best_effective_strength)

func _get_grabbable_component(body: PhysicsBody2D) -> Node:
	if not is_instance_valid(body):
		return null
	return body.get_node_or_null("GrabbableSurface")

func _attach_to_surface(
	target_body: PhysicsBody2D,
	hand_contact_world: Vector2,
	target_contact_world: Vector2,
	effective_strength_n: float
) -> void:
	_target_body = target_body
	_hand_anchor_local = _hand.to_local(hand_contact_world)
	_target_anchor_local = target_body.to_local(target_contact_world)
	var hand_distal_grip_world: Vector2 = _hand.to_global(Vector2(_hand.get_meta("distal_local")))
	_distal_grip_offset_target_local = target_body.to_local(hand_distal_grip_world) - _target_anchor_local
	_maximum_grip_force_n = effective_strength_n
	_relative_mouse_displacement_world = Vector2.ZERO
	_overload_elapsed = 0.0
	_required_force_n = Vector2.ZERO
	_applied_force_n = Vector2.ZERO
	_state = STATE_GRIPPED
	_release_reason = ""
	_arm_controller.call("set_cursor_target_world", _get_desired_grip_target_world())
	grip_state_changed.emit(_side, true)

func _update_grip_constraint(delta: float) -> void:
	if not is_instance_valid(_target_body) or not is_instance_valid(_hand):
		_release_grip("INVALID_TARGET")
		_state = STATE_OVERLOAD_RELEASED
		_blocked_until_release = true
		_arm_controller.call("set_reaching", false)
		return
	var current_surface: Node = _get_grabbable_component(_target_body)
	if current_surface == null or not bool(current_surface.call("is_grabbable")):
		_release_grip("SURFACE_DISABLED")
		_state = STATE_OVERLOAD_RELEASED
		_blocked_until_release = true
		_arm_controller.call("set_reaching", false)
		return

	var hand_anchor_world: Vector2 = _hand.to_global(_hand_anchor_local)
	var target_anchor_world: Vector2 = _target_body.to_global(_target_anchor_local)
	var target_minus_hand: Vector2 = target_anchor_world - hand_anchor_world
	var hand_velocity_px_s: Vector2 = _get_point_velocity_px_s(_hand, hand_anchor_world)
	var target_velocity_px_s: Vector2 = _get_point_velocity_px_s(_target_body, target_anchor_world)
	var relative_velocity_px_s: Vector2 = target_velocity_px_s - hand_velocity_px_s
	_required_force_n = GripForceModelScript.calculate_spring_damper_force_n(
		target_minus_hand,
		relative_velocity_px_s,
		_stiffness_n_per_m,
		_damping_ns_per_m
	)
	var force_demand_n: float = _required_force_n.length()
	_overload_elapsed = GripForceModelScript.update_overload_elapsed(
		_overload_elapsed,
		force_demand_n,
		_maximum_grip_force_n,
		delta
	)
	_applied_force_n = GripForceModelScript.clamp_force_n(_required_force_n, _maximum_grip_force_n)

	var engine_force: Vector2 = GripForceModelScript.newtons_to_engine_force(_applied_force_n)
	if not engine_force.is_zero_approx():
		_hand.apply_force(engine_force, hand_anchor_world - _hand.global_position)
		if _target_body is RigidBody2D:
			var target_rigid_body: RigidBody2D = _target_body as RigidBody2D
			if not target_rigid_body.freeze:
				target_rigid_body.apply_force(-engine_force, target_anchor_world - target_rigid_body.global_position)

	_arm_controller.call("set_cursor_target_world", _get_desired_grip_target_world())
	if force_demand_n > _maximum_grip_force_n and _overload_elapsed >= _overload_grace_seconds:
		_break_from_overload()

func _get_desired_grip_target_world() -> Vector2:
	if not is_instance_valid(_target_body):
		return Vector2.ZERO
	return calculate_desired_grip_point_world(
		_target_body,
		_target_anchor_local,
		_distal_grip_offset_target_local,
		_relative_mouse_displacement_world
	)

func _get_point_velocity_px_s(body: PhysicsBody2D, world_point: Vector2) -> Vector2:
	if body is RigidBody2D:
		var rigid_body: RigidBody2D = body as RigidBody2D
		var center_of_mass_world: Vector2 = rigid_body.to_global(rigid_body.center_of_mass)
		var radius_from_com: Vector2 = world_point - center_of_mass_world
		return rigid_body.linear_velocity + rigid_body.angular_velocity * Vector2(-radius_from_com.y, radius_from_com.x)
	return Vector2.ZERO

func _handle_invalid_grip() -> void:
	_release_grip("INVALID_TARGET")
	_state = STATE_OVERLOAD_RELEASED
	_blocked_until_release = true
	if is_instance_valid(_arm_controller):
		_arm_controller.call("set_reaching", false)

func _break_from_overload() -> void:
	_release_grip("OVERLOAD")
	_state = STATE_OVERLOAD_RELEASED
	_blocked_until_release = true
	_arm_controller.call("set_reaching", false)

func _release_grip(reason: String) -> void:
	var was_gripped: bool = _state == STATE_GRIPPED
	_target_body = null
	_distal_grip_offset_target_local = Vector2.ZERO
	_relative_mouse_displacement_world = Vector2.ZERO
	_overload_elapsed = 0.0
	_required_force_n = Vector2.ZERO
	_applied_force_n = Vector2.ZERO
	_release_reason = reason
	if was_gripped:
		grip_state_changed.emit(_side, false)

func get_debug_state() -> Dictionary:
	var hand_anchor_world: Vector2 = _hand.to_global(_hand_anchor_local) if is_instance_valid(_hand) else Vector2.ZERO
	var target_anchor_world: Vector2 = _target_body.to_global(_target_anchor_local) if is_instance_valid(_target_body) else Vector2.ZERO
	var sensor_radius_px: float = 0.0
	if is_instance_valid(_sensor):
		var sensor_shape: CollisionShape2D = _sensor.get_node_or_null("ProximityShape") as CollisionShape2D
		if is_instance_valid(sensor_shape) and sensor_shape.shape is CircleShape2D:
			sensor_radius_px = (sensor_shape.shape as CircleShape2D).radius
	return {
		"side": _side,
		"state": _state,
		"input_held": _input_held,
		"blocked_until_release": _blocked_until_release,
		"is_gripped": is_gripped(),
		"target_name": _target_body.name if is_instance_valid(_target_body) else "",
		"candidate_count": _candidate_count,
		"contact_count": _contact_count,
		"proximity_sensor_radius_px": sensor_radius_px,
		"hand_anchor_world": hand_anchor_world,
		"target_anchor_world": target_anchor_world,
		"anchor_error_px": target_anchor_world.distance_to(hand_anchor_world) if is_gripped() else 0.0,
		"relative_mouse_displacement_world": _relative_mouse_displacement_world,
		"desired_hand_target_world": _get_desired_grip_target_world() if is_gripped() else Vector2.ZERO,
		"distal_grip_offset_target_local": _distal_grip_offset_target_local,
		"required_force_n": _required_force_n,
		"required_force_magnitude_n": _required_force_n.length(),
		"applied_force_n": _applied_force_n,
		"applied_force_magnitude_n": _applied_force_n.length(),
		"maximum_grip_force_n": _maximum_grip_force_n,
		"overload_elapsed_seconds": _overload_elapsed,
		"overload_grace_seconds": _overload_grace_seconds,
		"release_reason": _release_reason,
		"stiffness_n_per_m": _stiffness_n_per_m,
		"damping_ns_per_m": _damping_ns_per_m
	}
