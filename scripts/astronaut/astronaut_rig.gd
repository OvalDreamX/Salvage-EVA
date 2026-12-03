extends Node2D

signal debug_toggled(visible: bool)
signal suit_equipment_changed(equipped: bool)

const HAND_BODY_SCRIPT: Script = preload("res://scripts/astronaut/hand_body.gd")
const ARTICULATED_BODY_SCRIPT: Script = preload("res://scripts/astronaut/articulated_body.gd")
const TWO_BONE_IK: Script = preload("res://scripts/astronaut/two_bone_ik.gd")
const ANGULAR_SERVO: Script = preload("res://scripts/physics/angular_servo.gd")
const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")
const HUMAN_MASS: Script = preload("res://scripts/astronaut/human_mass_profile.gd")

const ASTRONAUT_LAYER: int = 2
const WORLD_LAYER: int = 1
const COMBINED_COLLISION_MASK: int = WORLD_LAYER | ASTRONAUT_LAYER

const COLOR_OUTLINE: Color = Color("1b252c")
const COLOR_BASE_BODY: Color = Color("566b78")
const COLOR_SUIT: Color = Color("d8ddd6")
const COLOR_SUIT_SHADE: Color = Color("8e9b9c")
const COLOR_LEFT: Color = Color("e8b66f")
const COLOR_RIGHT: Color = Color("79c8c1")
const COLOR_SLIP: Color = Color("ff3434")

## Arm controls are SI values: torque N*m, inertia kg*m^2, speed rad/s.
const SERVO_DAMPING_RATIO: float = 0.88
const SHOULDER_MAX_TORQUE_NM: float = 48.0
const ELBOW_MAX_TORQUE_NM: float = 30.0
const SHOULDER_MAX_ANGULAR_SPEED: float = 14.0
const ELBOW_MAX_ANGULAR_SPEED: float = 16.0
const DEFAULT_ARM_RESPONSE_HZ: float = 8.0

## Reference xEMU system mass: 334 lb (151.5 kg). Future suit is 75% of that total.
## The 75% factor is applied to both pressure garment and xPLSS mass.
const MODERN_XEMU_TOTAL_MASS_KG: float = 334.0 * 0.45359237
const FUTURE_SUIT_MASS_FACTOR: float = 0.75
const EVA_GARMENT_MASS_KG: float = 119.0 * 0.45359237 * FUTURE_SUIT_MASS_FACTOR
const EVA_BACKPACK_MASS_KG: float = 215.0 * 0.45359237 * FUTURE_SUIT_MASS_FACTOR
const EVA_TOTAL_MASS_KG: float = EVA_GARMENT_MASS_KG + EVA_BACKPACK_MASS_KG

const NEUTRAL_TORSO_ANGLE_DEGREES: float = -7.0
const NEUTRAL_HEAD_ANGLE_DEGREES: float = 12.0
const KICK_MIN_CHARGE_SECONDS: float = 0.08
const KICK_MAX_CHARGE_SECONDS: float = 0.75
const KICK_MIN_TORQUE_NM: float = 22.0
const KICK_MAX_TORQUE_NM: float = 65.0
const KICK_MIN_EXTENSION_SECONDS: float = 0.12
const KICK_MAX_EXTENSION_SECONDS: float = 0.24
const KICK_ALIGNMENT_DOT: float = 0.55
const KICK_MAX_REACH_M: float = 1.20

var torso: RigidBody2D
var head: RigidBody2D
var left_hand: RigidBody2D
var right_hand: RigidBody2D
var suit_body: RigidBody2D
var backpack_body: RigidBody2D

## 0 = passive ragdoll; 1 = full active posture control.
var muscle_tone: float = 1.0
var arm_motor_strength: float = 1.0
var arm_response_hz: float = DEFAULT_ARM_RESPONSE_HZ
var joint_stiffness_multiplier: float = 1.0
var suit_equipped: bool = false

