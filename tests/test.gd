extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const GRIP_RULES: Script = preload("res://scripts/physics/grip_rules.gd")
const TWO_BONE_IK: Script = preload("res://scripts/astronaut/two_bone_ik.gd")
const ANGULAR_SERVO: Script = preload("res://scripts/physics/angular_servo.gd")
const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")
const HUMAN_MASS: Script = preload("res://scripts/astronaut/human_mass_profile.gd")
const ASTRONAUT_RIG: Script = preload("res://scripts/astronaut/astronaut_rig.gd")

var _failures: int = 0
var _assertions: int = 0

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	_test_grip_rules()
	_test_two_bone_ik()
	_test_angular_servo()
	_test_si_units_and_anthropometry()

	var main_scene: Node = MAIN_SCENE.instantiate()
	root.add_child(main_scene)
	await process_frame
	await physics_frame
	await physics_frame

	var astronaut: Node = main_scene.get_node_or_null("Astronaut")
	if astronaut == null:
		_check(false, "Main scene creates the astronaut")
		main_scene.queue_free()
		await process_frame
		printerr("\nRESULT: FAIL — %d assertions, %d failures. Main scene has no astronaut node." % [_assertions, _failures])
		quit(maxi(_failures, 1))
		return
	_check(true, "Main scene creates the astronaut")
	if not astronaut.has_method("get_body_count"):
		_check(false, "Astronaut rig script loads and exposes its runtime API")
		main_scene.queue_free()
		await process_frame
		printerr("\nRESULT: FAIL — %d assertions, %d failures. Rig load failure stopped dependent tests." % [_assertions, _failures])
		quit(maxi(_failures, 1))
		return
	_check(true, "Astronaut rig script loads and exposes its runtime API")
	_test_kick_calibration()
	if astronaut != null:
		_check(int(astronaut.call("get_body_count")) == 14, "Astronaut creates 14 anatomical physics bodies")
		_check(int(astronaut.call("get_total_physics_body_count")) == 14, "Undressed astronaut has no equipment bodies")
		_check(int(astronaut.call("get_joint_count")) == 13, "Astronaut creates 13 anatomical joints")
		_check(int(astronaut.call("get_joint_limit_count")) == 13, "All anatomical joints have angular limits")
		var right_elbow: PinJoint2D = astronaut.get_node_or_null("RightElbowJoint") as PinJoint2D
		_check(is_instance_valid(right_elbow) and is_equal_approx(right_elbow.angular_limit_lower, deg_to_rad(-155.0)) and is_equal_approx(right_elbow.angular_limit_upper, deg_to_rad(155.0)), "Elbow permits broad rotation in both bend directions")
		_check(int(astronaut.call("get_stabilizer_count")) == 9, "Neck, wrists and legs have posture stabilizers")
		_check(int(astronaut.call("get_arm_controller_count")) == 2, "Both arms have IK controllers")
		_check(is_equal_approx(float(astronaut.call("get_base_human_mass_kg")), 75.0), "Anatomical mass distribution totals 75 kg")
		var expected_body_masses: Dictionary = {
			"Torso": 32.595, "Head": 5.205,
			"LeftUpperArm": 1.01625, "RightUpperArm": 1.01625,
			"LeftForearm": 0.6075, "RightForearm": 0.6075,
			"LeftHand": 0.22875, "RightHand": 0.22875,
			"LeftUpperLeg": 5.31, "RightUpperLeg": 5.31,
			"LeftLowerLeg": 1.62375, "RightLowerLeg": 1.62375,
			"LeftFoot": 0.51375, "RightFoot": 0.51375
		}
		for part_name in expected_body_masses:
			var part: RigidBody2D = astronaut.get_node_or_null(str(part_name)) as RigidBody2D
			_check(is_instance_valid(part) and is_equal_approx(part.mass, float(expected_body_masses[part_name])), "Anthropometric mass assigned to %s" % part_name)
		_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 75.0), "Undressed astronaut total mass is 75 kg")
		astronaut.call("set_muscle_tone", -0.5)
		_check(is_zero_approx(float(astronaut.get("muscle_tone"))), "Muscle tone clamps to passive ragdoll at zero")
		astronaut.call("set_muscle_tone", 1.5)
		_check(is_equal_approx(float(astronaut.get("muscle_tone")), 1.0), "Muscle tone clamps to full activation at one")

		var valid_joint_paths: int = 0
		var self_collision_enabled_parts: int = 0
		var collision_disabled_joint_pairs: int = 0
		for child in astronaut.get_children():
			if child is RigidBody2D:
				var rigid_part := child as RigidBody2D
				if (rigid_part.collision_mask & 2) != 0:
					self_collision_enabled_parts += 1
			if child is Joint2D:
				var joint := child as Joint2D
				if joint.get_node_or_null(joint.node_a) != null and joint.get_node_or_null(joint.node_b) != null:
					valid_joint_paths += 1
				if joint.disable_collision:
					collision_disabled_joint_pairs += 1
		_check(valid_joint_paths == 13, "All anatomical joint paths resolve")
		_check(self_collision_enabled_parts == 14, "All anatomical parts detect non-adjacent astronaut parts")
		_check(int(astronaut.call("get_cached_inertia_count")) == 14, "Physics backend supplies SI inertia for all 14 bodies")
		_check(collision_disabled_joint_pairs == 13, "Directly connected anatomical pairs suppress mutual collision")

		var left_hand: RigidBody2D = astronaut.get("left_hand") as RigidBody2D
		var right_hand: RigidBody2D = astronaut.get("right_hand") as RigidBody2D
		_check(is_instance_valid(left_hand), "Left hand body exists")
		_check(is_instance_valid(right_hand), "Right hand body exists")
		if is_instance_valid(right_hand):
			var estimated_force_n: Vector2 = right_hand.call("estimate_hand_load", right_hand.global_position + Vector2(100.0, 0.0))
			_check(estimated_force_n.length() > 0.0, "Hand load estimator returns SI force for displaced target")
			_check(estimated_force_n.length() <= 3000.01, "Hand load estimator respects its 3000 N cap")

		var room: Node = main_scene.get_node("Room")
		var start_handle: PhysicsBody2D = room.get_node_or_null("Handhold_Starting") as PhysicsBody2D
		_check(is_instance_valid(start_handle), "Room creates the starting wall handhold")
		if is_instance_valid(start_handle):
			_check(is_equal_approx(GRIP_RULES.get_strength(start_handle), 1.0), "Starting wall handhold has 100% grabbability")
		var crate: PhysicsBody2D = room.get_node_or_null("CargoBox_Small") as PhysicsBody2D
		_check(is_instance_valid(crate), "Room creates a test cargo box")
		if is_instance_valid(right_hand) and is_instance_valid(crate):
			var grabbed: bool = bool(right_hand.call("try_grab_body", crate))
			_check(grabbed, "Hand can attach to a grabbable body")
			_check(bool(right_hand.get("is_gripping")), "Successful attachment enters gripping state")
			var grip_joint: PinJoint2D = right_hand.get("grip_joint") as PinJoint2D
			_check(
				grip_joint.get_node_or_null(grip_joint.node_a) == right_hand
				and grip_joint.get_node_or_null(grip_joint.node_b) == crate,
				"Grip joint paths resolve to hand and cargo body"
			)
			right_hand.call("release_grip")
			_check(not bool(right_hand.get("is_gripping")), "Releasing removes grip state")
			_check(right_hand.get("grip_joint") == null, "Releasing clears grip joint reference")

		astronaut.call("set_suit_equipped", true)
		await process_frame
		await physics_frame
		await physics_frame
		_check(bool(astronaut.get("suit_equipped")), "EVA suit can be equipped")
		_check(int(astronaut.call("get_total_physics_body_count")) == 16, "EVA suit adds two independent rigid bodies")
		_check(int(astronaut.call("get_equipment_joint_count")) == 2, "Suit and backpack use two near-zero-angle pin joints")
		var suit_body: RigidBody2D = astronaut.get("suit_body") as RigidBody2D
		var backpack_body: RigidBody2D = astronaut.get("backpack_body") as RigidBody2D
		_check(is_instance_valid(suit_body) and (suit_body.collision_mask & 2) == 0, "Suit shell does not collide with the astronaut's own limbs")
		_check(is_instance_valid(backpack_body) and (backpack_body.collision_mask & 2) == 0, "Backpack shell does not collide with the astronaut's own limbs")
		_check(is_instance_valid(suit_body) and is_equal_approx(suit_body.mass, 40.483119), "Suit garment mass matches 75% of the xEMU PGS reference")
		_check(is_instance_valid(backpack_body) and is_equal_approx(backpack_body.mass, 73.14177), "Life-support backpack mass matches 75% of the xEMU xPLSS reference")
		_check(is_equal_approx(float(astronaut.call("get_equipment_mass_kg")), 113.6249), "EVA equipment mass is 75% of the 334 lb xEMU reference")
		_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 188.6249), "Equipped astronaut total mass is 188.6 kg")
		_check(int(astronaut.call("get_cached_inertia_count")) == 16, "Both equipment bodies receive computed SI inertia")
		astronaut.call("set_suit_equipped", false)
		await process_frame
		await physics_frame
		_check(not bool(astronaut.get("suit_equipped")), "EVA equipment can be removed")
		_check(int(astronaut.call("get_total_physics_body_count")) == 14, "Removing equipment restores 14-body rig")
		_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 75.0), "Removing equipment restores 75 kg base mass")

	var debug_panel: Control = main_scene.get_node_or_null("HUD/PhysicsCalibrationPanel") as Control
	_check(is_instance_valid(debug_panel), "F3 calibration panel exists")
	if is_instance_valid(debug_panel):
		_check(not debug_panel.visible, "Calibration panel starts hidden")
		astronaut.call("toggle_debug")
		_check(debug_panel.visible, "F3 debug signal opens calibration panel")
		astronaut.call("toggle_debug")
		_check(not debug_panel.visible, "F3 debug signal closes calibration panel")

	main_scene.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	if _failures == 0:
		print("\nRESULT: PASS — %d assertions, 0 failures." % _assertions)
	else:
		printerr("\nRESULT: FAIL — %d assertions, %d failures." % [_assertions, _failures])
	quit(_failures)

