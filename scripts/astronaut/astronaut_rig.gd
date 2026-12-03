extends Node2D

const HAND_BODY_SCRIPT: Script = preload("res://scripts/astronaut/hand_body.gd")
const ARTICULATED_BODY_SCRIPT: Script = preload("res://scripts/astronaut/articulated_body.gd")
const TWO_BONE_IK: Script = preload("res://scripts/astronaut/two_bone_ik.gd")
const ANGULAR_SERVO: Script = preload("res://scripts/physics/angular_servo.gd")

const ASTRONAUT_LAYER: int = 2
const WORLD_LAYER: int = 1
const COMBINED_COLLISION_MASK: int = WORLD_LAYER | ASTRONAUT_LAYER

const COLOR_OUTLINE: Color = Color("1b252c")
const COLOR_SUIT: Color = Color("d8ddd6")
const COLOR_SUIT_SHADE: Color = Color("8e9b9c")
const COLOR_LEFT: Color = Color("e8b66f")
const COLOR_RIGHT: Color = Color("79c8c1")
const COLOR_VISOR: Color = Color("253a49")

const SERVO_DAMPING_RATIO: float = 0.95
const SHOULDER_RESPONSE_HZ: float = 5.0
const SHOULDER_MAX_TORQUE: float = 1800.0
const SHOULDER_MAX_ANGULAR_SPEED: float = 8.0
const ELBOW_RESPONSE_HZ: float = 5.4
const ELBOW_MAX_TORQUE: float = 1350.0
const ELBOW_MAX_ANGULAR_SPEED: float = 9.0

var torso: RigidBody2D
var head: RigidBody2D
var left_hand: RigidBody2D
var right_hand: RigidBody2D

## 0 = passive ragdoll; 1 = full active posture control.
## This can later be reduced for unconsciousness or severe impairment.
var muscle_tone: float = 1.0

var _body_parts: Array[RigidBody2D] = []
var _joints: Array[PinJoint2D] = []
var _limb_segments: Array[Dictionary] = []
var _arm_controls: Array[Dictionary] = []
var _joint_stabilizers: Array[Dictionary] = []
var _feet: Array[RigidBody2D] = []
var _debug_visible: bool = false

func _ready() -> void:
	_build_rig()
	_create_camera()
	queue_redraw()

func _build_rig() -> void:
	var torso_shape := RectangleShape2D.new()
	torso_shape.size = Vector2(28.0, 40.0)
	torso = _create_body("Torso", 7.0, Vector2.ZERO, torso_shape)

	var head_shape := CircleShape2D.new()
	head_shape.radius = 10.0
	head = _create_body("Head", 1.2, Vector2(0.0, -31.0), head_shape)
	_make_pin_joint(
		torso, head, Vector2(0.0, -20.0), "NeckJoint",
		55.0, true, 2.5, 120.0, 4.0
	)

	_build_arm(-1.0, "Left", COLOR_LEFT)
	_build_arm(1.0, "Right", COLOR_RIGHT)
	_build_leg(-1.0, "Left")
	_build_leg(1.0, "Right")

func _build_arm(side: float, side_name: String, hand_color: Color) -> void:
	var shoulder := Vector2(14.0 * side, -10.0)
	var elbow := Vector2(29.0 * side, 1.0)
	var wrist := Vector2(38.0 * side, 19.0)

	var upper_arm := _create_segment(
		side_name + "UpperArm", shoulder, elbow, 1.05, 5.0, hand_color
	)
	var forearm := _create_segment(
		side_name + "Forearm", elbow, wrist, 0.72, 4.5, hand_color
	)
	var hand: RigidBody2D = _create_hand(
		side_name + "Hand", wrist, Vector2(38.0 * side, 19.0)
	)

	_make_pin_joint(
		torso, upper_arm, shoulder, side_name + "ShoulderJoint", 165.0
	)
	_make_pin_joint(
		upper_arm, forearm, elbow, side_name + "ElbowJoint", 155.0
	)
	_make_pin_joint(
		forearm, hand, wrist, side_name + "WristJoint",
		85.0, true, 2.8, 85.0, 5.0
	)

	_arm_controls.append({
		"side": side,
		"bend_sign": -side,
		"shoulder": shoulder,
		"upper": upper_arm,
		"lower": forearm,
		"hand": hand,
		"upper_length": shoulder.distance_to(elbow),
		"lower_length": elbow.distance_to(wrist)
	})

	if side < 0.0:
		left_hand = hand
	else:
		right_hand = hand