var _body_parts: Array[RigidBody2D] = []
var _equipment_bodies: Array[RigidBody2D] = []
var _joints: Array[Joint2D] = []
var _equipment_joints: Array[Joint2D] = []
var _limb_segments: Array[Dictionary] = []
var _arm_controls: Array[Dictionary] = []
var _joint_stabilizers: Array[Dictionary] = []
var _feet: Array[Dictionary] = []
var _debug_visible: bool = false
var _kick_charging: bool = false
var _kick_elapsed: float = 0.0
var _kick_preview: Dictionary = {}
var _kick_active_data: Dictionary = {}
var _kick_visual_time: float = 0.0
var _kick_visual_duration: float = 0.20
var _kick_visual_scale: float = 1.0

func _ready() -> void:
	_build_rig()
	_create_camera()
	queue_redraw()

func _build_rig() -> void:
	var torso_shape := RectangleShape2D.new()
	torso_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.40, 0.54))
	torso = _create_body("Torso", HUMAN_MASS.segment_mass("torso"), Vector2.ZERO, torso_shape)
	torso.rotation = deg_to_rad(NEUTRAL_TORSO_ANGLE_DEGREES)

	var head_shape := CircleShape2D.new()
	head_shape.radius = PHYSICS_UNITS.meters_to_pixels(0.11)
	head = _create_body_at_world(
		"Head", HUMAN_MASS.segment_mass("head"), torso.to_global(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, -0.42))),
		head_shape, torso.global_rotation + deg_to_rad(NEUTRAL_HEAD_ANGLE_DEGREES)
	)
	_make_pin_joint(torso, head, torso.to_global(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, -0.27))), "NeckJoint", 38.0, true, 2.8, 5.0, 5.0)

	_build_arm(-1.0, "Left", COLOR_LEFT)
	_build_arm(1.0, "Right", COLOR_RIGHT)
	_build_leg(-1.0, "Left")
	_build_leg(1.0, "Right")

func _build_arm(side: float, side_name: String, hand_color: Color) -> void:
	# Neutral microgravity posture: shoulders abducted, elbows flexed, hands relaxed.
	var shoulder: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.18 * side, -0.13))
	var elbow: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.43 * side, -0.29))
	var wrist: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.48 * side, -0.04))
	var upper_arm := _create_segment(
		side_name + "UpperArm", shoulder, elbow,
		HUMAN_MASS.segment_mass("upper_arm", 2), PHYSICS_UNITS.meters_to_pixels(0.05), hand_color
	)
	var forearm := _create_segment(
		side_name + "Forearm", elbow, wrist,
		HUMAN_MASS.segment_mass("forearm", 2), PHYSICS_UNITS.meters_to_pixels(0.045), hand_color
	)
	var hand: RigidBody2D = _create_hand(side_name + "Hand", wrist, wrist)

	var shoulder_joint := _make_pin_joint(
		torso, upper_arm, torso.to_global(shoulder), side_name + "ShoulderJoint", 155.0
	)
	var elbow_joint := _make_pin_joint(
		upper_arm, forearm, torso.to_global(elbow), side_name + "ElbowJoint", 155.0
	)
	_make_pin_joint(
		forearm, hand, torso.to_global(wrist), side_name + "WristJoint", 82.0, true, 2.6, 3.0, 5.0
	)

	_arm_controls.append({
		"side": side,
		"shoulder": shoulder,
		"elbow": elbow,
		"upper": upper_arm,
		"lower": forearm,
		"hand": hand,
		"upper_length": shoulder.distance_to(elbow),
		"lower_length": elbow.distance_to(wrist),
		"rest_shoulder_angle": wrapf(upper_arm.global_rotation - torso.global_rotation, -PI, PI),
		"rest_elbow_angle": wrapf(forearm.global_rotation - upper_arm.global_rotation, -PI, PI),
		"shoulder_joint": shoulder_joint,
		"elbow_joint": elbow_joint
	})
	if side < 0.0:
		left_hand = hand
	else:
		right_hand = hand

