extends SceneTree

const RigScene: PackedScene = preload("res://scenes/astronaut/astronaut_rig.tscn")
const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const ArmIK = preload("res://scripts/astronaut/arm_ik_solver.gd")
const Units = preload("res://scripts/physics/physics_units.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_arc_clamping()
	_test_two_bone_solver()
	await _test_arm_rig_integration()
	await _test_environment_input_hint()
	print("\nSALVAGE-EVA v0.1.3 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_arc_clamping() -> void:
	var overhead: Vector2 = ArmIK.clamp_direction_to_arc(Vector2.UP, Vector2.LEFT, 200.0)
	_check("Left arm 200-degree arc includes overhead", overhead.dot(Vector2.UP) > 0.999)
	var below: Vector2 = ArmIK.clamp_direction_to_arc(Vector2.DOWN, Vector2.LEFT, 200.0)
	_check("Left arm 200-degree arc includes lower-side reach", below.dot(Vector2.DOWN) > 0.999)
	var excluded: Vector2 = ArmIK.clamp_direction_to_arc(Vector2.RIGHT, Vector2.LEFT, 200.0)
	var excluded_offset: float = absf(wrapf(Vector2.LEFT.angle_to(excluded), -PI, PI))
	_check_close("Out-of-sector aim is clamped to 100-degree arc boundary", rad_to_deg(excluded_offset), 100.0, 0.01)
	var right_overhead: Vector2 = ArmIK.clamp_direction_to_arc(Vector2.UP, Vector2.RIGHT, 200.0)
	_check("Right arm 200-degree arc includes overhead", right_overhead.dot(Vector2.UP) > 0.999)

func _test_two_bone_solver() -> void:
	var shoulder: Vector2 = Vector2(100.0, 100.0)
	var target: Vector2 = Vector2(62.0, 84.0)
	var result: Dictionary = ArmIK.solve_two_bone(
		shoulder,
		target,
		30.0,
		27.0,
		Vector2.LEFT,
		shoulder + Vector2(-25.0, 0.0),
		true
	)
	_check("IK returns a valid solution for a reachable target", bool(result.get("valid", false)))
	if bool(result.get("valid", false)):
		var elbow: Vector2 = result["elbow_position"]
		var wrist: Vector2 = result["wrist_position"]
		_check_close("IK upper-arm length is preserved", shoulder.distance_to(elbow), 30.0, 0.01)
		_check_close("IK forearm length is preserved", elbow.distance_to(wrist), 27.0, 0.01)
		_check("IK selects the elbow solution closest to the previous physical pose", elbow.distance_to(shoulder + Vector2(-25.0, 0.0)) < elbow.distance_to(shoulder + Vector2(25.0, 0.0)))

	var right_result: Dictionary = ArmIK.solve_two_bone(
		shoulder,
		shoulder + Vector2(38.0, -16.0),
		30.0,
		27.0,
		Vector2.RIGHT,
		shoulder + Vector2(25.0, 0.0),
		true
	)
	_check("Mirrored right-arm IK returns a valid solution", bool(right_result.get("valid", false)))
	if bool(right_result.get("valid", false)):
		var right_elbow: Vector2 = right_result["elbow_position"]
		_check("Mirrored right-arm solution preserves its previous elbow side", right_elbow.distance_to(shoulder + Vector2(25.0, 0.0)) < right_elbow.distance_to(shoulder + Vector2(-25.0, 0.0)))

	var unreachable: Dictionary = ArmIK.solve_two_bone(
		shoulder,
		shoulder + Vector2(1000.0, 0.0),
		30.0,
		27.0,
		Vector2.LEFT,
		shoulder + Vector2(-25.0, 0.0),
		true
	)
	_check("IK returns a valid bounded solution for unreachable target", bool(unreachable.get("valid", false)))
	if bool(unreachable.get("valid", false)):
		_check_close("Unreachable wrist target clamps below total link length", float(unreachable["reachable_distance"]), 56.5, 0.01)
		_check("IK reports nonzero reach error for unreachable target", float(unreachable["reach_error"]) > 900.0)

	var invalid_lengths: Dictionary = ArmIK.solve_two_bone(
		shoulder,
		target,
		0.0,
		27.0,
		Vector2.LEFT,
		Vector2.ZERO,
		false
	)
	_check("IK rejects zero-length bones", not bool(invalid_lengths.get("valid", true)))

	_test_full_reach_arc_continuity("left")
	_test_full_reach_arc_continuity("right")
	_test_head_target_projection()

func _test_head_target_projection() -> void:
	var scale_factor: float = 1.75 / 1.27
	var shoulder: Vector2 = Vector2(-17.0, -13.0) * scale_factor
	var previous_elbow: Vector2 = Vector2(-38.0, -7.0) * scale_factor
	var head_center: Vector2 = Vector2(0.0, -37.5) * scale_factor
	var preferred_direction: Vector2 = Vector2.LEFT
	var result: Dictionary = ArmIK.solve_grip_target_clear_of_head(
		shoulder,
		head_center,
		preferred_direction,
		Vector2(21.0, 6.0).length() * scale_factor,
		Vector2(6.0, 19.0).length() * scale_factor,
		Vector2(12.0, 5.0).length() * scale_factor,
		preferred_direction,
		previous_elbow,
		true,
		0.0,
		head_center,
		13.5 * scale_factor,
		7.5 * scale_factor,
		6.5 * scale_factor,
		5.5 * scale_factor,
		0.25,
		60.0
	)
	_check("A cursor target inside the helmet is projected outward", bool(result.get("head_target_projected", false)))
	_check("Projected head target has a valid arm solution", bool(result.get("valid", false)))
	_check("Projected head target clears visible segment geometry", float(result.get("head_clearance_px", -1.0)) >= 0.25 and not bool(result.get("head_clearance_unresolved", true)))

func _test_full_reach_arc_continuity(side: String) -> void:
	# Sweep the complete 200-degree sector using the same collision-aware grip
	# solver as the runtime controller. Radii cover near, normal and maximum reach.
	_test_full_reach_arc_at_radius(side, 60.0)
	_test_full_reach_arc_at_radius(side, 74.5)

func _test_full_reach_arc_at_radius(side: String, cursor_radius: float) -> void:
	var scale_factor: float = 1.75 / 1.27
	var is_left: bool = side == "left"
	var shoulder: Vector2 = Vector2(-17.0 if is_left else 17.0, -13.0) * scale_factor
	var resting_elbow: Vector2 = Vector2(-38.0 if is_left else 38.0, -7.0) * scale_factor
	var upper_length: float = Vector2(21.0, 6.0).length() * scale_factor
	var forearm_length: float = Vector2(6.0, 19.0).length() * scale_factor
	var hand_length: float = Vector2(12.0, 5.0).length() * scale_factor
	var head_center: Vector2 = Vector2(0.0, -37.5) * scale_factor
	# Radii are the visible Polygon2D radii, not the smaller collision radii.
	var head_radius: float = 13.5 * scale_factor
	var upper_radius: float = 7.5 * scale_factor
	var forearm_radius: float = 6.5 * scale_factor
	var hand_radius: float = 5.5 * scale_factor
	var preferred_bend: Vector2 = Vector2.LEFT if is_left else Vector2.RIGHT
	var previous_elbow: Vector2 = resting_elbow
	var previous_hand_offset: float = 0.0
	var maximum_elbow_step: float = 0.0
	var maximum_hand_offset_step: float = 0.0
	var maximum_hand_offset: float = 0.0
	var minimum_head_clearance: float = INF
	var maximum_cursor_error: float = 0.0

	for index in range(201):
		var angle_degrees: float
		if is_left:
			angle_degrees = -80.0 - float(index)
		else:
			angle_degrees = -100.0 + float(index)
		var direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(angle_degrees))
		var requested_grip: Vector2 = shoulder + direction * cursor_radius
		var solved: Dictionary = ArmIK.solve_grip_target_clear_of_head(
			shoulder,
			requested_grip,
			direction,
			upper_length,
			forearm_length,
			hand_length,
			preferred_bend,
			previous_elbow,
			true,
			previous_hand_offset,
			head_center,
			head_radius,
			upper_radius,
			forearm_radius,
			hand_radius,
			0.25,
			60.0
		)
		if not bool(solved.get("valid", false)):
			_check("%s arm has a valid head-clear IK solution at %.1f px" % [side, cursor_radius], false)
			return
		if bool(solved.get("head_clearance_unresolved", true)):
			_check("%s arm resolves head clearance at %.1f px" % [side, cursor_radius], false)
			return

		var elbow: Vector2 = Vector2(solved["elbow_position"])
		var hand_offset: float = float(solved["hand_orientation_offset_degrees"])
		var clearance: float = float(solved["head_clearance_px"])
		var cursor_error: float = Vector2(solved["grip_position"]).distance_to(requested_grip)
		if index > 0:
			maximum_elbow_step = maxf(maximum_elbow_step, previous_elbow.distance_to(elbow))
			maximum_hand_offset_step = maxf(maximum_hand_offset_step, absf(hand_offset - rad_to_deg(previous_hand_offset)))
		maximum_hand_offset = maxf(maximum_hand_offset, absf(hand_offset))
		minimum_head_clearance = minf(minimum_head_clearance, clearance)
		maximum_cursor_error = maxf(maximum_cursor_error, cursor_error)
		previous_elbow = elbow
		previous_hand_offset = float(solved["hand_orientation_offset_rad"])

	var prefix: String = "%s arm %.1f px" % [side, cursor_radius]
	_check("%s maintains continuous elbow branch through 200-degree arc" % prefix, maximum_elbow_step < 3.0)
	_check("%s clears full visible helmet and arm envelopes" % prefix, minimum_head_clearance >= 0.25)
	_check("%s hand orientation adjustment is bounded" % prefix, maximum_hand_offset <= 60.0)
	_check("%s hand orientation adjustment changes smoothly" % prefix, maximum_hand_offset_step <= 10.01)
	var allowed_cursor_error: float = 12.0 if cursor_radius > 70.0 else 1.0
	_check("%s grip target remains within the expected reachable envelope" % prefix, maximum_cursor_error < allowed_cursor_error)

func _test_arm_rig_integration() -> void:
	var rig: Node2D = RigScene.instantiate() as Node2D
	root.add_child(rig)
	await process_frame
	await physics_frame

	_check("Articulated rig creates two independent arm controllers", int(rig.call("get_arm_controller_count")) == 2)
	var left_controller: Node = rig.call("get_arm_controller", "left") as Node
	var right_controller: Node = rig.call("get_arm_controller", "right") as Node
	_check("Left arm controller exists", is_instance_valid(left_controller))
	_check("Right arm controller exists", is_instance_valid(right_controller))
	if not is_instance_valid(left_controller) or not is_instance_valid(right_controller):
		rig.queue_free()
		await process_frame
		return

	var left_lengths: Dictionary = rig.call("get_arm_link_lengths_px", "left")
	_check_close("Upper-arm geometry matches approximately 0.30 m", Units.pixels_to_meters(float(left_lengths["upper_arm"])), 0.30, 0.003)
	_check_close("Forearm geometry matches approximately 0.275 m", Units.pixels_to_meters(float(left_lengths["forearm"])), 0.275, 0.003)
	_check_close("Hand grip-point offset matches approximately 0.18 m", Units.pixels_to_meters(float(left_lengths["hand"])), 0.18, 0.003)
	_check_close("Default arm reach arc is 200 degrees", float(left_controller.get("reach_arc_degrees")), 200.0)

	var left_state: Dictionary = left_controller.call("get_debug_state")
	var right_state: Dictionary = right_controller.call("get_debug_state")
	var left_shoulder: Vector2 = left_state["shoulder_world"]
	var right_shoulder: Vector2 = right_state["shoulder_world"]
	rig.call("set_arm_reaching", "left", true)
	rig.call("set_arm_target_world", "left", left_shoulder + Vector2(-45.0, -15.0))
	await physics_frame
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("Left mouse-hand state can activate independently", bool(left_state["reaching"]) and not bool(right_state["reaching"]))
	_check("Left IK produces elbow and wrist targets", left_state.has("elbow_position") and left_state.has("wrist_position"))
	_check("Left arm reports finite actual and desired elbow coordinates", left_state.has("actual_elbow_world") and Vector2(left_state["actual_elbow_world"]).is_finite() and Vector2(left_state["elbow_position"]).is_finite())
	_check("Left IK grip target remains near a reachable cursor point", float(left_state.get("requested_grip_error_px", 9999.0)) < 0.1)

	# Top sector boundary requires a modest wrist orientation change to route
	# the visible forearm around the helmet while preserving the grip point.
	var top_left_direction: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(-80.0))
	rig.call("set_arm_target_world", "left", left_shoulder + top_left_direction * 60.0)
	await physics_frame
	left_state = left_controller.call("get_debug_state")
	_check("Overhead edge produces a head-clear target chain", float(left_state.get("head_clearance_px", -1.0)) >= 0.25)
	_check("Overhead edge keeps the hand grip point at the cursor", float(left_state.get("requested_grip_error_px", 9999.0)) < 0.1)
	_check("Overhead edge uses bounded wrist orientation compensation", absf(float(left_state.get("hand_orientation_offset_degrees", 9999.0))) <= 60.0)

	var left_shoulder_servo: Node = rig.call("get_servo", "left_shoulder") as Node
	_check("Arm target controller runs before the joint servo", int(left_controller.get("process_physics_priority")) < int(left_shoulder_servo.get("process_physics_priority")))
	var left_servo_state: Dictionary = left_shoulder_servo.call("get_debug_state")
	_check("Left shoulder servo receives an IK target", absf(float(left_servo_state["target_angle_offset_rad"])) > deg_to_rad(1.0))
	_check_close("Shoulder actuator reference rate is configured", float(left_servo_state["maximum_target_angular_velocity_rad_s"]), 4.0)
	var left_elbow_servo: Node = rig.call("get_servo", "left_elbow") as Node
	var left_wrist_servo: Node = rig.call("get_servo", "left_wrist") as Node
	var left_elbow_servo_state: Dictionary = left_elbow_servo.call("get_debug_state")
	var left_wrist_servo_state: Dictionary = left_wrist_servo.call("get_debug_state")
	_check_close("Elbow actuator reference rate is configured", float(left_elbow_servo_state["maximum_target_angular_velocity_rad_s"]), 5.5)
	_check_close("Wrist actuator reference rate is configured", float(left_wrist_servo_state["maximum_target_angular_velocity_rad_s"]), 7.0)

	rig.call("set_arm_reaching", "right", true)
	rig.call("set_arm_target_world", "right", right_shoulder + Vector2(45.0, -15.0))
	await physics_frame
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("Both hands can reach simultaneously", bool(left_state["reaching"]) and bool(right_state["reaching"]))
	_check("Right IK produces independent targets", right_state.has("elbow_position") and right_state.has("wrist_position"))
	_check("Right arm reports finite actual elbow coordinates", right_state.has("actual_elbow_world") and Vector2(right_state["actual_elbow_world"]).is_finite())

	var forearm: RigidBody2D = rig.call("get_body", "left_forearm") as RigidBody2D
	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	_check("Forearm visual renders above torso for consistent visibility", int(forearm.get_node("Visual").z_index) > int(torso.get_node("Visual").z_index))

	rig.call("set_arm_reaching", "left", false)
	left_servo_state = left_shoulder_servo.call("get_debug_state")
	_check_close("Releasing left hand requests the neutral shoulder target", float(left_servo_state["target_angle_offset_rad"]), 0.0)
	_check("Shoulder reference does not snap instantly to rest", absf(float(left_servo_state["commanded_target_angle_offset_rad"])) > deg_to_rad(0.1))
	right_state = right_controller.call("get_debug_state")
	_check("Releasing one hand does not release the other", bool(right_state["reaching"]))
	rig.call("set_arm_reaching", "right", false)

	# Exercise the actual mouse-event adapter, not only the public rig methods.
	var input_controller: Node = rig.get_node("HandInputController")
	var left_press := InputEventMouseButton.new()
	left_press.button_index = MOUSE_BUTTON_LEFT
	left_press.pressed = true
	input_controller.call("_unhandled_input", left_press)
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("LMB event activates only the left arm", bool(left_state["reaching"]) and not bool(right_state["reaching"]))

	var right_press := InputEventMouseButton.new()
	right_press.button_index = MOUSE_BUTTON_RIGHT
	right_press.pressed = true
	input_controller.call("_unhandled_input", right_press)
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("RMB event activates the right arm without clearing the left", bool(left_state["reaching"]) and bool(right_state["reaching"]))

	var left_release := InputEventMouseButton.new()
	left_release.button_index = MOUSE_BUTTON_LEFT
	left_release.pressed = false
	input_controller.call("_input", left_release)
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("LMB release clears only the left arm", not bool(left_state["reaching"]) and bool(right_state["reaching"]))

	var right_release := InputEventMouseButton.new()
	right_release.button_index = MOUSE_BUTTON_RIGHT
	right_release.pressed = false
	input_controller.call("_input", right_release)
	left_state = left_controller.call("get_debug_state")
	right_state = right_controller.call("get_debug_state")
	_check("RMB release clears the right arm", not bool(left_state["reaching"]) and not bool(right_state["reaching"]))

	# Exercise the controller with an aim outside the left-side sector and verify
	# it clamps the direction rather than stretching the arm toward that point.
	left_state = left_controller.call("get_debug_state")
	left_shoulder = left_state["shoulder_world"]
	rig.call("set_arm_reaching", "left", true)
	rig.call("set_arm_target_world", "left", left_shoulder + Vector2(500.0, 0.0))
	await physics_frame
	left_state = left_controller.call("get_debug_state")
	_check("Out-of-sector mouse target is constrained to the reach arc", float(left_state.get("requested_grip_error_px", 0.0)) > 100.0)
	_check("IK reports a finite target and elbow solution", left_state.has("elbow_position") and Vector2(left_state["elbow_position"]).is_finite())
	rig.call("set_arm_reaching", "left", false)

	rig.queue_free()
	await process_frame

func _test_environment_input_hint() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	_check("Main environment still contains the articulated rig", environment.get_node_or_null("AstronautRig") != null)
	var status_label: Label = environment.get_node("CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/RigStatusLabel") as Label
	_check("Debug panel explains independent LMB/RMB reach controls", status_label.text.contains("LMB: LEFT ARM") and status_label.text.contains("RMB: RIGHT ARM"))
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