func _build_leg(side: float, side_name: String) -> void:
	var hip := Vector2(8.0 * side, 15.0)
	var knee := Vector2(12.0 * side, 39.0)
	var ankle := Vector2(10.0 * side, 62.0)

	var upper_leg := _create_segment(
		side_name + "UpperLeg", hip, knee, 1.45, 6.0, COLOR_SUIT_SHADE
	)
	var lower_leg := _create_segment(
		side_name + "LowerLeg", knee, ankle, 1.0, 5.0, COLOR_SUIT_SHADE
	)
	var foot_shape := RectangleShape2D.new()
	foot_shape.size = Vector2(19.0, 8.0)
	var foot := _create_body(
		side_name + "Foot", 0.42, ankle + Vector2(0.0, 5.0), foot_shape
	)
	_feet.append(foot)

	_make_pin_joint(
		torso, upper_leg, hip, side_name + "HipJoint",
		110.0, true, 2.0, 180.0, 3.5
	)
	_make_pin_joint(
		upper_leg, lower_leg, knee, side_name + "KneeJoint",
		135.0, true, 2.2, 130.0, 4.0
	)
	_make_pin_joint(
		lower_leg, foot, ankle, side_name + "AnkleJoint",
		65.0, true, 1.8, 65.0, 3.5
	)

func _create_hand(
	hand_name: String,
	local_position: Vector2,
	rest_offset: Vector2
) -> RigidBody2D:
	var hand: RigidBody2D = HAND_BODY_SCRIPT.new() as RigidBody2D
	hand.name = hand_name
	hand.position = local_position
	hand.collision_layer = ASTRONAUT_LAYER
	hand.collision_mask = COMBINED_COLLISION_MASK
	hand.call("configure", self, torso, rest_offset)
	add_child(hand)
	_body_parts.append(hand)
	return hand

func _create_body(
	body_name: String,
	body_mass: float,
	local_position: Vector2,
	shape: Shape2D
) -> RigidBody2D:
	var body: RigidBody2D = ARTICULATED_BODY_SCRIPT.new() as RigidBody2D
	body.name = body_name
	body.position = local_position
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
	_body_parts.append(body)
	return body

func _create_segment(
	body_name: String,
	start: Vector2,
	finish: Vector2,
	body_mass: float,
	radius: float,
	segment_color: Color
) -> RigidBody2D:
	var length: float = start.distance_to(finish)
	var capsule := CapsuleShape2D.new()
	capsule.radius = radius
	capsule.height = length + radius * 2.0
	var body: RigidBody2D = ARTICULATED_BODY_SCRIPT.new() as RigidBody2D
	body.name = body_name
	body.position = (start + finish) * 0.5
	body.rotation = (finish - start).angle() - PI * 0.5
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
	_body_parts.append(body)
	_limb_segments.append({
		"body": body,
		"length": length,
		"width": radius * 2.0,
		"color": segment_color
	})
	return body

func _make_pin_joint(
	body_a: RigidBody2D,
	body_b: RigidBody2D,
	anchor: Vector2,
	joint_name: String,
	angular_limit_degrees: float,
	stabilize: bool = false,
	stabilizer_frequency_hz: float = 2.0,
	stabilizer_max_torque: float = 100.0,
	stabilizer_max_angular_speed: float = 4.0
) -> PinJoint2D:
	var joint := PinJoint2D.new()
	joint.name = joint_name
	add_child(joint)
	joint.global_position = to_global(anchor)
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
			"rest_relative_angle": wrapf(
				body_b.global_rotation - body_a.global_rotation,
				-PI,
				PI
			),
			"frequency_hz": stabilizer_frequency_hz,
			"maximum_torque": stabilizer_max_torque,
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

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(torso):
		return

	var cursor_world: Vector2 = get_global_mouse_position()
	var left_active: bool = bool(left_hand.get("is_control_active"))
	var right_active: bool = bool(right_hand.get("is_control_active"))
	var both_active: bool = left_active and right_active
	var separation: Vector2 = Vector2(12.0, 0.0).rotated(torso.global_rotation)

	for arm_data in _arm_controls:
		var hand: RigidBody2D = arm_data["hand"]
		var hand_active: bool = bool(hand.get("is_control_active"))
		var target_world: Vector2
		if hand_active:
			target_world = cursor_world
			if both_active:
				if float(arm_data["side"]) < 0.0:
					target_world -= separation
				else:
					target_world += separation
		else:
			target_world = hand.call("get_rest_target_world")
		hand.call("set_control_target", target_world)
		_drive_arm(arm_data, target_world)

	_drive_joint_stabilizers()
	queue_redraw()