func _build_leg(side: float, side_name: String) -> void:
	# Narrow hip/knee spacing prevents the wide sideways split seen in 0.1.2.
	var hip: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.09 * side, 0.26))
	var knee: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.17 * side, 0.65))
	var ankle: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.08 * side, 1.08))
	var upper_leg := _create_segment(
		side_name + "UpperLeg", hip, knee,
		HUMAN_MASS.segment_mass("thigh", 2), PHYSICS_UNITS.meters_to_pixels(0.065), COLOR_SUIT_SHADE
	)
	var lower_leg := _create_segment(
		side_name + "LowerLeg", knee, ankle,
		HUMAN_MASS.segment_mass("shank", 2), PHYSICS_UNITS.meters_to_pixels(0.055), COLOR_SUIT_SHADE
	)
	var foot_shape := RectangleShape2D.new()
	foot_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.24, 0.10))
	var foot := _create_body_at_world(
		side_name + "Foot", HUMAN_MASS.segment_mass("foot", 2),
		torso.to_global(ankle + PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, 0.05))), foot_shape, torso.global_rotation
	)
	foot.contact_monitor = true
	foot.max_contacts_reported = 6
	_feet.append({"side": side, "body": foot, "hip": hip, "upper": upper_leg, "lower": lower_leg})

	_make_pin_joint(torso, upper_leg, torso.to_global(hip), side_name + "HipJoint", 38.0, true, 2.1, 7.0, 4.0)
	_make_pin_joint(upper_leg, lower_leg, torso.to_global(knee), side_name + "KneeJoint", 78.0, true, 2.4, 7.0, 5.0)
	_make_pin_joint(lower_leg, foot, torso.to_global(ankle), side_name + "AnkleJoint", 28.0, true, 3.2, 5.0, 5.0)

func _create_hand(hand_name: String, local_position: Vector2, rest_offset: Vector2) -> RigidBody2D:
	var hand: RigidBody2D = HAND_BODY_SCRIPT.new() as RigidBody2D
	hand.name = hand_name
	hand.add_to_group("astronaut")
	hand.collision_layer = ASTRONAUT_LAYER
	hand.collision_mask = COMBINED_COLLISION_MASK
	hand.call("configure", self, torso, rest_offset)
	add_child(hand)
	hand.global_position = torso.to_global(local_position)
	hand.global_rotation = torso.global_rotation
	_body_parts.append(hand)
	return hand

func _create_body(body_name: String, body_mass: float, local_position: Vector2, shape: Shape2D) -> RigidBody2D:
	return _create_body_at_world(body_name, body_mass, to_global(local_position), shape, 0.0)

func _create_body_at_world(body_name: String, body_mass: float, world_position: Vector2, shape: Shape2D, world_rotation: float) -> RigidBody2D:
	var body: RigidBody2D = ARTICULATED_BODY_SCRIPT.new() as RigidBody2D
	body.name = body_name
	body.add_to_group("astronaut")
	body.mass = body_mass
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = ASTRONAUT_LAYER
	body.collision_mask = COMBINED_COLLISION_MASK
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	body.global_position = world_position
	body.global_rotation = world_rotation
	_body_parts.append(body)
	return body

func _create_segment(body_name: String, start_local: Vector2, finish_local: Vector2, body_mass: float, radius_px: float, segment_color: Color) -> RigidBody2D:
	var start_world: Vector2 = torso.to_global(start_local)
	var finish_world: Vector2 = torso.to_global(finish_local)
	var length_px: float = start_world.distance_to(finish_world)
	var capsule := CapsuleShape2D.new()
	capsule.radius = radius_px
	capsule.height = length_px + radius_px * 2.0
	var body: RigidBody2D = ARTICULATED_BODY_SCRIPT.new() as RigidBody2D
	body.name = body_name
	body.add_to_group("astronaut")
	body.mass = body_mass
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = ASTRONAUT_LAYER
	body.collision_mask = COMBINED_COLLISION_MASK
	var collision := CollisionShape2D.new()
	collision.shape = capsule
	body.add_child(collision)
	add_child(body)
	body.global_position = (start_world + finish_world) * 0.5
	body.global_rotation = (finish_world - start_world).angle() - PI * 0.5
	_body_parts.append(body)
	_limb_segments.append({
		"body": body,
		"length": length_px,
		"width": radius_px * 2.0,
		"color": segment_color,
		"visual_scale": 0.94,
		"kick_leg": body_name.contains("Leg")
	})
	return body

