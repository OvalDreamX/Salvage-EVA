extends "res://scripts/astronaut/astronaut_rig_014b.gd"

## 0.1.4c: damped arm tracking, surface capture, relative pulling, and latching.

const HAND_BODY_014C: Script = preload("res://scripts/astronaut/hand_body_014c.gd")

const ARM_DAMPING_RATIO_014C: float = 1.08
const ARM_REACH_MIN_EFFORT: float = 0.14
const HAND_LATCH_DELAY_014C: float = 0.45
const ARM_ACTIVE_RESPONSE_HZ: float = 3.0
const ARM_REST_RESPONSE_HZ: float = 0.85
const ARM_LATCH_RESPONSE_HZ: float = 1.35
const ARM_REST_MAX_TORQUE_NM: float = 3.5
const ARM_LATCH_MAX_TORQUE_NM: float = 14.0
const ARM_MAX_REACH_M: float = 0.95
const ARM_REST_MAX_SPEED: float = 1.2
const ARM_ACTIVE_MAX_SPEED: float = 5.0

var mouse_to_hand_ratio: float = 0.10
var _mouse_captured_for_relative_control: bool = false
var _previous_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _virtual_mouse_screen_position: Vector2 = Vector2.ZERO
var _last_mouse_motion_usec: int = 0

func _ready() -> void:
	super._ready()
	_virtual_mouse_screen_position = get_viewport().get_mouse_position()
	_previous_mouse_mode = Input.mouse_mode
	for body in _body_parts:
		if body.has_method("set_mouse_hand_ratio"):
			body.call("set_mouse_hand_ratio", mouse_to_hand_ratio)

func _exit_tree() -> void:
	if _mouse_captured_for_relative_control:
		Input.mouse_mode = _previous_mouse_mode if _previous_mouse_mode != Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_VISIBLE
		_mouse_captured_for_relative_control = false

func _create_hand(hand_name: String, local_position: Vector2, rest_offset: Vector2) -> RigidBody2D:
	var hand: RigidBody2D = HAND_BODY_014C.new() as RigidBody2D
	hand.name = hand_name
	hand.add_to_group("astronaut")
	hand.collision_layer = ASTRONAUT_LAYER
	hand.collision_mask = WORLD_LAYER
	hand.call("configure", self, torso, rest_offset)
	add_child(hand)
	hand.global_position = torso.to_global(local_position)
	hand.global_rotation = torso.global_rotation
	_body_parts.append(hand)
	return hand

func _physics_process(delta: float) -> void:
	if not is_instance_valid(torso):
		return
	var cursor_world: Vector2 = _get_absolute_cursor_world()
	var left_active: bool = bool(left_hand.get("is_control_active"))
	var right_active: bool = bool(right_hand.get("is_control_active"))
	var both_active: bool = left_active and right_active
	var separation: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.12, 0.0)).rotated(torso.global_rotation)

	for arm_data in _arm_controls:
		var hand: RigidBody2D = arm_data["hand"]
		var hand_014c: Node = hand
		hand_014c.call("tick_stationary_latch", delta)
		var target_world: Vector2
		if bool(hand_014c.get("is_latched")):
			target_world = hand_014c.call("get_effective_target_world")
		elif bool(hand_014c.get("is_relative_mode")):
			target_world = hand_014c.call("get_effective_target_world")
		elif bool(hand.get("is_control_active")):
			target_world = cursor_world
			if both_active:
				target_world += separation * (-1.0 if float(arm_data["side"]) < 0.0 else 1.0)
		else:
			target_world = hand.call("get_rest_target_world")
		hand.call("set_control_target", target_world)
		_drive_arm_014c(arm_data, target_world, hand)

	_drive_joint_stabilizers()
	_drive_kick_extension(delta)

	if _kick_charging:
		_kick_elapsed += delta
		_update_kick_preview(cursor_world)
	if _kick_visual_time > 0.0:
		_kick_visual_time = maxf(0.0, _kick_visual_time - delta)
		_kick_visual_scale = lerpf(1.12, 1.0, 1.0 - _kick_visual_time / maxf(_kick_visual_duration, 0.001))
	else:
		_kick_visual_scale = 1.0
	_refresh_mouse_capture()
	queue_redraw()

