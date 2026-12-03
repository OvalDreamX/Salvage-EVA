extends "res://scripts/astronaut/astronaut_rig.gd"

## 0.1.4b transitional rig: keep the 0.1.4 articulated controller, but
## correct the neutral pose, remove self-collision, and model EVA equipment as
## mass properties plus collision shapes attached to the existing torso body.

const EVA_B_GARMENT_MASS_KG: float = 119.0 * 0.45359237 * 0.75
const EVA_B_BACKPACK_MASS_KG: float = 215.0 * 0.45359237 * 0.75
const EVA_B_TOTAL_MASS_KG: float = EVA_B_GARMENT_MASS_KG + EVA_B_BACKPACK_MASS_KG

const TORSO_SIZE_M: Vector2 = Vector2(0.40, 0.54)
const SUIT_SIZE_M: Vector2 = Vector2(0.46, 0.62)
const BACKPACK_SIZE_M: Vector2 = Vector2(0.38, 0.48)
## Negative Y is the neck/head side in the project's body-local screen plane.
const BACKPACK_OFFSET_M: Vector2 = Vector2(0.0, -0.34)
const KICK_014B_MIN_TORQUE_NM: float = 45.0
const KICK_014B_MAX_TORQUE_NM: float = 135.0
const KICK_014B_MIN_DURATION_S: float = 0.22
const KICK_014B_MAX_DURATION_S: float = 0.38
const KICK_014B_HIP_LIMIT_DEGREES: float = 38.0

var _equipment_shapes: Array[CollisionShape2D] = []

func _ready() -> void:
	# The base class builds the complete articulated rig and camera first.
	super._ready()
	# All astronaut parts collide with the environment only. This includes the
	# hands and feet; joint collision suppression is no longer relied on to
	# prevent non-adjacent self-collisions.
	for body in _body_parts:
		if is_instance_valid(body):
			body.collision_mask = WORLD_LAYER

func _build_arm(side: float, side_name: String, hand_color: Color) -> void:
	# Folded neutral microgravity pose: elbows stay near the torso and hands
	# rest around the waist/hip line instead of flaring outward.
	var shoulder: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.16 * side, -0.13))
	var elbow: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.27 * side, 0.04))
	var wrist: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.17 * side, 0.29))
	var upper_arm: RigidBody2D = _create_segment(
		side_name + "UpperArm", shoulder, elbow,
		HUMAN_MASS.segment_mass("upper_arm", 2), PHYSICS_UNITS.meters_to_pixels(0.05), hand_color
	)
	var forearm: RigidBody2D = _create_segment(
		side_name + "Forearm", elbow, wrist,
		HUMAN_MASS.segment_mass("forearm", 2), PHYSICS_UNITS.meters_to_pixels(0.045), hand_color
	)
	var hand: RigidBody2D = _create_hand(side_name + "Hand", wrist, wrist)
	var shoulder_joint: PinJoint2D = _make_pin_joint(
		torso, upper_arm, torso.to_global(shoulder), side_name + "ShoulderJoint", 155.0
	)
	var elbow_joint: PinJoint2D = _make_pin_joint(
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
	# The ankles cross slightly in neutral posture. Left is constructed/drawn
	# first; right is deliberately layered over it in _draw().
	var hip: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.09 * side, 0.26))
	var knee: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.15 * side, 0.63))
	var ankle: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-0.045 * side, 1.05))
	var upper_leg: RigidBody2D = _create_segment(
		side_name + "UpperLeg", hip, knee,
		HUMAN_MASS.segment_mass("thigh", 2), PHYSICS_UNITS.meters_to_pixels(0.065), COLOR_SUIT_SHADE
	)
	var lower_leg: RigidBody2D = _create_segment(
		side_name + "LowerLeg", knee, ankle,
		HUMAN_MASS.segment_mass("shank", 2), PHYSICS_UNITS.meters_to_pixels(0.055), COLOR_SUIT_SHADE
	)
	var foot_shape: RectangleShape2D = RectangleShape2D.new()
	foot_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.24, 0.10))
	var foot: RigidBody2D = _create_body_at_world(
		side_name + "Foot", HUMAN_MASS.segment_mass("foot", 2),
		torso.to_global(ankle + PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, 0.05))),
		foot_shape, torso.global_rotation
	)
	foot.contact_monitor = true
	foot.max_contacts_reported = 6
	_feet.append({"side": side, "body": foot, "hip": hip, "upper": upper_leg, "lower": lower_leg})
	_make_pin_joint(torso, upper_leg, torso.to_global(hip), side_name + "HipJoint", 38.0, true, 2.1, 7.0, 4.0)
	_make_pin_joint(upper_leg, lower_leg, torso.to_global(knee), side_name + "KneeJoint", 78.0, true, 2.4, 7.0, 5.0)
	_make_pin_joint(lower_leg, foot, torso.to_global(ankle), side_name + "AnkleJoint", 28.0, true, 3.2, 5.0, 5.0)