func _make_pin_joint(body_a: RigidBody2D, body_b: RigidBody2D, anchor_world: Vector2, joint_name: String, angular_limit_degrees: float, stabilize: bool = false, stabilizer_frequency_hz: float = 2.0, stabilizer_max_torque_nm: float = 5.0, stabilizer_max_angular_speed: float = 5.0) -> PinJoint2D:
	var joint := PinJoint2D.new()
	joint.name = joint_name
	add_child(joint)
	joint.global_position = anchor_world
	joint.node_a = body_a.get_path()
	joint.node_b = body_b.get_path()
	joint.disable_collision = true
	joint.softness = 0.0
	joint.angular_limit_enabled = angular_limit_degrees > 0.0
	joint.angular_limit_lower = deg_to_rad(-angular_limit_degrees)
	joint.angular_limit_upper = deg_to_rad(angular_limit_degrees)
	_joints.append(joint)
	if stabilize:
		_joint_stabilizers.append({
			"parent": body_a,
			"child": body_b,
			"rest_relative_angle": wrapf(body_b.global_rotation - body_a.global_rotation, -PI, PI),
			"frequency_hz": stabilizer_frequency_hz,
			"maximum_torque_nm": stabilizer_max_torque_nm,
			"maximum_angular_speed": stabilizer_max_angular_speed
		})
	return joint

func _create_camera() -> void:
	var camera := Camera2D.new()
	camera.name = "FollowCamera"
	camera.zoom = Vector2(0.9, 0.9)
	camera.ignore_rotation = true
	camera.enabled = true
	torso.add_child(camera)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(torso):
		return
	var cursor_world: Vector2 = get_global_mouse_position()
	var left_active: bool = bool(left_hand.get("is_control_active"))
	var right_active: bool = bool(right_hand.get("is_control_active"))
	var both_active: bool = left_active and right_active
	var separation: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.12, 0.0)).rotated(torso.global_rotation)
	for arm_data in _arm_controls:
		var hand: RigidBody2D = arm_data["hand"]
		var target_world: Vector2
		if bool(hand.get("is_control_active")):
			target_world = cursor_world
			if both_active:
				target_world += separation * (-1.0 if float(arm_data["side"]) < 0.0 else 1.0)
		else:
			target_world = hand.call("get_rest_target_world")
		hand.call("set_control_target", target_world)
		_drive_arm(arm_data, target_world)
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
	queue_redraw()

func _drive_arm(arm_data: Dictionary, target_world: Vector2) -> void:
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
	var response_hz: float = arm_response_hz * (1.0 / (1.0 + (0.22 if suit_equipped else 0.0)))
	var shoulder_torque: float = SHOULDER_MAX_TORQUE_NM * arm_motor_strength
	var elbow_torque: float = ELBOW_MAX_TORQUE_NM * arm_motor_strength
	_apply_relative_motor(
		torso, upper, float(solution["upper_angle"]) - torso.global_rotation,
		response_hz, SERVO_DAMPING_RATIO, SHOULDER_MAX_ANGULAR_SPEED, shoulder_torque * muscle_tone
	)
	_apply_relative_motor(
		upper, lower, float(solution["lower_angle"]) - float(solution["upper_angle"]),
		response_hz * 1.05, SERVO_DAMPING_RATIO, ELBOW_MAX_ANGULAR_SPEED, elbow_torque * muscle_tone
	)
	# EVA joints resist movement away from neutral through passive suit stiffness.
	var suit_resistance: float = 1.0 if suit_equipped else 0.35
	var resistance_multiplier: float = joint_stiffness_multiplier * suit_resistance
	_apply_relative_motor(
		torso, upper, float(arm_data["rest_shoulder_angle"]),
		1.1 * joint_stiffness_multiplier, 0.9, 5.0, 2.0 * resistance_multiplier
	)
	_apply_relative_motor(
		upper, lower, float(arm_data["rest_elbow_angle"]),
		1.2 * joint_stiffness_multiplier, 0.9, 5.0, 1.5 * resistance_multiplier
	)

func _drive_joint_stabilizers() -> void:
	if muscle_tone <= 0.0:
		return
	var suit_factor: float = 1.45 if suit_equipped else 1.0
	for stabilizer in _joint_stabilizers:
		var parent_body: RigidBody2D = stabilizer["parent"]
		var child_body: RigidBody2D = stabilizer["child"]
		if not _kick_active_data.is_empty():
			if child_body == _kick_active_data["upper"] or child_body == _kick_active_data["lower"]:
				continue
		_apply_relative_motor(
			parent_body, child_body, float(stabilizer["rest_relative_angle"]),
			float(stabilizer["frequency_hz"]) * joint_stiffness_multiplier * suit_factor,
			SERVO_DAMPING_RATIO,
			float(stabilizer["maximum_angular_speed"]),
			float(stabilizer["maximum_torque_nm"]) * joint_stiffness_multiplier * suit_factor * muscle_tone
		)