func _drive_arm_014c(arm_data: Dictionary, target_world: Vector2, hand: RigidBody2D) -> void:
	if muscle_tone <= 0.0:
		return
	var shoulder_world: Vector2 = torso.to_global(arm_data["shoulder"])
	var target_local: Vector2 = torso.to_local(target_world)
	var side: float = float(arm_data["side"])
	var shoulder_local: Vector2 = arm_data["shoulder"]
	var vertical_sign: float = 1.0 if target_local.y >= shoulder_local.y else -1.0
	var bend_sign: float = -side * vertical_sign
	var solution: Dictionary = TWO_BONE_IK.solve(
		shoulder_world, target_world,
		float(arm_data["upper_length"]), float(arm_data["lower_length"]), bend_sign
	)
	if solution.is_empty():
		return

	var upper: RigidBody2D = arm_data["upper"]
	var lower: RigidBody2D = arm_data["lower"]
	var distance_m: float = PHYSICS_UNITS.pixels_to_meters(hand.global_position.distance_to(target_world))
	var effort: float = arm_effort_for_distance_014c(distance_m, ARM_MAX_REACH_M)
	var active: bool = bool(hand.get("is_control_active"))
	var latched: bool = bool(hand.get("is_latched"))
	var response_hz: float
	var shoulder_torque: float
	var elbow_torque: float
	var maximum_speed: float

	if not active and not latched:
		response_hz = ARM_REST_RESPONSE_HZ
		shoulder_torque = ARM_REST_MAX_TORQUE_NM
		elbow_torque = ARM_REST_MAX_TORQUE_NM * 0.65
		maximum_speed = ARM_REST_MAX_SPEED
	elif latched:
		response_hz = ARM_LATCH_RESPONSE_HZ
		shoulder_torque = ARM_LATCH_MAX_TORQUE_NM
		elbow_torque = ARM_LATCH_MAX_TORQUE_NM * 0.75
		maximum_speed = 3.0
	else:
		response_hz = lerpf(2.0, ARM_ACTIVE_RESPONSE_HZ, effort)
		shoulder_torque = SHOULDER_MAX_TORQUE_NM * arm_motor_strength * effort
		elbow_torque = ELBOW_MAX_TORQUE_NM * arm_motor_strength * effort
		maximum_speed = lerpf(1.6, ARM_ACTIVE_MAX_SPEED, effort)

	if suit_equipped:
		response_hz *= 0.88
		shoulder_torque *= 0.9
		elbow_torque *= 0.9
	shoulder_torque *= muscle_tone * joint_stiffness_multiplier
	elbow_torque *= muscle_tone * joint_stiffness_multiplier

	# One critically damped target per joint. There is no competing neutral-pose
	# spring command while the arm is following IK or returning to rest.
	_apply_relative_motor(
		torso, upper, float(solution["upper_angle"]) - torso.global_rotation,
		response_hz, ARM_DAMPING_RATIO_014C, maximum_speed, shoulder_torque
	)
	_apply_relative_motor(
		upper, lower, float(solution["lower_angle"]) - float(solution["upper_angle"]),
		response_hz * 1.05, ARM_DAMPING_RATIO_014C, maximum_speed * 1.1, elbow_torque
	)

static func arm_effort_for_distance_014c(distance_m: float, maximum_reach_m: float) -> float:
	var reach_ratio: float = clampf(distance_m / maxf(maximum_reach_m, 0.001), 0.0, 1.0)
	return lerpf(ARM_REACH_MIN_EFFORT, 1.0, pow(reach_ratio, 0.72))

func set_mouse_hand_ratio(value: float) -> void:
	mouse_to_hand_ratio = clampf(value, 0.02, 0.75)
	for body in _body_parts:
		if body.has_method("set_mouse_hand_ratio"):
			body.call("set_mouse_hand_ratio", mouse_to_hand_ratio)

func get_mouse_hand_ratio() -> float:
	return mouse_to_hand_ratio

func _get_absolute_cursor_world() -> Vector2:
	if _mouse_captured_for_relative_control:
		return get_viewport().get_canvas_transform().affine_inverse() * _virtual_mouse_screen_position
	return get_global_mouse_position()