static func _rectangle_inertia_kg_m2(mass_kg: float, size_m: Vector2) -> float:
	return mass_kg * (size_m.x * size_m.x + size_m.y * size_m.y) / 12.0

static func calculate_equipped_torso_mass_properties() -> Dictionary:
	var base_torso_mass: float = HUMAN_MASS.segment_mass("torso")
	var total_mass: float = base_torso_mass + EVA_B_TOTAL_MASS_KG
	var center_of_mass_m: Vector2 = BACKPACK_OFFSET_M * (EVA_B_BACKPACK_MASS_KG / total_mass)
	var inertia_about_origin: float = (
		_rectangle_inertia_kg_m2(base_torso_mass, TORSO_SIZE_M)
		+ _rectangle_inertia_kg_m2(EVA_B_GARMENT_MASS_KG, SUIT_SIZE_M)
		+ _rectangle_inertia_kg_m2(EVA_B_BACKPACK_MASS_KG, BACKPACK_SIZE_M)
		+ EVA_B_BACKPACK_MASS_KG * BACKPACK_OFFSET_M.length_squared()
	)
	var inertia_about_com: float = inertia_about_origin - total_mass * center_of_mass_m.length_squared()
	return {
		"mass_kg": total_mass,
		"equipment_mass_kg": EVA_B_TOTAL_MASS_KG,
		"center_of_mass_m": center_of_mass_m,
		"inertia_kg_m2": maxf(inertia_about_com, 0.0)
	}

func _create_equipment() -> void:
	# Equipment is a property of the torso rigid body, not two new dynamic
	# bodies connected by stiff PinJoint2D constraints.
	var suit_shape: RectangleShape2D = RectangleShape2D.new()
	suit_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(SUIT_SIZE_M)
	var suit_collision: CollisionShape2D = CollisionShape2D.new()
	suit_collision.name = "EVASuitCollision"
	suit_collision.shape = suit_shape
	torso.add_child(suit_collision)
	_equipment_shapes.append(suit_collision)

	var backpack_shape: RectangleShape2D = RectangleShape2D.new()
	backpack_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(BACKPACK_SIZE_M)
	var backpack_collision: CollisionShape2D = CollisionShape2D.new()
	backpack_collision.name = "BackpackCollision"
	backpack_collision.shape = backpack_shape
	backpack_collision.position = PHYSICS_UNITS.vector_meters_to_pixels(BACKPACK_OFFSET_M)
	torso.add_child(backpack_collision)
	_equipment_shapes.append(backpack_collision)

	var properties: Dictionary = calculate_equipped_torso_mass_properties()
	torso.mass = float(properties["mass_kg"])
	torso.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	torso.center_of_mass = PHYSICS_UNITS.vector_meters_to_pixels(properties["center_of_mass_m"])
	torso.inertia = PHYSICS_UNITS.kg_m2_to_engine_inertia(float(properties["inertia_kg_m2"]))
	torso.sleeping = false

func _remove_equipment() -> void:
	for shape in _equipment_shapes:
		if is_instance_valid(shape):
			shape.queue_free()
	_equipment_shapes.clear()
	if is_instance_valid(torso):
		torso.mass = HUMAN_MASS.segment_mass("torso")
		torso.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_AUTO
		torso.center_of_mass = Vector2.ZERO
		torso.inertia = 0.0
		torso.sleeping = false

func get_base_human_mass_kg() -> float:
	return HUMAN_MASS.total_profile_mass()

func get_equipment_mass_kg() -> float:
	return EVA_B_TOTAL_MASS_KG if suit_equipped else 0.0

func get_total_mass_kg() -> float:
	return get_base_human_mass_kg() + get_equipment_mass_kg()

func get_equipment_collision_shape_count() -> int:
	return _equipment_shapes.size()

func get_equipment_center_of_mass_m() -> Vector2:
	if not suit_equipped or not is_instance_valid(torso):
		return Vector2.ZERO
	return PHYSICS_UNITS.vector_pixels_to_meters(torso.center_of_mass)

static func kick_torque_for_charge_014b(charge_seconds: float) -> float:
	var charge: float = clampf(charge_seconds, KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS)
	var ratio: float = inverse_lerp(KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS, charge)
	return lerpf(KICK_014B_MIN_TORQUE_NM, KICK_014B_MAX_TORQUE_NM, ratio)