func _apply_relative_motor(parent_body: RigidBody2D, child_body: RigidBody2D, desired_relative_angle: float, natural_frequency_hz: float, damping_ratio: float, maximum_angular_speed: float, maximum_torque_nm: float) -> void:
	var actual_relative_angle: float = wrapf(child_body.global_rotation - parent_body.global_rotation, -PI, PI)
	var angle_error: float = wrapf(desired_relative_angle - actual_relative_angle, -PI, PI)
	var relative_angular_velocity: float = child_body.angular_velocity - parent_body.angular_velocity
	var torque_nm: float = ANGULAR_SERVO.calculate_torque(
		float(parent_body.get("computed_inertia")), float(child_body.get("computed_inertia")),
		angle_error, relative_angular_velocity, natural_frequency_hz, damping_ratio,
		maximum_angular_speed, maximum_torque_nm
	)
	if absf(torque_nm) <= 0.0001:
		return
	var engine_torque: float = PHYSICS_UNITS.newton_meters_to_engine_torque(torque_nm)
	child_body.apply_torque(engine_torque)
	parent_body.apply_torque(-engine_torque)

func _update_kick_preview(cursor_world: Vector2) -> void:
	_kick_preview.clear()
	var best_score: float = INF
	for foot_data in _feet:
		var foot: RigidBody2D = foot_data["body"]
		var surface: Node2D = null
		for candidate in foot.get_colliding_bodies():
			if candidate is Node2D and not candidate.is_in_group("astronaut"):
				surface = candidate as Node2D
				break
		var distance: float = foot.global_position.distance_squared_to(cursor_world)
		# Prefer a braced foot; if neither is braced, still show the constrained aim line.
		var score: float = distance - (1000000000.0 if is_instance_valid(surface) else 0.0)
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
				"surface_direction": (surface.global_position - foot.global_position).normalized() if is_instance_valid(surface) else Vector2.ZERO,
				"is_braced": is_instance_valid(surface)
			}

func _perform_kick() -> void:
	if _kick_preview.is_empty() or not bool(_kick_preview["is_braced"]):
		return
	var hip_world: Vector2 = _kick_preview["hip_world"]
	var aim_world: Vector2 = _kick_preview["aim_world"]
	var kick_direction: Vector2 = (aim_world - hip_world).normalized()
	if kick_direction.length_squared() < 0.5:
		return
	var push_into_surface: Vector2 = -kick_direction
	var surface_direction: Vector2 = _kick_preview["surface_direction"]
	if push_into_surface.dot(surface_direction) < KICK_ALIGNMENT_DOT:
		return

	var charge: float = clampf(_kick_elapsed, KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS)
	var charge_ratio: float = inverse_lerp(KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS, charge)
	var kick_torque_nm: float = lerpf(KICK_MIN_TORQUE_NM, KICK_MAX_TORQUE_NM, charge_ratio)
	var extension_duration: float = lerpf(KICK_MIN_EXTENSION_SECONDS, KICK_MAX_EXTENSION_SECONDS, charge_ratio)
	var extension_angle: float = push_into_surface.angle() - PI * 0.5
	_kick_active_data = {
		"upper": _kick_preview["upper"],
		"lower": _kick_preview["lower"],
		"upper_target_angle": extension_angle,
		"lower_target_angle": extension_angle,
		"torque_nm": kick_torque_nm,
		"remaining": extension_duration
	}
	_kick_visual_time = extension_duration
	_kick_visual_duration = extension_duration
	_kick_visual_scale = 1.12