func _test_si_units_and_anthropometry() -> void:
	_check(is_equal_approx(PHYSICS_UNITS.meters_to_pixels(1.0), 100.0), "SI scale maps one metre to 100 pixels")
	_check(is_equal_approx(PHYSICS_UNITS.pixels_to_meters(250.0), 2.5), "Pixel distances convert back to metres")
	_check(PHYSICS_UNITS.newtons_to_engine_force(Vector2.RIGHT * 10.0).is_equal_approx(Vector2.RIGHT * 1000.0), "10 N converts to the correct engine force scale")
	_check(PHYSICS_UNITS.newton_seconds_to_engine_impulse(Vector2.RIGHT * 2.0).is_equal_approx(Vector2.RIGHT * 200.0), "Impulse converts using the metre-to-pixel scale")
	_check(is_equal_approx(PHYSICS_UNITS.newton_meters_to_engine_torque(1.0), 10000.0), "1 N*m converts to engine torque units")
	_check(is_equal_approx(PHYSICS_UNITS.engine_inertia_to_kg_m2(10000.0), 1.0), "Engine inertia converts to kg*m^2")
	_check(is_equal_approx(HUMAN_MASS.total_profile_mass(), 75.0), "de Leva segment fractions sum to 100% of reference human mass")

func _test_kick_calibration() -> void:
	_check(is_equal_approx(ASTRONAUT_RIG.kick_torque_for_charge(0.0), 22.0), "Kick charge clamps to minimum extension torque")
	_check(is_equal_approx(ASTRONAUT_RIG.kick_torque_for_charge(0.75), 65.0), "Maximum kick charge reaches configured extension torque")
	_check(ASTRONAUT_RIG.kick_torque_for_charge(0.4) > ASTRONAUT_RIG.kick_torque_for_charge(0.1), "Longer kick charge produces greater extension torque")

