extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const GRIP_RULES: Script = preload("res://scripts/physics/grip_rules.gd")
const TWO_BONE_IK: Script = preload("res://scripts/astronaut/two_bone_ik.gd")
const ANGULAR_SERVO: Script = preload("res://scripts/physics/angular_servo.gd")

var _failures: int = 0
var _assertions: int = 0

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	_test_grip_rules()
	_test_two_bone_ik()
	_test_angular_servo()

	var main_scene: Node = MAIN_SCENE.instantiate()
	root.add_child(main_scene)
	await process_frame
	await physics_frame
	await physics_frame

	var astronaut: Node = main_scene.get_node_or_null("Astronaut")
	_check(astronaut != null, "Main scene creates the astronaut")
	if astronaut != null:
		_check(int(astronaut.call("get_body_count")) == 14, "Astronaut creates 14 articulated physics bodies")
		_check(int(astronaut.call("get_joint_count")) == 13, "Astronaut creates 13 pin joints")
		_check(int(astronaut.call("get_joint_limit_count")) == 13, "All anatomical joints have angular limits")
		_check(int(astronaut.call("get_stabilizer_count")) == 9, "Neck, wrists and legs have passive posture stabilizers")
		_check(int(astronaut.call("get_arm_controller_count")) == 2, "Both arms have IK controllers")
		astronaut.call("set_muscle_tone", -0.5)
		_check(is_zero_approx(float(astronaut.get("muscle_tone"))), "Muscle tone clamps to passive ragdoll at zero")
		astronaut.call("set_muscle_tone", 1.5)
		_check(is_equal_approx(float(astronaut.get("muscle_tone")), 1.0), "Muscle tone clamps to full activation at one")
		var valid_anatomical_joint_paths: int = 0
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
					valid_anatomical_joint_paths += 1
				if joint.disable_collision:
					collision_disabled_joint_pairs += 1
		_check(valid_anatomical_joint_paths == 13, "All anatomical joints resolve both connected bodies")
		_check(self_collision_enabled_parts == 14, "All articulated body parts detect non-adjacent astronaut parts")
		_check(int(astronaut.call("get_cached_inertia_count")) == 14, "Physics backend provides positive computed inertia for all 14 bodies")
		_check(collision_disabled_joint_pairs == 13, "Directly connected anatomical body pairs disable mutual collision")

		var left_hand: RigidBody2D = astronaut.get("left_hand") as RigidBody2D
		var right_hand: RigidBody2D = astronaut.get("right_hand") as RigidBody2D
		_check(is_instance_valid(left_hand), "Left hand body exists")
		_check(is_instance_valid(right_hand), "Right hand body exists")

		if is_instance_valid(right_hand):
			var force: Vector2 = right_hand.call(
				"estimate_hand_load",
				right_hand.global_position + Vector2(100.0, 0.0)
			)
			_check(force.length() > 0.0, "Hand load estimator responds to a displaced IK target")
			_check(force.length() <= 3000.01, "Hand load estimate respects its configured limit")

			var room: Node = main_scene.get_node("Room")
			var crate: PhysicsBody2D = room.get_node_or_null("CargoBox_Small") as PhysicsBody2D
			_check(is_instance_valid(crate), "Room creates a test cargo box")
			if is_instance_valid(crate):
				var grabbed: bool = bool(right_hand.call("try_grab_body", crate))
				_check(grabbed, "Hand can attach a pin joint to a grabbable body")
				_check(bool(right_hand.get("is_gripping")), "Successful attachment enters the gripping state")
				var grip_joint: PinJoint2D = right_hand.get("grip_joint") as PinJoint2D
				_check(
					grip_joint.get_node_or_null(grip_joint.node_a) == right_hand
					and grip_joint.get_node_or_null(grip_joint.node_b) == crate,
					"Grip joint paths resolve to the hand and cargo body"
				)
				right_hand.call("release_grip")
				_check(not bool(right_hand.get("is_gripping")), "Releasing removes the grip state")
				_check(right_hand.get("grip_joint") == null, "Releasing clears the grip joint reference")

	main_scene.queue_free()
	await process_frame
	await physics_frame
	await process_frame

	if _failures == 0:
		print("\nRESULT: PASS — %d assertions, 0 failures." % _assertions)
	else:
		printerr("\nRESULT: FAIL — %d assertions, %d failures." % [_assertions, _failures])
	quit(_failures)

