extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const ARM_IK_014E: Script = preload("res://scripts/astronaut/arm_ik_solver_014e.gd")
const ASTRONAUT_RIG_014E: Script = preload("res://scripts/astronaut/astronaut_rig_014e.gd")

var _assertions: int = 0
var _failures: int = 0

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	_test_ik_limits_and_continuity()
	_test_leg_rest_pose_geometry()

	var main_scene: Node = MAIN_SCENE.instantiate()
	root.add_child(main_scene)
	await process_frame
	await physics_frame
	await physics_frame

	var astronaut: Node = main_scene.get_node_or_null("Astronaut")
	_check(is_instance_valid(astronaut), "0.1.4e main scene creates the astronaut")
	if is_instance_valid(astronaut):
		_check(int(astronaut.call("get_body_count")) == 14, "Anatomy refactor preserves all 14 physics bodies")
		_check(is_instance_valid(astronaut.get_node_or_null("LeftForearm")), "Left forearm retains its physical rigid body")
		_check(is_instance_valid(astronaut.get_node_or_null("RightForearm")), "Right forearm retains its physical rigid body")
		var rendered_forearms: PackedStringArray = astronaut.call("get_rendered_forearm_names_014e")
		_check(rendered_forearms.has("LeftForearm"), "Left forearm is included in the active render pass")
		_check(rendered_forearms.has("RightForearm"), "Right forearm is included in the active render pass")
		_check(rendered_forearms.size() == 2, "Render pass contains exactly both forearms")
		var rendered_arms: PackedStringArray = astronaut.call("get_rendered_arm_segment_names_014e")
		_check(rendered_arms.has("LeftUpperArm") and rendered_arms.has("LeftForearm"), "Left arm draws both anatomical segments")
		_check(rendered_arms.has("RightUpperArm") and rendered_arms.has("RightForearm"), "Right arm draws both anatomical segments")
		_check(rendered_arms.size() == 4, "Both complete arm chains are drawn in the arm pass")
		_check(int(astronaut.call("get_joint_count")) == 13, "Anatomy refactor preserves the 13-joint skeleton")
		_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 75.0), "Anatomy refactor preserves the 75 kg mass model")
		var left_elbow: PinJoint2D = astronaut.get_node_or_null("LeftElbowJoint") as PinJoint2D
		var right_elbow: PinJoint2D = astronaut.get_node_or_null("RightElbowJoint") as PinJoint2D
		_check(is_instance_valid(left_elbow) and not left_elbow.angular_limit_enabled, "Left elbow hinge has unrestricted 360-degree rotation")
		_check(is_instance_valid(right_elbow) and not right_elbow.angular_limit_enabled, "Right elbow hinge has unrestricted 360-degree rotation")
		var left_knee: PinJoint2D = astronaut.get_node_or_null("LeftKneeJoint") as PinJoint2D
		var right_knee: PinJoint2D = astronaut.get_node_or_null("RightKneeJoint") as PinJoint2D
		_check(
			is_instance_valid(left_knee)
			and is_equal_approx(left_knee.angular_limit_upper, deg_to_rad(110.0)),
			"Left knee limit accommodates the folded neutral pose"
		)
		_check(
			is_instance_valid(right_knee)
			and is_equal_approx(right_knee.angular_limit_upper, deg_to_rad(110.0)),
			"Right knee limit accommodates the folded neutral pose"
		)
		var left_ankle: PinJoint2D = astronaut.get_node_or_null("LeftAnkleJoint") as PinJoint2D
		var right_ankle: PinJoint2D = astronaut.get_node_or_null("RightAnkleJoint") as PinJoint2D
		_check(
			is_instance_valid(left_ankle)
			and is_equal_approx(left_ankle.angular_limit_upper, deg_to_rad(35.0)),
			"Left ankle limit accommodates the tucked foot angle"
		)
		_check(
			is_instance_valid(right_ankle)
			and is_equal_approx(right_ankle.angular_limit_upper, deg_to_rad(35.0)),
			"Right ankle limit accommodates the tucked foot angle"
		)

	main_scene.queue_free()
	await process_frame
	_print_result_and_quit()