func _test_two_bone_ik() -> void:
	var forward_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(30.0, 0.0), 20.0, 20.0, 1.0)
	_check(not forward_solution.is_empty(), "Two-bone IK returns a solution for valid segment lengths")
	if not forward_solution.is_empty():
		var elbow: Vector2 = forward_solution["elbow"]
		var solved_target: Vector2 = forward_solution["target"]
		_check(is_equal_approx(elbow.length(), 20.0), "IK elbow remains one upper-arm length from shoulder")
		_check(elbow.distance_to(solved_target) <= 20.01, "IK elbow remains within lower-arm reach")
	var mirrored_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(30.0, 0.0), 20.0, 20.0, -1.0)
	_check(forward_solution["elbow"].y * mirrored_solution["elbow"].y < 0.0, "Bend sign mirrors elbow solution")
	var extended_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(500.0, 0.0), 20.0, 20.0, 1.0)
	_check(extended_solution["target"].length() < 40.0, "IK clamps targets beyond maximum arm reach")

func _test_angular_servo() -> void:
	var correcting_torque: float = ANGULAR_SERVO.calculate_torque(0.03, 0.012, 0.25, 0.0, 4.0, 0.95, 8.0, 100.0)
	_check(correcting_torque > 0.0, "SI angular servo corrects positive angle error")
	var speed_limited: float = ANGULAR_SERVO.calculate_torque(0.03, 0.012, 2.0, 0.0, 4.0, 0.95, 0.2, 1000.0)
	var unrestricted: float = ANGULAR_SERVO.calculate_torque(0.03, 0.012, 2.0, 0.0, 4.0, 0.95, 100.0, 1000.0)
	_check(speed_limited < unrestricted, "Angular servo caps commanded angular speed")
	var damping_torque: float = ANGULAR_SERVO.calculate_torque(0.03, 0.012, 0.0, 2.0, 4.0, 0.95, 8.0, 1000.0)
	_check(damping_torque < 0.0, "Angular servo damping opposes relative angular velocity")
	var limited_torque: float = ANGULAR_SERVO.calculate_torque(0.03, 0.012, 2.0, 0.0, 8.0, 0.95, 8.0, 5.0)
	_check(is_equal_approx(limited_torque, 5.0), "Angular servo respects maximum torque in N*m")
	var invalid_torque: float = ANGULAR_SERVO.calculate_torque(0.0, 0.012, 1.0, 0.0, 4.0, 0.95, 8.0, 1000.0)
	_check(is_zero_approx(invalid_torque), "Angular servo safely rejects invalid inertia")