func _drive_kick_extension(delta: float) -> void:
	if _kick_active_data.is_empty():
		return
	if muscle_tone <= 0.0:
		_kick_active_data.clear()
		return
	var upper: RigidBody2D = _kick_active_data["upper"]
	var lower: RigidBody2D = _kick_active_data["lower"]
	var target_upper_angle: float = float(_kick_active_data["upper_target_angle"])
	var target_lower_angle: float = float(_kick_active_data["lower_target_angle"])
	var suit_resistance: float = 1.25 if suit_equipped else 1.0
	var torque_nm: float = float(_kick_active_data["torque_nm"]) / (suit_resistance * joint_stiffness_multiplier)
	_apply_relative_motor(
		torso, upper, target_upper_angle - torso.global_rotation,
		10.0, SERVO_DAMPING_RATIO, 14.0, torque_nm
	)
	_apply_relative_motor(
		upper, lower, target_lower_angle - target_upper_angle,
		10.5, SERVO_DAMPING_RATIO, 16.0, torque_nm * 0.70
	)
	_kick_active_data["remaining"] = float(_kick_active_data["remaining"]) - delta
	if float(_kick_active_data["remaining"]) <= 0.0:
		_kick_active_data.clear()

static func kick_torque_for_charge(charge_seconds: float) -> float:
	var charge: float = clampf(charge_seconds, KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS)
	var ratio: float = inverse_lerp(KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS, charge)
	return lerpf(KICK_MIN_TORQUE_NM, KICK_MAX_TORQUE_NM, ratio)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_deactivate_hand(left_hand)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_deactivate_hand(right_hand)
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
			_deactivate_hand(selected_hand)
		else:
			selected_hand.call("set_control_active", true)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_CTRL:
			_kick_charging = true
			_kick_elapsed = 0.0
			_update_kick_preview(get_global_mouse_position())
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_F3:
			toggle_debug()
			get_viewport().set_input_as_handled()

func _deactivate_hand(hand: RigidBody2D) -> void:
	if not is_instance_valid(hand):
		return
	hand.call("release_grip")
	hand.call("set_control_active", false)

func set_muscle_tone(value: float) -> void:
	muscle_tone = clampf(value, 0.0, 1.0)

func set_arm_motor_strength(value: float) -> void:
	arm_motor_strength = clampf(value, 0.25, 3.0)

func set_arm_response_hz(value: float) -> void:
	arm_response_hz = clampf(value, 3.0, 12.0)

func set_joint_stiffness_multiplier(value: float) -> void:
	joint_stiffness_multiplier = clampf(value, 0.25, 2.5)

func set_suit_equipped(value: bool) -> void:
	if value == suit_equipped:
		return
	call_deferred("_apply_suit_equipped", value)

func _apply_suit_equipped(value: bool) -> void:
	if value == suit_equipped:
		return
	if value:
		_create_equipment()
	else:
		_remove_equipment()
	suit_equipped = value
	suit_equipment_changed.emit(suit_equipped)
	queue_redraw()

func _create_equipment() -> void:
	var suit_shape := RectangleShape2D.new()
	suit_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.46, 0.62))
	suit_body = _create_equipment_body("EVASuit", EVA_GARMENT_MASS_KG, torso.global_position, suit_shape, torso.global_rotation)
	_make_equipment_lock(torso, suit_body, torso.global_position, "SuitToTorsoLock")

	var backpack_shape := RectangleShape2D.new()
	backpack_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.38, 0.48))
	var backpack_position: Vector2 = torso.to_global(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, 0.27)))
	backpack_body = _create_equipment_body("LifeSupportBackpack", EVA_BACKPACK_MASS_KG, backpack_position, backpack_shape, torso.global_rotation)
	_make_equipment_lock(suit_body, backpack_body, backpack_position, "BackpackToSuitLock")

func _make_equipment_lock(body_a: RigidBody2D, body_b: RigidBody2D, anchor_world: Vector2, joint_name: String) -> void:
	# Godot 2D has no FixedJoint2D. A PinJoint2D with a near-zero angular
	# interval locks relative rotation while preserving a physical joint link.
	var joint := PinJoint2D.new()
	joint.name = joint_name
	add_child(joint)
	joint.global_position = anchor_world
	joint.node_a = body_a.get_path()
	joint.node_b = body_b.get_path()
	joint.disable_collision = true
	joint.softness = 0.0
	joint.angular_limit_enabled = true
	joint.angular_limit_lower = -0.001
	joint.angular_limit_upper = 0.001
	_equipment_joints.append(joint)