func _test_ik_limits_and_continuity() -> void:
	for side in [-1.0, 1.0]:
		var shoulder := Vector2(20.0 * side, -10.0)
		var previous_elbow := Vector2(31.0 * side, 7.0)
		var preferred_bend := Vector2(side, 0.35)
		var start_angle: float = atan2(42.0, side)
		var maximum_step_px: float = 0.0
		var all_solutions_valid: bool = true
		var all_lengths_preserved: bool = true
		var all_flexion_bounded: bool = true
		for sample in range(121):
			var angle: float = lerpf(start_angle, -1.55, float(sample) / 120.0)
			var target := shoulder + Vector2(cos(angle), sin(angle)) * 40.0
			var solution: Dictionary = ARM_IK_014E.solve(
				shoulder, target, 20.2, 26.9,
				previous_elbow, preferred_bend, -side, 1.0, 179.0
			)
			if solution.is_empty():
				all_solutions_valid = false
				continue
			var elbow: Vector2 = solution["elbow"]
			var solved_target: Vector2 = solution["target"]
			var flexion: float = float(solution["flexion_degrees"])
			if not is_equal_approx(elbow.distance_to(shoulder), 20.2):
				all_lengths_preserved = false
			if not is_equal_approx(elbow.distance_to(solved_target), 26.9):
				all_lengths_preserved = false
			if flexion < 0.9 or flexion > 179.1:
				all_flexion_bounded = false
			maximum_step_px = maxf(maximum_step_px, elbow.distance_to(previous_elbow))
			previous_elbow = elbow
		_check(all_solutions_valid, "IK returns a valid solution throughout the target sweep")
		_check(all_lengths_preserved, "IK preserves both rigid limb segment lengths")
		_check(all_flexion_bounded, "IK retains almost full flexion while avoiding numerical singularities")
		_check(maximum_step_px < 15.0, "Elbow solution remains continuous as the cursor crosses the shoulder axis")
		var extension_solution: Dictionary = ARM_IK_014E.solve(
			shoulder, shoulder + Vector2(500.0, 0.0), 20.2, 26.9,
			previous_elbow, preferred_bend, -side, 1.0, 179.0
		)
		_check(not extension_solution.is_empty() and bool(extension_solution.get("extension_limited", false)), "IK clamps targets beyond maximum extension")
		var folding_solution: Dictionary = ARM_IK_014E.solve(
			shoulder, shoulder, 20.2, 26.9,
			previous_elbow, preferred_bend, -side, 1.0, 179.0
		)
		_check(not folding_solution.is_empty() and bool(folding_solution.get("folding_limited", false)), "IK clamps targets inside minimum folded reach")
		var overhead_solution: Dictionary = ARM_IK_014E.solve(
			shoulder, Vector2(0.0, -60.0), 20.2, 26.9,
			Vector2(31.0 * side, 7.0), preferred_bend, -side, 1.0, 179.0
		)
		var overhead_clearance_px: float = -INF
		if not overhead_solution.is_empty():
			var overhead_elbow: Vector2 = overhead_solution["elbow"]
			overhead_clearance_px = overhead_elbow.distance_to(Vector2(0.0, -42.0))
		_check(overhead_clearance_px > 17.0, "Elbow maintains clearance from the helmet on an overhead reach")

func _test_leg_rest_pose_geometry() -> void:
	# Verify both mirrored leg builds describe a genuinely flexed, compact pose.
	var rig_helper: Node2D = ASTRONAUT_RIG_014E.new() as Node2D
	for side in [-1.0, 1.0]:
		var pose: Dictionary = rig_helper.call("get_leg_rest_pose_m_014e", side)
		var hip: Vector2 = pose["hip"]
		var knee: Vector2 = pose["knee"]
		var ankle: Vector2 = pose["ankle"]
		var upper_direction: Vector2 = (knee - hip).normalized()
		var lower_direction: Vector2 = (ankle - knee).normalized()
		var bend_degrees: float = rad_to_deg(absf(wrapf(
			lower_direction.angle() - upper_direction.angle(), -PI, PI
		)))
		_check(bend_degrees >= 50.0 and bend_degrees <= 120.0, "Leg rest pose is visibly flexed")
		_check(hip.x * side > 0.0 and knee.x * side > 0.0 and ankle.x * side > 0.0, "Mirrored leg anchors stay on their own side")
		var upper_length: float = hip.distance_to(knee)
		var lower_length: float = knee.distance_to(ankle)
		var chain_length: float = upper_length + lower_length
		_check(hip.distance_to(ankle) < chain_length * 0.90, "Rest pose is materially more compact than a straight leg")
		_check(is_equal_approx(upper_length, sqrt(0.06 * 0.06 + 0.37 * 0.37)), "Rest pose preserves the original thigh length")
		_check(is_equal_approx(lower_length, sqrt(0.195 * 0.195 + 0.42 * 0.42)), "Rest pose preserves the original shank length")
		var upper_body_rotation: float = upper_direction.angle() - PI * 0.5
		var lower_body_rotation: float = lower_direction.angle() - PI * 0.5
		_check(absf(rad_to_deg(wrapf(upper_body_rotation - deg_to_rad(-7.0), -PI, PI))) < 38.0, "Rest thigh remains inside the hip angular limit")
		_check(absf(rad_to_deg(wrapf(lower_body_rotation - deg_to_rad(-7.0), -PI, PI))) < 35.0, "Rest shank remains inside the ankle angular limit")
	# The shifted anchor set maintains the original bone lengths while moving
	# the elbow chain away from the helmet during overhead reaches.
	for side in [-1.0, 1.0]:
		var anchors: Dictionary = rig_helper.call("get_arm_rest_anchors_m_014e", side)
		var shoulder: Vector2 = anchors["shoulder"]
		var elbow: Vector2 = anchors["elbow"]
		var wrist: Vector2 = anchors["wrist"]
		_check(absf(shoulder.x) >= 0.20 and shoulder.x * side > 0.0, "Arm shoulder anchor is moved outward")
		_check(is_equal_approx(shoulder.distance_to(elbow), sqrt(0.041)), "Upper-arm rest length is preserved")
		_check(is_equal_approx(elbow.distance_to(wrist), sqrt(0.0725)), "Forearm rest length is preserved")
	rig_helper.free()

func _check(condition: bool, description: String) -> void:
	_assertions += 1
	if condition:
		print("PASS: " + description)
	else:
		_failures += 1
		printerr("FAIL: " + description)

func _print_result_and_quit() -> void:
	if _failures == 0:
		print("\nRESULT: PASS — %d assertions, 0 failures." % _assertions)
	else:
		printerr("\nRESULT: FAIL — %d assertions, %d failures." % [_assertions, _failures])
	quit(_failures)