func _refresh_mouse_capture() -> void:
	var has_relative_hand: bool = false
	var has_unlatched_active_hand: bool = false
	for body in [left_hand, right_hand]:
		if not is_instance_valid(body):
			continue
		var active: bool = bool(body.get("is_control_active"))
		var latched: bool = bool(body.get("is_latched"))
		if active and not latched:
			has_unlatched_active_hand = true
			if bool(body.get("is_relative_mode")):
				has_relative_hand = true

	# Keep capture active while a second absolute-mode hand is still being
	# controlled. Its virtual cursor is advanced by the same captured deltas.
	var needs_capture: bool = has_relative_hand or (
		_mouse_captured_for_relative_control and has_unlatched_active_hand
	)
	if needs_capture and not _mouse_captured_for_relative_control:
		_previous_mouse_mode = Input.mouse_mode
		_virtual_mouse_screen_position = get_viewport().get_mouse_position()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_mouse_captured_for_relative_control = true
	elif not needs_capture and _mouse_captured_for_relative_control:
		Input.mouse_mode = _previous_mouse_mode if _previous_mouse_mode != Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_VISIBLE
		_mouse_captured_for_relative_control = false
		# Restore the visible OS cursor to the virtual position accumulated while
		# captured, instead of leaving it at the window centre.
		get_viewport().warp_mouse(_virtual_mouse_screen_position)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var screen_delta: Vector2 = motion.screen_relative
		if _mouse_captured_for_relative_control:
			_virtual_mouse_screen_position += screen_delta
			var viewport_size: Vector2 = get_viewport().get_visible_rect().size
			_virtual_mouse_screen_position = _virtual_mouse_screen_position.clamp(Vector2.ZERO, viewport_size)
		else:
			_virtual_mouse_screen_position = motion.position
		var world_delta: Vector2 = get_viewport().get_canvas_transform().affine_inverse().basis_xform(screen_delta)
		var event_time_usec: int = Time.get_ticks_usec()
		var measured_screen_velocity: Vector2 = motion.screen_velocity
		if measured_screen_velocity.length_squared() < 0.0001:
			# Godot reports zero screen_velocity in captured mode. Measure the
			# interval between events instead of assuming a 60 Hz frame rate.
			if _last_mouse_motion_usec > 0 and event_time_usec > _last_mouse_motion_usec:
				var event_interval_s: float = float(event_time_usec - _last_mouse_motion_usec) / 1000000.0
				measured_screen_velocity = screen_delta / maxf(event_interval_s, 0.001)
			else:
				measured_screen_velocity = screen_delta * 60.0
		_last_mouse_motion_usec = event_time_usec
		for body in [left_hand, right_hand]:
			if is_instance_valid(body) and body.has_method("apply_mouse_motion"):
				body.call("apply_mouse_motion", screen_delta, world_delta, measured_screen_velocity)
		return

	if event is InputEventMouseButton and not event.pressed:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_release_hand_control(left_hand)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_release_hand_control(right_hand)
	if event is InputEventKey and event.keycode == KEY_CTRL and not event.pressed and _kick_charging:
		_perform_kick()
		_kick_charging = false
		_kick_elapsed = 0.0
		_kick_preview.clear()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mouse_event := event as InputEventMouseButton
		var selected_hand: RigidBody2D
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			selected_hand = left_hand
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			selected_hand = right_hand
		else:
			return
		if mouse_event.shift_pressed:
			_force_release_hand(selected_hand)
		else:
			_press_hand_control(selected_hand)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_CTRL:
			_kick_charging = true
			_kick_elapsed = 0.0
			# The contact-normal raycast runs on the next physics tick, where
			# PhysicsDirectSpaceState2D is safe to query.
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_F3:
			toggle_debug()
			get_viewport().set_input_as_handled()

func _press_hand_control(hand: RigidBody2D) -> void:
	if not is_instance_valid(hand):
		return
	var hand_014c: Node = hand
	if bool(hand_014c.get("is_latched")):
		hand_014c.call("unlock_latch")
		hand_014c.call("set_control_active", true)
		return
	if bool(hand.get("is_control_active")):
		return
	hand.call("set_control_active", true)