static func kick_hip_relative_target_014b(push_direction: Vector2, torso_rotation: float) -> float:
	if push_direction.length_squared() < 0.0001:
		return 0.0
	var desired_world_angle: float = push_direction.angle() - PI * 0.5
	var desired_relative_angle: float = wrapf(desired_world_angle - torso_rotation, -PI, PI)
	var hip_limit: float = deg_to_rad(KICK_014B_HIP_LIMIT_DEGREES)
	return clampf(desired_relative_angle, -hip_limit, hip_limit)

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
	var torque_nm: float = kick_torque_for_charge_014b(charge)
	var duration: float = lerpf(KICK_014B_MIN_DURATION_S, KICK_014B_MAX_DURATION_S, charge_ratio)
	var hip_target: float = kick_hip_relative_target_014b(push_into_surface, torso.global_rotation)
	_kick_active_data = {
		"upper": _kick_preview["upper"],
		"lower": _kick_preview["lower"],
		"hip_relative_target": hip_target,
		"knee_relative_target": 0.0,
		"torque_nm": torque_nm,
		"remaining": duration
	}
	_kick_visual_time = duration
	_kick_visual_duration = duration
	_kick_visual_scale = 1.0

func _drive_kick_extension(delta: float) -> void:
	if _kick_active_data.is_empty():
		return
	if muscle_tone <= 0.0:
		_kick_active_data.clear()
		return
	var upper: RigidBody2D = _kick_active_data["upper"]
	var lower: RigidBody2D = _kick_active_data["lower"]
	var hip_target: float = float(_kick_active_data["hip_relative_target"])
	var knee_target: float = float(_kick_active_data["knee_relative_target"])
	var torque_nm: float = float(_kick_active_data["torque_nm"]) / maxf(joint_stiffness_multiplier, 0.25)
	# The hip points the thigh toward the contact normal within its joint limit;
	# the knee is driven to 0 rad (straight). Both joints receive actual torque.
	_apply_relative_motor(torso, upper, hip_target, 8.0, 0.82, 18.0, torque_nm * muscle_tone)
	_apply_relative_motor(upper, lower, knee_target, 8.5, 0.82, 20.0, torque_nm * 0.85 * muscle_tone)
	_kick_active_data["remaining"] = float(_kick_active_data["remaining"]) - delta
	if float(_kick_active_data["remaining"]) <= 0.0:
		_kick_active_data.clear()

static func get_leg_render_order() -> PackedStringArray:
	return PackedStringArray([
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
		"RightUpperLeg", "RightLowerLeg", "RightFoot"
	])

func _draw() -> void:
	if not is_instance_valid(torso):
		return
	_draw_equipment()

	# Arms are drawn first. Each leg is then drawn as a complete layer: every
	# left-leg element precedes every right-leg element, including the feet.
	for segment_data in _limb_segments:
		var arm_body: RigidBody2D = segment_data["body"]
		if arm_body.name.contains("Arm"):
			_draw_limb_segment(segment_data)
	_draw_leg_side("Left", -1.0)
	_draw_leg_side("Right", 1.0)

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

func _draw_limb_segment(segment_data: Dictionary) -> void:
	var body: RigidBody2D = segment_data["body"]
	var length_px: float = float(segment_data["length"])
	var visual_scale: float = float(segment_data["visual_scale"])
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

func _draw_leg_side(side_name: String, side: float) -> void:
	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		if body.name == side_name + "UpperLeg" or body.name == side_name + "LowerLeg":
			_draw_limb_segment(segment_data)
	for foot_data in _feet:
		if is_equal_approx(float(foot_data["side"]), side):
			var foot: RigidBody2D = foot_data["body"]
			draw_set_transform(to_local(foot.global_position), foot.global_rotation - global_rotation, Vector2.ONE)
			draw_rect(Rect2(-12.0, -5.0, 24.0, 10.0), COLOR_OUTLINE, true)
			draw_rect(Rect2(-10.0, -3.5, 20.0, 7.0), COLOR_SUIT_SHADE, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_equipment() -> void:
	if not suit_equipped:
		return
	var backpack_position: Vector2 = torso.to_global(PHYSICS_UNITS.vector_meters_to_pixels(BACKPACK_OFFSET_M))
	draw_set_transform(to_local(backpack_position), torso.global_rotation - global_rotation, Vector2.ONE)
	draw_rect(Rect2(-22.0, -27.0, 44.0, 54.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-19.0, -24.0, 38.0, 48.0), Color("87979a"), true)
	draw_rect(Rect2(-14.0, -17.0, 28.0, 14.0), Color("596b72"), true)
	draw_rect(Rect2(-17.0, 9.0, 34.0, 5.0), Color("aeb9b5"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_suit_overlay() -> void:
	if not suit_equipped:
		return
	draw_set_transform(to_local(torso.global_position), torso.global_rotation - global_rotation, Vector2.ONE)
	draw_rect(Rect2(-24.0, -32.0, 48.0, 64.0), COLOR_OUTLINE, true)
	draw_rect(Rect2(-21.0, -29.0, 42.0, 58.0), COLOR_SUIT, true)
	draw_rect(Rect2(-18.0, -5.0, 36.0, 14.0), COLOR_SUIT_SHADE, true)
	draw_rect(Rect2(-8.0, -25.0, 16.0, 9.0), Color("b4c8c2"), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