func _test_two_bone_ik() -> void:
	var forward_solution: Dictionary = TWO_BONE_IK.solve(
		Vector2.ZERO,
		Vector2(30.0, 0.0),
		20.0,
		20.0,
		1.0
	)
	_check(not forward_solution.is_empty(), "Two-bone IK returns a solution for valid segment lengths")
	if not forward_solution.is_empty():
		var elbow: Vector2 = forward_solution["elbow"]
		var solved_target: Vector2 = forward_solution["target"]
		_check(is_equal_approx(elbow.length(), 20.0), "IK elbow remains one upper-arm length from the shoulder")
		_check(
			elbow.distance_to(solved_target) <= 20.01,
			"IK elbow remains within lower-arm reach"
		)

	var mirrored_solution: Dictionary = TWO_BONE_IK.solve(
		Vector2.ZERO,
		Vector2(30.0, 0.0),
		20.0,
		20.0,
		-1.0
	)
	var forward_elbow: Vector2 = forward_solution["elbow"]
	var mirrored_elbow: Vector2 = mirrored_solution["elbow"]
	_check(
		forward_elbow.y * mirrored_elbow.y < 0.0,
		"Bend sign mirrors the elbow solution"
	)

	var extended_solution: Dictionary = TWO_BONE_IK.solve(
		Vector2.ZERO,
		Vector2(500.0, 0.0),
		20.0,
		20.0,
		1.0
	)
	var extended_target: Vector2 = extended_solution["target"]
	_check(
		extended_target.length() < 40.0,
		"IK clamps targets beyond maximum arm reach"
	)

func _test_angular_servo() -> void:
	var correcting_torque: float = ANGULAR_SERVO.calculate_torque(
		30.0, 12.0, 0.25, 0.0, 4.0, 0.95, 8.0, 1000.0
	)
	_check(correcting_torque > 0.0, "Angular servo torque corrects positive angle error")
	var speed_limited_torque: float = ANGULAR_SERVO.calculate_torque(
		30.0, 12.0, 2.0, 0.0, 4.0, 0.95, 0.2, 1000.0
	)
	var unrestricted_torque: float = ANGULAR_SERVO.calculate_torque(
		30.0, 12.0, 2.0, 0.0, 4.0, 0.95, 100.0, 1000.0
	)
	_check(
		speed_limited_torque < unrestricted_torque,
		"Angular servo caps commanded angular speed"
	)

	var damping_torque: float = ANGULAR_SERVO.calculate_torque(
		30.0, 12.0, 0.0, 2.0, 4.0, 0.95, 8.0, 1000.0
	)
	_check(damping_torque < 0.0, "Angular servo damping opposes relative angular velocity")

	var limited_torque: float = ANGULAR_SERVO.calculate_torque(
		30.0, 12.0, 2.0, 0.0, 8.0, 0.95, 8.0, 75.0
	)
	_check(is_equal_approx(limited_torque, 75.0), "Angular servo respects its maximum torque")

	var invalid_inertia_torque: float = ANGULAR_SERVO.calculate_torque(
		0.0, 12.0, 1.0, 0.0, 4.0, 0.95, 8.0, 1000.0
	)
	_check(is_zero_approx(invalid_inertia_torque), "Angular servo safely rejects invalid inertia")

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
	_check(
		GRIP_RULES.get_break_force(1.0) > GRIP_RULES.get_break_force(0.25),
		"Stronger surfaces tolerate greater applied force"
	)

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