func _test_grip_rules() -> void:
	var strong_surface := StaticBody2D.new()
	strong_surface.add_to_group("grabbable")
	strong_surface.set_meta("grip_strength", 1.0)
	_check(GRIP_RULES.can_grab(strong_surface), "Strong tagged surface is grabbable")
	_check(is_equal_approx(GRIP_RULES.get_strength(strong_surface), 1.0), "Grip strength reads metadata")
	var weak_surface := StaticBody2D.new()
	weak_surface.add_to_group("grabbable")
	weak_surface.set_meta("grip_strength", 0.02)
	_check(not GRIP_RULES.can_grab(weak_surface), "Near-zero grip strength is rejected")
	var untagged_surface := StaticBody2D.new()
	_check(not GRIP_RULES.can_grab(untagged_surface), "Untagged body is not grabbable")
	var clamped_surface := StaticBody2D.new()
	clamped_surface.add_to_group("grabbable")
	clamped_surface.set_meta("grip_strength", 1.5)
	_check(is_equal_approx(GRIP_RULES.get_strength(clamped_surface), 1.0), "Grip strength is clamped to one")
	_check(GRIP_RULES.get_break_force(1.0) > GRIP_RULES.get_break_force(0.25), "Stronger surfaces tolerate greater applied force")
	strong_surface.free()
	weak_surface.free()
	untagged_surface.free()
	clamped_surface.free()

func _check(condition: bool, description: String) -> void:
	_assertions += 1
	if condition:
		print("PASS: " + description)
	else:
		_failures += 1
		printerr("FAIL: " + description)