func _drive_arm(arm_data: Dictionary, target_world: Vector2) -> void:
	if muscle_tone <= 0.0:
		return

	var shoulder_world: Vector2 = torso.to_global(arm_data["shoulder"])
	var solution: Dictionary = TWO_BONE_IK.solve(
		shoulder_world,
		target_world,
		float(arm_data["upper_length"]),
		float(arm_data["lower_length"]),
		float(arm_data["bend_sign"])
	)
	if solution.is_empty():
		return

	var upper: RigidBody2D = arm_data["upper"]
	var lower: RigidBody2D = arm_data["lower"]
	var desired_upper_relative: float = float(solution["upper_angle"]) - torso.global_rotation
	var desired_lower_relative: float = float(solution["lower_angle"]) - float(solution["upper_angle"])
	_apply_relative_motor(
		torso, upper, desired_upper_relative,
		SHOULDER_RESPONSE_HZ, SERVO_DAMPING_RATIO,
		SHOULDER_MAX_ANGULAR_SPEED,
		SHOULDER_MAX_TORQUE * muscle_tone
	)
	_apply_relative_motor(
		upper, lower, desired_lower_relative,
		ELBOW_RESPONSE_HZ, SERVO_DAMPING_RATIO,
		ELBOW_MAX_ANGULAR_SPEED,
		ELBOW_MAX_TORQUE * muscle_tone
	)

func _drive_joint_stabilizers() -> void:
	if muscle_tone <= 0.0:
		return
	for stabilizer in _joint_stabilizers:
		var parent_body: RigidBody2D = stabilizer["parent"]
		var child_body: RigidBody2D = stabilizer["child"]
		_apply_relative_motor(
			parent_body,
			child_body,
			float(stabilizer["rest_relative_angle"]),
			float(stabilizer["frequency_hz"]),
			SERVO_DAMPING_RATIO,
			float(stabilizer["maximum_angular_speed"]),
			float(stabilizer["maximum_torque"]) * muscle_tone
		)

func _apply_relative_motor(
	parent_body: RigidBody2D,
	child_body: RigidBody2D,
	desired_relative_angle: float,
	natural_frequency_hz: float,
	damping_ratio: float,
	maximum_angular_speed: float,
	maximum_torque: float
) -> void:
	var actual_relative_angle: float = wrapf(
		child_body.global_rotation - parent_body.global_rotation,
		-PI,
		PI
	)
	var angle_error: float = wrapf(
		desired_relative_angle - actual_relative_angle,
		-PI,
		PI
	)
	var relative_angular_velocity: float = child_body.angular_velocity - parent_body.angular_velocity
	var torque: float = ANGULAR_SERVO.calculate_torque(
		float(parent_body.get("computed_inertia")),
		float(child_body.get("computed_inertia")),
		angle_error,
		relative_angular_velocity,
		natural_frequency_hz,
		damping_ratio,
		maximum_angular_speed,
		maximum_torque
	)
	if absf(torque) <= 0.001:
		return
	# Equal and opposite torque preserves angular momentum for internal muscle actuation.
	child_body.apply_torque(torque)
	parent_body.apply_torque(-torque)

func _input(event: InputEvent) -> void:
	# Always process releases, including releases that happen over a GUI control.
	if event is InputEventMouseButton and not event.pressed:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			_deactivate_hand(left_hand)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_deactivate_hand(right_hand)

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
		if key_event.keycode == KEY_F3:
			toggle_debug()
			get_viewport().set_input_as_handled()

func _deactivate_hand(hand: RigidBody2D) -> void:
	if not is_instance_valid(hand):
		return
	hand.call("release_grip")
	hand.call("set_control_active", false)

func set_muscle_tone(value: float) -> void:
	muscle_tone = clampf(value, 0.0, 1.0)

func toggle_debug() -> void:
	_debug_visible = not _debug_visible
	queue_redraw()

func get_body_count() -> int:
	return _body_parts.size()

func get_joint_count() -> int:
	return _joints.size()

func get_joint_limit_count() -> int:
	var limited_count: int = 0
	for joint in _joints:
		if joint.angular_limit_enabled and joint.angular_limit_lower < joint.angular_limit_upper:
			limited_count += 1
	return limited_count

