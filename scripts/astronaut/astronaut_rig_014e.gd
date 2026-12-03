extends "res://scripts/astronaut/astronaut_rig_014d.gd"

## 0.1.4e corrective anatomy refactor:
## - continuity-based, near-full-range arm IK and physically unlimited elbows;
## - complete upper-arm/forearm rendering;
## - a compact, flexed neutral leg pose within both mirrored hip limits.
## Grip/latch semantics remain inherited from 0.1.4d; capture polling is extended
## by hand_body_014e.gd to verify sensor overlap directly against physics space.

const ARM_IK_014E: Script = preload("res://scripts/astronaut/arm_ik_solver_014e.gd")
const HAND_BODY_014E: Script = preload("res://scripts/astronaut/hand_body_014e.gd")

const ARM_IK_MIN_FLEXION_DEGREES_014E: float = 1.0
const ARM_IK_MAX_FLEXION_DEGREES_014E: float = 179.0
const ARM_PREFERRED_BEND_DOWNWARD_014E: float = 0.35
const LEG_KNEE_LIMIT_DEGREES_014E: float = 110.0

func _ready() -> void:
	super._ready()
	for arm_data in _arm_controls:
		# Preserve the actual build-pose elbow side as the first continuity seed.
		arm_data["last_elbow_local"] = arm_data["elbow"]

func get_arm_rest_anchors_m_014e(side: float) -> Dictionary:
	var safe_side: float = -1.0 if side < 0.0 else 1.0
	# Shift the arm chain slightly outward and down while preserving the 0.1.4d
	# upper-arm and forearm lengths. This gives the elbow more helmet clearance
	# during overhead reaches without widening the torso or changing body mass.
	return {
		"shoulder": Vector2(0.20 * safe_side, -0.10),
		"elbow": Vector2(0.31 * safe_side, 0.07),
		"wrist": Vector2(0.21 * safe_side, 0.32)
	}

func _create_hand(hand_name: String, local_position: Vector2, rest_offset: Vector2) -> RigidBody2D:
	var hand: RigidBody2D = HAND_BODY_014E.new() as RigidBody2D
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

func _build_arm(side: float, side_name: String, hand_color: Color) -> void:
	var anchors_m: Dictionary = get_arm_rest_anchors_m_014e(side)
	var shoulder: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(anchors_m["shoulder"])
	var elbow: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(anchors_m["elbow"])
	var wrist: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(anchors_m["wrist"])

	var upper_arm: RigidBody2D = _create_segment(
		side_name + "UpperArm", shoulder, elbow,
		HUMAN_MASS.segment_mass("upper_arm", 2),
		PHYSICS_UNITS.meters_to_pixels(0.05), hand_color
	)
	var forearm: RigidBody2D = _create_segment(
		side_name + "Forearm", elbow, wrist,
		HUMAN_MASS.segment_mass("forearm", 2),
		PHYSICS_UNITS.meters_to_pixels(0.045), hand_color
	)
	var hand: RigidBody2D = _create_hand(side_name + "Hand", wrist, wrist)
	var shoulder_joint: PinJoint2D = _make_pin_joint(
		torso, upper_arm, torso.to_global(shoulder), side_name + "ShoulderJoint", 155.0
	)
	# The elbow is a freely rotating hinge. Do not apply a PinJoint2D angular
	# stop here: the pose controller selects a useful IK solution, but it must
	# never mechanically prevent the elbow from rotating through a full turn.
	var elbow_joint: PinJoint2D = _make_pin_joint(
		upper_arm, forearm, torso.to_global(elbow), side_name + "ElbowJoint", 0.0
	)
	elbow_joint.angular_limit_enabled = false
	_make_pin_joint(
		forearm, hand, torso.to_global(wrist), side_name + "WristJoint",
		82.0, true, 2.6, 3.0, 5.0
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
	var pose_m: Dictionary = get_leg_rest_pose_m_014e(side)
	var hip: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(pose_m["hip"])
	var knee: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(pose_m["knee"])
	var ankle: Vector2 = PHYSICS_UNITS.vector_meters_to_pixels(pose_m["ankle"])

	var upper_leg: RigidBody2D = _create_segment(
		side_name + "UpperLeg", hip, knee,
		HUMAN_MASS.segment_mass("thigh", 2),
		PHYSICS_UNITS.meters_to_pixels(0.065), COLOR_SUIT_SHADE
	)
	var lower_leg: RigidBody2D = _create_segment(
		side_name + "LowerLeg", knee, ankle,
		HUMAN_MASS.segment_mass("shank", 2),
		PHYSICS_UNITS.meters_to_pixels(0.055), COLOR_SUIT_SHADE
	)
	var foot_shape := RectangleShape2D.new()
	foot_shape.size = PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.24, 0.10))
	var foot: RigidBody2D = _create_body_at_world(
		side_name + "Foot", HUMAN_MASS.segment_mass("foot", 2),
		torso.to_global(ankle + PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.0, 0.05))),
		foot_shape, torso.global_rotation
	)
	foot.contact_monitor = true
	foot.max_contacts_reported = 6
	_feet.append({
		"side": side,
		"body": foot,
		"hip": hip,
		"upper": upper_leg,
		"lower": lower_leg
	})

	_make_pin_joint(
		torso, upper_leg, torso.to_global(hip), side_name + "HipJoint",
		38.0, true, 2.1, 7.0, 4.0
	)
	_make_pin_joint(
		upper_leg, lower_leg, torso.to_global(knee), side_name + "KneeJoint",
		LEG_KNEE_LIMIT_DEGREES_014E, true, 2.4, 7.0, 5.0
	)
	_make_pin_joint(
		lower_leg, foot, torso.to_global(ankle), side_name + "AnkleJoint",
		35.0, true, 3.2, 5.0, 5.0
	)