func _create_equipment_body(body_name: String, body_mass: float, world_position: Vector2, shape: Shape2D, world_rotation: float) -> RigidBody2D:
	var body: RigidBody2D = ARTICULATED_BODY_SCRIPT.new() as RigidBody2D
	body.name = body_name
	body.add_to_group("astronaut")
	body.mass = body_mass
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = ASTRONAUT_LAYER
	# Equipment shells collide with the environment, not the astronaut's own limbs.
	body.collision_mask = WORLD_LAYER
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	body.global_position = world_position
	body.global_rotation = world_rotation
	_equipment_bodies.append(body)
	return body

func _remove_equipment() -> void:
	for joint in _equipment_joints:
		if is_instance_valid(joint):
			joint.queue_free()
	_equipment_joints.clear()
	for body in _equipment_bodies:
		if is_instance_valid(body):
			body.queue_free()
	_equipment_bodies.clear()
	suit_body = null
	backpack_body = null

func toggle_debug() -> void:
	_debug_visible = not _debug_visible
	debug_toggled.emit(_debug_visible)
	queue_redraw()

func get_body_count() -> int:
	return _body_parts.size()

func get_total_physics_body_count() -> int:
	return _body_parts.size() + _equipment_bodies.size()

func get_joint_count() -> int:
	return _joints.size()

func get_equipment_joint_count() -> int:
	return _equipment_joints.size()

func get_joint_limit_count() -> int:
	var count: int = 0
	for joint in _joints:
		if joint is PinJoint2D and (joint as PinJoint2D).angular_limit_enabled:
			count += 1
	return count

func get_cached_inertia_count() -> int:
	var count: int = 0
	for body in _body_parts + _equipment_bodies:
		if float(body.get("computed_inertia")) > 0.0:
			count += 1
	return count

func get_arm_controller_count() -> int:
	return _arm_controls.size()

func get_stabilizer_count() -> int:
	return _joint_stabilizers.size()

func get_base_human_mass_kg() -> float:
	var total: float = 0.0
	for body in _body_parts:
		total += body.mass
	return total

func get_equipment_mass_kg() -> float:
	var total: float = 0.0
	for body in _equipment_bodies:
		total += body.mass
	return total

func get_total_mass_kg() -> float:
	return get_base_human_mass_kg() + get_equipment_mass_kg()

func get_status_text() -> String:
	var left_state: String = _get_hand_state(left_hand)
	var right_state: String = _get_hand_state(right_hand)
	var speed_m_s: float = PHYSICS_UNITS.pixels_to_meters(torso.linear_velocity.length())
	return "L: %s    R: %s    SPEED: %0.2f m/s    MASS: %0.1f kg" % [left_state, right_state, speed_m_s, get_total_mass_kg()]

func _get_hand_state(hand: RigidBody2D) -> String:
	if bool(hand.get("is_gripping")):
		return "GRIPPED"
	if bool(hand.get("is_control_active")):
		return "REACHING"
	return "REST"

