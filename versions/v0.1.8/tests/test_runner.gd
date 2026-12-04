extends SceneTree

const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const JointServoScript = preload("res://scripts/physics/joint_servo_controller.gd")
const LegControllerScript = preload("res://scripts/astronaut/leg_controller.gd")
const ArmControllerScript = preload("res://scripts/astronaut/arm_controller.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_soft_limit_math()
	_test_mirrored_leg_ranges()
	_test_hand_target_filter()
	await _test_runtime_joint_configuration()
	await _test_concurrent_arm_leg_control()
	print("\nSALVAGE-EVA v0.1.8 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_soft_limit_math() -> void:
	var lower: float = deg_to_rad(-70.0)
	var upper: float = deg_to_rad(120.0)
	_check_close(
		"A request above the upper soft limit clamps to the upper limit",
		JointServoScript.clamp_angle_offset(deg_to_rad(150.0), lower, upper),
		upper
	)
	_check_close(
		"A request below the lower soft limit clamps to the lower limit",
		JointServoScript.clamp_angle_offset(deg_to_rad(-90.0), lower, upper),
		lower
	)
	_check_close(
		"Inverted bounds are normalized before clamping",
		JointServoScript.clamp_angle_offset(deg_to_rad(150.0), upper, lower),
		upper
	)
	_check("An in-range request is not marked saturated", not JointServoScript.is_target_saturated(deg_to_rad(20.0), deg_to_rad(20.0)))
	_check("A clipped request is marked saturated", JointServoScript.is_target_saturated(deg_to_rad(150.0), upper))
	_check_close(
		"A physical joint above its upper limit reports an inward correction",
		JointServoScript.calculate_limit_restoring_error(deg_to_rad(130.0), lower, upper),
		deg_to_rad(-10.0)
	)
	_check_close(
		"A physical joint below its lower limit reports an inward correction",
		JointServoScript.calculate_limit_restoring_error(deg_to_rad(-80.0), lower, upper),
		deg_to_rad(10.0)
	)
	_check_close(
		"A physical joint inside its limits reports no limit correction",
		JointServoScript.calculate_limit_restoring_error(0.0, lower, upper),
		0.0
	)
	var upper_error: float = JointServoScript.calculate_bounded_angle_error(upper, deg_to_rad(130.0), lower, upper)
	var lower_error: float = JointServoScript.calculate_bounded_angle_error(lower, deg_to_rad(-80.0), lower, upper)
	_check("The PD controller requests negative torque above the upper stop", JointServoScript.calculate_pd_request(upper_error, 0.0, 10.0, 0.0) < 0.0)
	_check("The PD controller requests positive torque below the lower stop", JointServoScript.calculate_pd_request(lower_error, 0.0, 10.0, 0.0) > 0.0)
	var upper_overrun_with_opposite_target: float = JointServoScript.calculate_bounded_angle_error(lower, deg_to_rad(130.0), lower, upper)
	var lower_overrun_with_opposite_target: float = JointServoScript.calculate_bounded_angle_error(upper, deg_to_rad(-80.0), lower, upper)
	_check_close("An upper overrun is corrected toward the upper boundary before tracking an opposite target", upper_overrun_with_opposite_target, deg_to_rad(-10.0))
	_check_close("A lower overrun is corrected toward the lower boundary before tracking an opposite target", lower_overrun_with_opposite_target, deg_to_rad(10.0))
	var in_range_crossing_error: float = JointServoScript.calculate_bounded_angle_error(lower, deg_to_rad(110.0), lower, upper)
	_check_close("An in-range joint takes the permitted path across the interval instead of wrapping through its forbidden side", in_range_crossing_error, deg_to_rad(-180.0))

func _test_mirrored_leg_ranges() -> void:
	var left_hip: Vector2 = LegControllerScript.get_joint_limit_degrees("left", "hip")
	var right_hip: Vector2 = LegControllerScript.get_joint_limit_degrees("right", "hip")
	var left_knee: Vector2 = LegControllerScript.get_joint_limit_degrees("left", "knee")
	var right_knee: Vector2 = LegControllerScript.get_joint_limit_degrees("right", "knee")
	var left_ankle: Vector2 = LegControllerScript.get_joint_limit_degrees("left", "ankle")
	var right_ankle: Vector2 = LegControllerScript.get_joint_limit_degrees("right", "ankle")
	_check("Hip range is narrowed to prevent near-sideways splay and headward folding", left_hip == right_hip and left_hip == Vector2(-45.0, 45.0))
	_check("Knee ranges are mirrored around the neutral pose", is_equal_approx(left_knee.x, -right_knee.y) and is_equal_approx(left_knee.y, -right_knee.x))
	_check("Ankle ranges are mirrored and bounded around the narrowed neutral pose", is_equal_approx(left_ankle.x, -right_ankle.y) and is_equal_approx(left_ankle.y, -right_ankle.x) and left_ankle == Vector2(-45.0, 45.0))
	_check("Left rest pose is configured for 17 degrees outward thigh angle", LegControllerScript.get_rest_relative_angles_degrees("left").x == -163.0)
	_check("Right rest pose mirrors the left thigh angle", LegControllerScript.get_rest_relative_angles_degrees("right").x == 163.0)
	for limits in [left_hip, right_hip, left_knee, right_knee, left_ankle, right_ankle]:
		_check("Every configured leg range includes the neutral/rest target", limits.x <= 0.0 and limits.y >= 0.0)
	var pivot: Vector2 = Vector2(120.0, 80.0)
	var mouse: Vector2 = Vector2(220.0, 30.0)
	var opposite: Vector2 = LegControllerScript.calculate_opposite_aim_target(mouse, pivot)
	_check("Leg aim target is reflected through the hip", opposite.is_equal_approx(Vector2(20.0, 130.0)))
	_check("Reflected target places the hip midway between foot target and mouse", (opposite + mouse) * 0.5 == pivot)
	var fallback_target: Vector2 = LegControllerScript.calculate_opposite_aim_target(pivot, pivot, Vector2.UP)
	_check("Mouse-at-hip uses a deterministic headward fallback", fallback_target == pivot + Vector2.DOWN * 100.0)

func _test_hand_target_filter() -> void:
	var alpha_60_hz: float = ArmControllerScript.calculate_cursor_filter_alpha(1.0 / 60.0, 0.025)
	var alpha_120_hz: float = ArmControllerScript.calculate_cursor_filter_alpha(1.0 / 120.0, 0.025)
	_check("Hand cursor filter has a bounded physics-step response", alpha_60_hz > 0.0 and alpha_60_hz < 1.0)
	_check("Hand cursor filter responds less per 120 Hz step", alpha_120_hz > 0.0 and alpha_120_hz < alpha_60_hz)
	_check("Zero filter time disables smoothing", is_equal_approx(ArmControllerScript.calculate_cursor_filter_alpha(1.0 / 60.0, 0.0), 1.0))

func _test_runtime_joint_configuration() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	await physics_frame
	await physics_frame

	var rig: Node = environment.get_node("AstronautRig")
	var router: Node = rig.get_node("TorsoHeadingInputController")
	_check("Both leg controllers initialize with the rig", router.call("get_leg_controller_count") == 2)

	for side_variant in ["left", "right"]:
		var side: String = String(side_variant)
		var leg_controller: Node = router.call("get_leg_controller", side) as Node
		_check("%s leg controller is available" % side.capitalize(), is_instance_valid(leg_controller))
		for joint_variant in ["hip", "knee", "ankle"]:
			var joint_name: String = String(joint_variant)
			var servo: Node = rig.call("get_servo", side + "_" + joint_name) as Node
			var expected: Vector2 = LegControllerScript.get_joint_limit_degrees(side, joint_name)
			var state: Dictionary = servo.call("get_debug_state")
			_check_close(
				"%s %s receives its configured minimum soft limit" % [side, joint_name],
				float(state["minimum_angle_offset_rad"]),
				deg_to_rad(expected.x)
			)
			_check_close(
				"%s %s receives its configured maximum soft limit" % [side, joint_name],
				float(state["maximum_angle_offset_rad"]),
				deg_to_rad(expected.y)
			)
			_check("%s %s neutral target starts unclipped" % [side, joint_name], not bool(state["target_clipped"]))
			_check("%s %s uses bounded soft-limit angle control" % [side, joint_name], bool(state["bounded_angle_control_enabled"]))
			var rest_angles: Vector3 = LegControllerScript.get_rest_relative_angles_degrees(side)
			var expected_rest_angle: float = rest_angles.x if joint_name == "hip" else (rest_angles.y if joint_name == "knee" else rest_angles.z)
			_check_close("%s %s servo uses the narrowed neutral reference" % [side, joint_name], float(servo.call("get_neutral_relative_angle")), deg_to_rad(expected_rest_angle))

			servo.call("set_target_angle_offset", deg_to_rad(expected.y + 10.0))
			var upper_state: Dictionary = servo.call("get_debug_state")
			_check("%s %s reports an upper target clamp" % [side, joint_name], bool(upper_state["target_clipped"]))
			_check_close(
				"%s %s accepts no target beyond its upper soft limit" % [side, joint_name],
				float(upper_state["target_angle_offset_rad"]),
				deg_to_rad(expected.y)
			)
			_check_close(
				"%s %s preserves the original requested target for diagnostics" % [side, joint_name],
				float(upper_state["requested_target_angle_offset_rad"]),
				deg_to_rad(expected.y + 10.0)
			)

			servo.call("set_target_angle_offset", deg_to_rad(expected.x - 10.0))
			var lower_state: Dictionary = servo.call("get_debug_state")
			_check("%s %s reports a lower target clamp" % [side, joint_name], bool(lower_state["target_clipped"]))
			_check_close(
				"%s %s accepts no target below its lower soft limit" % [side, joint_name],
				float(lower_state["target_angle_offset_rad"]),
				deg_to_rad(expected.x)
			)
			servo.call("set_target_angle_offset", 0.0)

	# A forward mouse target now maps to a backward foot target through each
	# hip. The narrow rest pose and soft ranges must still admit this useful aim.
	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	var head: RigidBody2D = rig.call("get_body", "head_neck") as RigidBody2D
	var head_forward: Vector2 = (head.global_position - torso.global_position).normalized()
	for side_variant in ["left", "right"]:
		var side: String = String(side_variant)
		var leg_controller: Node = router.call("get_leg_controller", side) as Node
		var mouse_forward: Vector2 = torso.global_position + head_forward * 250.0
		var forward_target: Vector2 = leg_controller.call("get_opposite_aim_target", mouse_forward)
		leg_controller.call("_update_leg_ik", forward_target)
		var forward_debug_state: Dictionary = leg_controller.call("get_debug_state")
		var forward_ik: Dictionary = forward_debug_state["ik"]
		_check("%s opposite-direction forward aim produces a valid IK solution" % side.capitalize(), bool(forward_ik.get("valid", false)))
		_check("%s ordinary opposite-direction aim remains inside the narrowed joint envelope" % side.capitalize(), not bool(forward_ik.get("limit_saturated", true)))

		var hip_world: Vector2 = Vector2(forward_ik.get("hip_world", torso.global_position))
		var close_target: Vector2 = hip_world + head_forward * 8.0
		leg_controller.call("_update_leg_ik", close_target)
		var close_debug_state: Dictionary = leg_controller.call("get_debug_state")
		var close_ik: Dictionary = close_debug_state["ik"]
		_check("%s over-constrained near target is reported as limited rather than silently accepted" % side.capitalize(), bool(close_ik.get("limit_saturated", false)))

	var shoulder: Node = rig.call("get_servo", "left_shoulder") as Node
	var shoulder_state: Dictionary = shoulder.call("get_debug_state")
	_check_close("Arm joint ranges remain unchanged by leg limit setup", float(shoulder_state["minimum_angle_offset_rad"]), deg_to_rad(-165.0))
	_check_close("Arm joint upper range remains unchanged by leg limit setup", float(shoulder_state["maximum_angle_offset_rad"]), deg_to_rad(165.0))
	_check("Arm servo retains its existing wrapped-angle controller", not bool(shoulder_state["bounded_angle_control_enabled"]))

	environment.queue_free()
	await process_frame

func _test_concurrent_arm_leg_control() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	await physics_frame

	var rig: Node = environment.get_node("AstronautRig")
	var router: Node = rig.get_node("TorsoHeadingInputController")
	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	var hand_input: Node = rig.get_node("HandInputController")
	hand_input.set_process(false)
	hand_input.set("_mouse_captured", true)
	hand_input.set("_virtual_cursor_world", torso.global_position + Vector2.UP * 250.0)
	rig.call("set_arm_reaching", "left", true)
	router.set("_ctrl_held", true)
	await physics_frame
	await physics_frame

	var shoulder: Node = rig.call("get_servo", "left_shoulder") as Node
	var elbow: Node = rig.call("get_servo", "left_elbow") as Node
	var wrist: Node = rig.call("get_servo", "left_wrist") as Node
	var left_leg: Node = router.call("get_leg_controller", "left") as Node
	var right_leg: Node = router.call("get_leg_controller", "right") as Node
	var left_leg_state: Dictionary = left_leg.call("get_debug_state")
	var right_leg_state: Dictionary = right_leg.call("get_debug_state")
	_check("Arm reaches while both leg controllers independently enter active aim states", String(shoulder.call("get_debug_state")["control_mode"]) == "ACTIVE" and String(left_leg_state["state"]) in ["ALIGN", "PROBE"] and String(right_leg_state["state"]) in ["ALIGN", "PROBE"])
	_check("All three active arm servos retain their own ACTIVE mode", String(shoulder.call("get_debug_state")["control_mode"]) == "ACTIVE" and String(elbow.call("get_debug_state")["control_mode"]) == "ACTIVE" and String(wrist.call("get_debug_state")["control_mode"]) == "ACTIVE")
	var all_leg_servos_active: bool = true
	for side_variant in ["left", "right"]:
		for joint_variant in ["hip", "knee", "ankle"]:
			var servo: Node = rig.call("get_servo", String(side_variant) + "_" + String(joint_variant)) as Node
			all_leg_servos_active = all_leg_servos_active and String(servo.call("get_debug_state")["control_mode"]) == "ACTIVE"
	_check("All six leg servos remain active during an independent arm reach", all_leg_servos_active)
	var stabilizer: Node = rig.get_node("TorsoStabilizer")
	_check("The torso stabilizer remains configured alongside simultaneous limb control", bool(stabilizer.call("get_debug_state")["configured"]))

	rig.call("set_arm_reaching", "left", false)
	router.set("_ctrl_held", false)
	for _frame in range(35):
		await physics_frame
	hand_input.set("_mouse_captured", false)
	hand_input.set_process(true)
	environment.queue_free()
	await process_frame

func _check(label: String, condition: bool) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _check_close(label: String, actual: float, expected: float, tolerance: float = 0.0001) -> void:
	_check(label, absf(actual - expected) <= tolerance)