func get_leg_rest_pose_m_014e(side: float) -> Dictionary:
	var safe_side: float = -1.0 if side < 0.0 else 1.0
	# Preserve the 0.1.4d thigh/shank lengths while keeping the neutral
	# thigh inside the existing +/-38 degree hip limit on BOTH sides. Most of
	# the visible flexion is moved into the knee rather than forcing the left
	# thigh against its hip stop.
	return {
		"hip": Vector2(0.09 * safe_side, 0.26),
		"knee": Vector2(0.2717228 * safe_side, 0.5878366),
		"ankle": Vector2(0.0767228 * safe_side, 1.0078366)
	}

## Called dynamically by the inherited 0.1.4c physics loop. There is one
## authoritative motor command per arm joint; no second rest-pose servo is
## layered on top of the IK controller.
func _drive_arm_014c(arm_data: Dictionary, target_world: Vector2, hand: RigidBody2D) -> void:
	if muscle_tone <= 0.0 or not is_instance_valid(torso):
		return

	var shoulder_world: Vector2 = torso.to_global(arm_data["shoulder"])
	var side: float = float(arm_data["side"])
	var previous_elbow_local: Vector2 = arm_data.get("last_elbow_local", arm_data["elbow"])
	var previous_elbow_world: Vector2 = torso.to_global(previous_elbow_local)
	var preferred_bend_local := Vector2(side, ARM_PREFERRED_BEND_DOWNWARD_014E)
	var preferred_bend_world: Vector2 = preferred_bend_local.rotated(torso.global_rotation)
	var fallback_bend_sign: float = -signf(float(arm_data["rest_elbow_angle"]))
	if is_zero_approx(fallback_bend_sign):
		fallback_bend_sign = -side

	var solution: Dictionary = ARM_IK_014E.solve(
		shoulder_world,
		target_world,
		float(arm_data["upper_length"]),
		float(arm_data["lower_length"]),
		previous_elbow_world,
		preferred_bend_world,
		fallback_bend_sign,
		ARM_IK_MIN_FLEXION_DEGREES_014E,
		ARM_IK_MAX_FLEXION_DEGREES_014E
	)
	if solution.is_empty():
		return
	arm_data["last_elbow_local"] = torso.to_local(solution["elbow"])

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

	_apply_relative_motor(
		torso, upper, float(solution["upper_angle"]) - torso.global_rotation,
		response_hz, ARM_DAMPING_RATIO_014C, maximum_speed, shoulder_torque
	)
	_apply_relative_motor(
		upper, lower,
		wrapf(float(solution["lower_angle"]) - float(solution["upper_angle"]), -PI, PI),
		response_hz * 1.05, ARM_DAMPING_RATIO_014C, maximum_speed * 1.1, elbow_torque
	)

func get_rendered_forearm_names_014e() -> PackedStringArray:
	var names := PackedStringArray()
	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		if body.name == "LeftForearm" or body.name == "RightForearm":
			names.append(body.name)
	return names

func get_rendered_arm_segment_names_014e() -> PackedStringArray:
	var names := PackedStringArray()
	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		if _is_arm_visual_segment_014e(body.name):
			names.append(body.name)
	return names

static func _is_arm_visual_segment_014e(segment_name: String) -> bool:
	return (
		segment_name == "LeftUpperArm"
		or segment_name == "LeftForearm"
		or segment_name == "RightUpperArm"
		or segment_name == "RightForearm"
	)

func _draw() -> void:
	if not is_instance_valid(torso):
		return
	_draw_equipment()

	# Draw the complete arm chains before the torso/head so those body parts
	# naturally occlude any arm section reaching behind the helmet.
	for segment_data in _limb_segments:
		var body: RigidBody2D = segment_data["body"]
		if _is_arm_visual_segment_014e(body.name):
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
		var is_braced: bool = bool(_kick_preview.get("is_braced", false))
		var is_aim_valid: bool = bool(_kick_preview.get("is_aim_valid", false))
		var feedback_color: Color = Color("59d58a") if is_aim_valid else (Color("e5b65c") if is_braced else Color("ef7777"))
		draw_line(to_local(foot_world), to_local(hip_world), Color("e5d28b"), 2.0, true)
		draw_line(to_local(hip_world), to_local(aim_world), feedback_color, 3.0, true)
		var preview_text: String = "READY - RELEASE CTRL" if is_aim_valid else ("AIM AWAY FROM WALL" if is_braced else "NO FOOT CONTACT")
		draw_string(
			ThemeDB.fallback_font,
			to_local(hip_world) + Vector2(0.0, -26.0),
			preview_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			13,
			feedback_color
		)
	elif _kick_feedback_time_014d > 0.0 and is_instance_valid(torso):
		var feedback_color: Color = Color("59d58a") if _kick_feedback_text_014d == "KICK FIRED" else Color("e5b65c")
		draw_string(
			ThemeDB.fallback_font,
			to_local(torso.global_position) + Vector2(0.0, -46.0),
			_kick_feedback_text_014d,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			14,
			feedback_color
		)