func _draw() -> void:
	if not is_instance_valid(torso):
		return
	_draw_equipment()
	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		var length_px: float = float(segment_data["length"])
		var visual_scale: float = float(segment_data["visual_scale"])
		if bool(segment_data["kick_leg"]) and _kick_visual_time > 0.0:
			visual_scale *= _kick_visual_scale
		var line_width: float = float(segment_data["width"])
		var segment_color: Color = segment_data["color"]
		var axis: Vector2 = Vector2.DOWN.rotated(body.global_rotation)
		var start_world: Vector2 = body.global_position - axis * length_px * visual_scale * 0.5
		var finish_world: Vector2 = body.global_position + axis * length_px * visual_scale * 0.5
		var start: Vector2 = to_local(start_world)
		var finish: Vector2 = to_local(finish_world)
		draw_line(start, finish, COLOR_OUTLINE, line_width + 4.0, true)
		draw_line(start, finish, segment_color, line_width, true)
		draw_circle(start, line_width * 0.5, segment_color)
		draw_circle(finish, line_width * 0.5, segment_color)

	for foot_data in _feet:
		var foot: RigidBody2D = foot_data["body"]
		draw_set_transform(to_local(foot.global_position), foot.global_rotation - global_rotation, Vector2.ONE)
		draw_rect(Rect2(-12.0, -5.0, 24.0, 10.0), COLOR_OUTLINE, true)
		draw_rect(Rect2(-10.0, -3.5, 20.0, 7.0), COLOR_SUIT_SHADE, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(to_local(torso.global_position), torso.global_rotation - global_rotation, Vector2.ONE)
	draw_rect(Rect2(-21.0, -28.0, 42.0, 56.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-17.0, -24.0, 34.0, 48.0), COLOR_BASE_BODY, true)
	draw_rect(Rect2(-15.0, -4.0, 30.0, 11.0), Color("354a57"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_suit_overlay()

	draw_set_transform(to_local(head.global_position), head.global_rotation - global_rotation, Vector2.ONE)
	draw_circle(Vector2.ZERO, 11.0, COLOR_OUTLINE)
	draw_circle(Vector2.ZERO, 9.0, Color("b7a18e"))
	draw_circle(Vector2(0.0, -1.0), 5.0, Color("6f8490"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	_draw_hand(left_hand, COLOR_LEFT)
	_draw_hand(right_hand, COLOR_RIGHT)
	if _debug_visible:
		_draw_debug_hand(left_hand, COLOR_LEFT)
		_draw_debug_hand(right_hand, COLOR_RIGHT)
		var velocity_end: Vector2 = to_local(torso.global_position + torso.linear_velocity * 0.22)
		draw_line(to_local(torso.global_position), velocity_end, Color("f3d17a"), 2.0, true)
		draw_circle(velocity_end, 3.0, Color("f3d17a"))
	if _kick_charging and not _kick_preview.is_empty():
		var foot_world: Vector2 = _kick_preview["foot_world"]
		var hip_world: Vector2 = _kick_preview["hip_world"]
		var aim_world: Vector2 = _kick_preview["aim_world"]
		draw_line(to_local(foot_world), to_local(hip_world), Color("e5d28b"), 2.0, true)
		draw_line(to_local(hip_world), to_local(aim_world), Color("f0a45c"), 2.0, true)

func _draw_equipment() -> void:
	if not suit_equipped or not is_instance_valid(suit_body) or not is_instance_valid(backpack_body):
		return
	# Backpack is drawn first to preserve overlap/depth cues in the top-down view.
	draw_set_transform(to_local(backpack_body.global_position), backpack_body.global_rotation - global_rotation, Vector2.ONE)
	draw_rect(Rect2(-21.0, -26.0, 42.0, 52.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-18.0, -23.0, 36.0, 46.0), Color("87979a"), true)
	draw_rect(Rect2(-13.0, -16.0, 26.0, 13.0), Color("596b72"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_suit_overlay() -> void:
	if not suit_equipped or not is_instance_valid(suit_body):
		return
	draw_set_transform(to_local(suit_body.global_position), suit_body.global_rotation - global_rotation, Vector2.ONE)
	draw_rect(Rect2(-24.0, -32.0, 48.0, 64.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-21.0, -29.0, 42.0, 58.0), COLOR_SUIT, true)
	draw_rect(Rect2(-18.0, -5.0, 36.0, 14.0), COLOR_SUIT_SHADE, true)
	draw_rect(Rect2(-8.0, -25.0, 16.0, 9.0), Color("b4c8c2"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_hand(hand: RigidBody2D, hand_color: Color) -> void:
	var active: bool = bool(hand.get("is_control_active"))
	var gripping: bool = bool(hand.get("is_gripping"))
	var center: Vector2 = to_local(hand.global_position)
	var fill: Color = COLOR_SLIP if bool(hand.call("is_slip_flashing")) else (hand_color if active or gripping else COLOR_SUIT)
	draw_circle(center, 8.5, COLOR_OUTLINE)
	draw_circle(center, 6.0, fill)
	draw_circle(center + Vector2(-1.5, -1.5), 1.8, Color("f5f4e8"))

func _draw_debug_hand(hand: RigidBody2D, debug_color: Color) -> void:
	var target_world: Vector2 = hand.get("control_target_world")
	var target_local: Vector2 = to_local(target_world)
	draw_line(to_local(hand.global_position), target_local, debug_color, 1.5, true)
	draw_circle(target_local, 5.0, debug_color, false, 1.5)