func _release_hand_control(hand: RigidBody2D) -> void:
	if not is_instance_valid(hand):
		return
	hand.call("set_control_active", false)
	_refresh_mouse_capture()

func _force_release_hand(hand: RigidBody2D) -> void:
	if not is_instance_valid(hand):
		return
	var hand_014c: Node = hand
	hand_014c.call("unlock_latch")
	hand.call("set_control_active", false)
	_refresh_mouse_capture()

func _update_kick_preview(cursor_world: Vector2) -> void:
	_kick_preview.clear()
	var best_score: float = INF
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for foot_data in _feet:
		var foot: RigidBody2D = foot_data["body"]
		var contacting_surface: PhysicsBody2D
		for candidate in foot.get_colliding_bodies():
			if candidate is PhysicsBody2D and not candidate.is_in_group("astronaut"):
				contacting_surface = candidate as PhysicsBody2D
				break
		var braced: bool = is_instance_valid(contacting_surface)
		var push_direction: Vector2 = Vector2.ZERO
		if braced:
			var toward_surface: Vector2 = (contacting_surface.global_position - foot.global_position).normalized()
			var ray_start: Vector2 = foot.global_position - toward_surface * PHYSICS_UNITS.meters_to_pixels(0.30)
			var ray_end: Vector2 = foot.global_position + toward_surface * PHYSICS_UNITS.meters_to_pixels(0.30)
			var query := PhysicsRayQueryParameters2D.create(ray_start, ray_end)
			query.collision_mask = WORLD_LAYER
			query.exclude = [foot.get_rid()]
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				var outward_normal: Vector2 = hit["normal"]
				push_direction = kick_push_direction_from_surface_normal_014c(outward_normal)
			else:
				push_direction = toward_surface
		var score: float = foot.global_position.distance_squared_to(cursor_world)
		if braced:
			score -= 1.0e9
		if score < best_score:
			best_score = score
			var hip_world: Vector2 = torso.to_global(foot_data["hip"])
			var hip_to_cursor: Vector2 = cursor_world - hip_world
			var aim_direction: Vector2 = hip_to_cursor.normalized()
			var max_reach_px: float = PHYSICS_UNITS.meters_to_pixels(KICK_MAX_REACH_M)
			var clamped_cursor: Vector2 = hip_world + aim_direction * minf(hip_to_cursor.length(), max_reach_px)
			_kick_preview = {
				"foot": foot,
				"hip_world": hip_world,
				"foot_world": foot.global_position,
				"aim_world": clamped_cursor,
				"upper": foot_data["upper"],
				"lower": foot_data["lower"],
				"surface_direction": push_direction,
				"is_braced": braced
			}

static func kick_push_direction_from_surface_normal_014c(outward_normal: Vector2) -> Vector2:
	if outward_normal.length_squared() < 0.0001:
		return Vector2.ZERO
	return -outward_normal.normalized()

static func stationary_input_should_latch_014c(stationary_seconds: float) -> bool:
	return stationary_seconds >= HAND_LATCH_DELAY_014C

func _draw_hand(hand: RigidBody2D, hand_color: Color) -> void:
	var hand_node: Node = hand
	var active: bool = bool(hand_node.get("is_control_active"))
	var gripping: bool = bool(hand_node.get("is_gripping"))
	var latched: bool = bool(hand_node.get("is_latched"))
	var center: Vector2 = to_local(hand.global_position)
	var fill: Color
	if bool(hand.call("is_slip_flashing")):
		fill = COLOR_SLIP
	elif gripping:
		fill = Color("36c979")
	else:
		fill = hand_color if active else COLOR_SUIT
	draw_circle(center, 8.5, COLOR_OUTLINE)
	draw_circle(center, 6.0, fill)
	draw_circle(center + Vector2(-1.5, -1.5), 1.8, Color("f5f4e8"))
	if latched:
		var ring_color: Color = Color("36c979") if gripping else Color("e5b65c")
		draw_arc(center, 12.0, 0.0, TAU, 24, ring_color, 2.0, true)
		draw_rect(Rect2(center + Vector2(-2.0, -15.0), Vector2(4.0, 3.0)), ring_color, true)