func get_cached_inertia_count() -> int:
	var cached_count: int = 0
	for body in _body_parts:
		if float(body.get("computed_inertia")) > 0.0:
			cached_count += 1
	return cached_count

func get_arm_controller_count() -> int:
	return _arm_controls.size()

func get_stabilizer_count() -> int:
	return _joint_stabilizers.size()

func get_status_text() -> String:
	var left_state: String = _get_hand_state(left_hand)
	var right_state: String = _get_hand_state(right_hand)
	var speed: float = torso.linear_velocity.length()
	return "L: %s    R: %s    BODY SPEED: %0.1f    MUSCLE: %0.0f%%" % [
		left_state, right_state, speed, muscle_tone * 100.0
	]

func _get_hand_state(hand: RigidBody2D) -> String:
	if bool(hand.get("is_gripping")):
		return "GRIPPED"
	if bool(hand.get("is_control_active")):
		return "REACHING"
	return "REST"

func _draw() -> void:
	if not is_instance_valid(torso):
		return

	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		var segment_length: float = segment_data["length"]
		var line_width: float = segment_data["width"]
		var segment_color: Color = segment_data["color"]
		var axis: Vector2 = Vector2.DOWN.rotated(body.rotation)
		var start: Vector2 = body.position - axis * segment_length * 0.5
		var finish: Vector2 = body.position + axis * segment_length * 0.5
		draw_line(start, finish, COLOR_OUTLINE, line_width + 4.0, true)
		draw_line(start, finish, segment_color, line_width, true)
		draw_circle(start, line_width * 0.5, segment_color)
		draw_circle(finish, line_width * 0.5, segment_color)

	for foot in _feet:
		draw_set_transform(foot.position, foot.rotation, Vector2.ONE)
		draw_rect(Rect2(-9.5, -4.0, 19.0, 8.0), COLOR_OUTLINE, true)
		draw_rect(Rect2(-7.5, -2.5, 15.0, 5.0), COLOR_SUIT_SHADE, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(torso.position, torso.rotation, Vector2.ONE)
	draw_rect(Rect2(-16.0, -22.0, 32.0, 44.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-13.0, -19.0, 26.0, 38.0), COLOR_SUIT, true)
	draw_rect(Rect2(-12.0, -3.0, 24.0, 10.0), COLOR_SUIT_SHADE, true)
	draw_rect(Rect2(-5.0, -17.0, 10.0, 5.0), Color("b4c8c2"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(head.position, head.rotation, Vector2.ONE)
	draw_circle(Vector2.ZERO, 11.0, COLOR_OUTLINE)
	draw_circle(Vector2.ZERO, 9.0, COLOR_SUIT_SHADE)
	draw_circle(Vector2(0.0, -1.0), 7.0, COLOR_VISOR)
	draw_line(Vector2(-4.0, -4.0), Vector2(3.0, -5.0), Color("9ac6cd"), 1.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	_draw_hand(left_hand, COLOR_LEFT)
	_draw_hand(right_hand, COLOR_RIGHT)

	if _debug_visible:
		_draw_debug_hand(left_hand, COLOR_LEFT)
		_draw_debug_hand(right_hand, COLOR_RIGHT)
		var velocity_end: Vector2 = torso.position + torso.linear_velocity * 0.22
		draw_line(torso.position, velocity_end, Color("f3d17a"), 2.0, true)
		draw_circle(velocity_end, 3.0, Color("f3d17a"))

func _draw_hand(hand: RigidBody2D, hand_color: Color) -> void:
	var active: bool = bool(hand.get("is_control_active"))
	var gripping: bool = bool(hand.get("is_gripping"))
	var center: Vector2 = hand.position
	var fill: Color = hand_color if active or gripping else COLOR_SUIT
	draw_circle(center, 8.5, COLOR_OUTLINE)
	draw_circle(center, 6.0, fill)
	draw_circle(center + Vector2(-1.5, -1.5), 1.8, Color("f5f4e8"))

func _draw_debug_hand(hand: RigidBody2D, debug_color: Color) -> void:
	var target_world: Vector2 = hand.get("control_target_world")
	var target_local: Vector2 = to_local(target_world)
	draw_line(hand.position, target_local, debug_color, 1.5, true)
	draw_circle(target_local, 5.0, debug_color, false, 1.5)
