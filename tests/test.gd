extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const GRIP_RULES: Script = preload("res://scripts/physics/grip_rules.gd")
const GRIP_RULES_014C: Script = preload("res://scripts/physics/grip_rules_014c.gd")
const TWO_BONE_IK: Script = preload("res://scripts/astronaut/two_bone_ik.gd")
const ANGULAR_SERVO: Script = preload("res://scripts/physics/angular_servo.gd")
const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")
const HUMAN_MASS: Script = preload("res://scripts/astronaut/human_mass_profile.gd")
const ASTRONAUT_RIG: Script = preload("res://scripts/astronaut/astronaut_rig_014e.gd")
const ASTRONAUT_RIG_014C: Script = preload("res://scripts/astronaut/astronaut_rig_014c.gd")
const ASTRONAUT_RIG_014D: Script = preload("res://scripts/astronaut/astronaut_rig_014d.gd")
const ASTRONAUT_RIG_014B: Script = preload("res://scripts/astronaut/astronaut_rig_014b.gd")
const HAND_BODY_014C: Script = preload("res://scripts/astronaut/hand_body_014c.gd")
const HAND_BODY_014D: Script = preload("res://scripts/astronaut/hand_body_014d.gd")

var _failures: int = 0
var _assertions: int = 0

func _initialize() -> void:
	call_deferred("_run_tests")

func _run_tests() -> void:
	_test_grip_rules()
	_test_two_bone_ik()
	_test_angular_servo()
	_test_si_units_and_anthropometry()
	_test_kick_calibration()
	_test_input_controller_calibration()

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

	_test_anatomical_rig(astronaut)
	await _test_hands_and_room(astronaut, main_scene)
	await _test_equipment_integration(astronaut)
	_test_render_hierarchy(astronaut)
	_test_hud(astronaut, main_scene)

	main_scene.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	_print_result_and_quit()

func _test_anatomical_rig(astronaut: Node) -> void:
	_check(int(astronaut.call("get_body_count")) == 14, "Astronaut creates 14 anatomical physics bodies")
	_check(int(astronaut.call("get_total_physics_body_count")) == 14, "Unequipped astronaut has 14 total physics bodies")
	_check(int(astronaut.call("get_joint_count")) == 13, "Astronaut creates 13 anatomical joints")
	_check(int(astronaut.call("get_joint_limit_count")) == 11, "Eleven non-elbow anatomical joints retain their angular limits")
	var left_elbow: PinJoint2D = astronaut.get_node_or_null("LeftElbowJoint") as PinJoint2D
	var right_elbow: PinJoint2D = astronaut.get_node_or_null("RightElbowJoint") as PinJoint2D
	_check(is_instance_valid(left_elbow) and not left_elbow.angular_limit_enabled, "Left elbow has unrestricted 360-degree hinge rotation")
	_check(is_instance_valid(right_elbow) and not right_elbow.angular_limit_enabled, "Right elbow has unrestricted 360-degree hinge rotation")
	_check(int(astronaut.call("get_stabilizer_count")) == 9, "Neck, wrists and legs have posture stabilizers")
	_check(int(astronaut.call("get_arm_controller_count")) == 2, "Both arms have IK controllers")
	_check(is_equal_approx(float(astronaut.call("get_base_human_mass_kg")), 75.0), "Corrected anatomical mass distribution totals 75 kg")

	var expected_body_masses: Dictionary = {
		"Torso": 32.595,
		"Head": 5.205,
		"LeftUpperArm": 2.0325,
		"RightUpperArm": 2.0325,
		"LeftForearm": 1.215,
		"RightForearm": 1.215,
		"LeftHand": 0.4575,
		"RightHand": 0.4575,
		"LeftUpperLeg": 10.62,
		"RightUpperLeg": 10.62,
		"LeftLowerLeg": 3.2475,
		"RightLowerLeg": 3.2475,
		"LeftFoot": 1.0275,
		"RightFoot": 1.0275
	}
	for part_name in expected_body_masses:
		var part: RigidBody2D = astronaut.get_node_or_null(str(part_name)) as RigidBody2D
		_check(
			is_instance_valid(part) and is_equal_approx(part.mass, float(expected_body_masses[part_name])),
			"Anthropometric mass assigned to %s" % part_name
		)
	_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 75.0), "Undressed astronaut total mass is 75 kg")
	_check(is_equal_approx(float(astronaut.get("muscle_tone")), 1.0), "Astronaut starts with full active muscle tone")
	astronaut.call("set_muscle_tone", -0.5)
	_check(is_zero_approx(float(astronaut.get("muscle_tone"))), "Muscle tone clamps to passive ragdoll at zero")
	astronaut.call("set_muscle_tone", 1.5)
	_check(is_equal_approx(float(astronaut.get("muscle_tone")), 1.0), "Muscle tone clamps to full activation at one")

	var valid_joint_paths: int = 0
	var self_collision_enabled_parts: int = 0
	var world_collision_disabled_parts: int = 0
	var collision_disabled_joint_pairs: int = 0
	for child in astronaut.get_children():
		if child is RigidBody2D:
			var rigid_part: RigidBody2D = child as RigidBody2D
			if (rigid_part.collision_mask & 2) != 0:
				self_collision_enabled_parts += 1
			if (rigid_part.collision_mask & 1) == 0:
				world_collision_disabled_parts += 1
		if child is Joint2D:
			var joint: Joint2D = child as Joint2D
			if joint.get_node_or_null(joint.node_a) != null and joint.get_node_or_null(joint.node_b) != null:
				valid_joint_paths += 1
			if joint.disable_collision:
				collision_disabled_joint_pairs += 1
	_check(valid_joint_paths == 13, "All anatomical joint paths resolve")
	_check(self_collision_enabled_parts == 0, "All anatomical bodies suppress limb-to-limb collision")
	_check(world_collision_disabled_parts == 0, "All anatomical bodies still collide with world geometry")
	_check(int(astronaut.call("get_cached_inertia_count")) == 14, "Physics backend supplies SI inertia for all 14 bodies")
	_check(collision_disabled_joint_pairs == 13, "Anatomical joints retain connected-pair collision suppression")

func _test_hands_and_room(astronaut: Node, main_scene: Node) -> void:
	var left_hand: RigidBody2D = astronaut.get("left_hand") as RigidBody2D
	var right_hand: RigidBody2D = astronaut.get("right_hand") as RigidBody2D
	_check(is_instance_valid(left_hand), "Left hand body exists")
	_check(is_instance_valid(right_hand), "Right hand body exists")
	_check(is_instance_valid(right_hand) and right_hand.has_method("apply_mouse_motion"), "Scene creates relative-control hand bodies")
	_check(is_instance_valid(right_hand) and right_hand.get_script().resource_path == "res://scripts/astronaut/hand_body_014e.gd", "Scene instantiates 0.1.4e capture polling and 0.1.4d hand controls")
	if is_instance_valid(right_hand):
		var estimated_force_n: Vector2 = right_hand.call("estimate_hand_load", right_hand.global_position + Vector2(100.0, 0.0))
		_check(estimated_force_n.length() > 0.0, "Hand load estimator returns SI force for displaced target")
		_check(estimated_force_n.length() <= 3000.01, "Hand load estimator respects its 3000 N cap")
		_check((right_hand.collision_mask & 2) == 0, "Hand does not collide with other astronaut body parts")
		_check((right_hand.collision_mask & 1) != 0, "Hand retains environment collision detection")

	var room: Node = main_scene.get_node("Room")
	var start_handle: PhysicsBody2D = room.get_node_or_null("Handhold_Starting") as PhysicsBody2D
	_check(is_instance_valid(start_handle), "Room creates the starting wall handhold")
	if is_instance_valid(start_handle):
		_check(is_equal_approx(GRIP_RULES.get_strength(start_handle), 1.0), "Starting wall handhold has 100% grabbability")
		var handle_collision: CollisionShape2D = start_handle.get_child(0) as CollisionShape2D
		var handle_shape: RectangleShape2D = handle_collision.shape as RectangleShape2D if is_instance_valid(handle_collision) else null
		_check(is_instance_valid(handle_shape) and handle_shape.size.x <= 4.0 and handle_shape.size.y <= 74.0, "Handhold collider is inset from its visible size")
	var crate: PhysicsBody2D = room.get_node_or_null("CargoBox_Small") as PhysicsBody2D
	_check(is_instance_valid(crate), "Room creates a test cargo box")
	if is_instance_valid(crate):
		var crate_collision: CollisionShape2D = crate.get_child(0) as CollisionShape2D
		var crate_shape: RectangleShape2D = crate_collision.shape as RectangleShape2D if is_instance_valid(crate_collision) else null
		var crate_visual_size: Vector2 = crate.get("box_size_px")
		_check(is_instance_valid(crate_shape) and crate_shape.size.x < crate_visual_size.x and crate_shape.size.y < crate_visual_size.y, "Cargo collider is inset from the visible box shell")
	if is_instance_valid(right_hand) and is_instance_valid(crate):
		right_hand.call("set_control_active", true)
		var grabbed: bool = bool(right_hand.call("try_grab_body", crate))
		_check(grabbed, "Hand can attach to a grabbable body")
		_check(bool(right_hand.get("is_gripping")), "Successful attachment enters gripping state")
		var grip_spring: DampedSpringJoint2D = right_hand.get("grip_spring") as DampedSpringJoint2D
		_check(
			is_instance_valid(grip_spring)
			and grip_spring.get_node_or_null(grip_spring.node_a) == right_hand
			and grip_spring.get_node_or_null(grip_spring.node_b) == crate,
			"Damped grip spring connects hand to contacted object"
		)
		_check(bool(right_hand.get("is_relative_mode")), "Successful grip switches hand to relative mouse control")
		_check(right_hand.collision_layer == 0 and right_hand.collision_mask == 0, "Attached hand suppresses contact collision impulses")
		var initial_target: Vector2 = right_hand.get("control_target_world")
		right_hand.call("apply_mouse_motion", Vector2(10.0, 0.0), Vector2(100.0, 0.0), Vector2(600.0, 0.0))
		var moved_target: Vector2 = right_hand.get("control_target_world")
		_check(is_equal_approx(moved_target.x - initial_target.x, 10.0), "Relative mouse displacement moves hand target by calibrated ratio")
		var grab_sensor: Area2D = right_hand.get_node_or_null("GrabSensor") as Area2D
		var sensor_collision: CollisionShape2D = grab_sensor.get_child(0) as CollisionShape2D if is_instance_valid(grab_sensor) else null
		var sensor_circle: CircleShape2D = sensor_collision.shape as CircleShape2D if is_instance_valid(sensor_collision) else null
		_check(
			is_instance_valid(sensor_circle) and is_equal_approx(sensor_circle.radius, 13.0),
			"Capture sensor detects the object well before physical hand contact"
		)
		_check(
			is_equal_approx(HAND_BODY_014C.spring_damping_coefficient_ns_per_m_014c(0.4575, 2200.0, 0.92), 58.37470685),
			"Grip load estimation derives damping from effective mass and damping ratio"
		)
		var original_hand_position: Vector2 = right_hand.global_position
		var original_hand_velocity: Vector2 = right_hand.linear_velocity
		var original_target_velocity: Vector2 = (crate as RigidBody2D).linear_velocity
		var original_target_spin: float = (crate as RigidBody2D).angular_velocity
		right_hand.linear_velocity = Vector2.ZERO
		(crate as RigidBody2D).linear_velocity = Vector2.ZERO
		(crate as RigidBody2D).angular_velocity = 0.0
		right_hand.global_position = original_hand_position + Vector2(100.0, 0.0)
		var estimated_spring_force: float = float(right_hand.call("estimate_spring_load_n"))
		_check(is_equal_approx(estimated_spring_force, 2200.0), "Grip spring reports its calibrated one-metre extension load")
		right_hand.global_position = original_hand_position
		right_hand.linear_velocity = original_hand_velocity
		(crate as RigidBody2D).linear_velocity = original_target_velocity
		(crate as RigidBody2D).angular_velocity = original_target_spin
		right_hand.call("tick_stationary_latch", 0.20)
		right_hand.call("apply_mouse_motion", Vector2(0.4, 0.0), Vector2(4.0, 0.0), Vector2(24.0, 0.0))
		right_hand.call("apply_mouse_motion", Vector2(0.4, 0.0), Vector2(4.0, 0.0), Vector2(24.0, 0.0))
		right_hand.call("tick_stationary_latch", 0.10)
		_check(not bool(right_hand.get("is_latched")), "Several small mouse movements still reset the latch timer")
		right_hand.call("apply_mouse_motion", Vector2(1.0, 0.0), Vector2(10.0, 0.0), Vector2(60.0, 0.0))
		right_hand.call("tick_stationary_latch", 0.44)
		_check(not bool(right_hand.get("is_latched")), "Stationary input below 0.45 seconds does not latch")
		right_hand.call("tick_stationary_latch", 0.02)
		_check(bool(right_hand.get("is_latched")), "Stationary grip latches after the configured delay")
		right_hand.call("set_control_active", false)
		_check(bool(right_hand.get("is_gripping")), "Mouse release preserves a latched physical grip")
		astronaut.call("_press_hand_control", right_hand)
		_check(not bool(right_hand.get("is_latched")), "Same-button press clears a surface latch")
		_check(bool(right_hand.get("is_control_active")), "Same-button press resumes control after releasing a surface latch")
		_check(not bool(right_hand.get("is_gripping")), "Unlocking a latched grip releases its spring")
		_check(right_hand.get("grip_spring") == null, "Unlocking clears the damped grip spring")
		_check(right_hand.collision_layer == 2 and right_hand.collision_mask == 1, "Unlocking restores hand-to-world collision")
		# A free-space latch must also clear on the matching button press.
		right_hand.call("set_control_active", true)
		right_hand.call("set_control_target", right_hand.global_position + Vector2(20.0, 0.0))
		right_hand.call("latch_current_target")
		right_hand.call("set_control_active", false)
		_check(bool(right_hand.get("is_latched")) and not bool(right_hand.get("is_gripping")), "Free-space latch enters its own lock state")
		astronaut.call("_press_hand_control", right_hand)
		_check(not bool(right_hand.get("is_latched")), "Same-button press clears a free-space latch")
		_check(bool(right_hand.get("is_control_active")), "Same-button press resumes mouse control after unlatching")
		right_hand.call("set_control_active", false)
		# Exercise the left-hand path too: both mouse buttons must unlock their
		# own hand, not accidentally route through the right-hand state.
		if is_instance_valid(left_hand) and is_instance_valid(crate):
			left_hand.call("set_control_active", true)
			var left_grabbed: bool = bool(left_hand.call("try_grab_body", crate))
			_check(left_grabbed, "Left hand can establish its own surface grip")
			if left_grabbed:
				left_hand.call("latch_current_target")
				left_hand.call("set_control_active", false)
				astronaut.call("_press_hand_control", left_hand)
				_check(not bool(left_hand.get("is_latched")) and not bool(left_hand.get("is_gripping")), "Left-button press unlocks and releases the left surface latch")
				_check(bool(left_hand.get("is_control_active")), "Left-button press resumes left-hand control")
				left_hand.call("_on_grab_sensor_body_exited", crate)
				left_hand.call("set_control_active", false)
		# A free-space latch must keep checking its proximity sensor after release.
		# Disable only the hand body's physical collision for this deterministic
		# overlap check; the independent Area2D grab sensor remains active.
		right_hand.collision_layer = 0
		right_hand.collision_mask = 0
		right_hand.linear_velocity = Vector2.ZERO
		right_hand.angular_velocity = 0.0
		right_hand.set("_capture_cooldown", 0.0)
		right_hand.global_position = start_handle.global_position
		right_hand.call("set_control_target", start_handle.global_position)
		right_hand.call("latch_current_target")
		right_hand.call("set_control_active", false)
		await physics_frame
		await physics_frame
		_check(bool(right_hand.get("is_gripping")) and bool(right_hand.get("is_latched")), "Released free-space latch auto-captures an overlapping handhold")
		if bool(right_hand.get("is_latched")):
			astronaut.call("_press_hand_control", right_hand)
			right_hand.call("_on_grab_sensor_body_exited", start_handle)
		else:
			right_hand.collision_layer = 2
			right_hand.collision_mask = 1
		right_hand.call("set_control_active", false)
		# A fast approach is suppressed until the sensor exits and the user
		# deliberately moves the mouse away, preventing a delayed re-grab.
		right_hand.call("_on_grab_sensor_body_exited", crate)
		right_hand.set("_capture_cooldown", 0.0)
		right_hand.call("set_control_active", true)
		right_hand.set("latest_mouse_speed_px_s", 1800.0)
		var fast_grab: bool = bool(right_hand.call("try_grab_body", crate))
		_check(not fast_grab, "Fast approaches do not auto-capture a surface")
		_check(right_hand.get("_suppressed_capture_target") == crate, "Fast contact stays suppressed until the sensor is exited")
		right_hand.call("_on_grab_sensor_body_exited", crate)
		_check(right_hand.get("_suppressed_capture_target") == crate, "Fast approach remains suppressed after the hand bounces clear")
		right_hand.call("apply_mouse_motion", Vector2(30.0, 0.0), Vector2(30.0, 0.0), Vector2.ZERO)
		_check(right_hand.get("_suppressed_capture_target") == null, "Deliberate mouse retreat re-enables capture")
		right_hand.set("latest_mouse_speed_px_s", 0.0)
		right_hand.set("_capture_cooldown", 0.0)
		# Latching before contact must not prevent a controlled approach from
		# completing the grip when the hand reaches the proximity sensor.
		right_hand.call("set_control_target", right_hand.global_position + Vector2(12.0, 0.0))
		right_hand.call("latch_current_target")
		right_hand.call("set_control_active", false)
		var latched_before_contact: bool = bool(right_hand.call("try_grab_body", crate))
		_check(latched_before_contact, "A free-space latch can capture a surface after mouse release")
		_check(bool(right_hand.get("is_latched")) and bool(right_hand.get("is_gripping")), "Capture converts a free-space latch into a surface latch")
		var precontact_target: Vector2 = right_hand.call("get_effective_target_world")
		var latched_anchor: Vector2 = right_hand.get("grip_anchor_world")
		var surface_latch_offset: Vector2 = right_hand.get("relative_target_offset_world")
		_check(surface_latch_offset.is_zero_approx(), "Surface capture clears the old free-space latch offset")
		_check(precontact_target.distance_to(latched_anchor) < 0.01, "Surface latch target is rebased to the contacted grip anchor")
		_check(not bool(right_hand.get("is_control_active")), "Released free-space latch attaches without requiring a held mouse button")
		right_hand.call("unlock_latch")
		right_hand.call("set_control_active", false)
		# Sustained spring overload must release the grip and suppress immediate
		# auto-recapture until the hand has actually left the sensor.
		right_hand.call("_on_grab_sensor_body_exited", crate)
		right_hand.set("_capture_cooldown", 0.0)
		right_hand.call("set_control_active", true)
		var overload_grabbed: bool = bool(right_hand.call("try_grab_body", crate))
		_check(overload_grabbed, "A released hand can establish a new grip after leaving the prior contact")
		if overload_grabbed:
			var slip_test_position: Vector2 = right_hand.global_position
			var slip_test_hand_velocity: Vector2 = right_hand.linear_velocity
			var slip_test_target_velocity: Vector2 = (crate as RigidBody2D).linear_velocity
			var slip_test_target_spin: float = (crate as RigidBody2D).angular_velocity
			right_hand.linear_velocity = Vector2.ZERO
			(crate as RigidBody2D).linear_velocity = Vector2.ZERO
			(crate as RigidBody2D).angular_velocity = 0.0
			right_hand.global_position = slip_test_position + Vector2(100.0, 0.0)
			right_hand.call("_physics_process", 0.15)
			_check(not bool(right_hand.get("is_gripping")), "Sustained overload causes a grip slip")
			_check(right_hand.get("_suppressed_capture_target") == crate, "A slipped hand cannot immediately re-grab the same surface")
			right_hand.call("_on_grab_sensor_body_exited", crate)
			_check(right_hand.get("_suppressed_capture_target") == null, "Leaving proximity re-enables capture after a slip")
			right_hand.global_position = slip_test_position
			right_hand.linear_velocity = slip_test_hand_velocity
			(crate as RigidBody2D).linear_velocity = slip_test_target_velocity
			(crate as RigidBody2D).angular_velocity = slip_test_target_spin
		right_hand.call("set_control_active", false)

func _test_equipment_integration(astronaut: Node) -> void:
	astronaut.call("set_suit_equipped", true)
	await process_frame
	await physics_frame
	await physics_frame
	_check(bool(astronaut.get("suit_equipped")), "EVA equipment can be equipped")
	_check(int(astronaut.call("get_body_count")) == 14, "Equipping does not change anatomical body count")
	_check(int(astronaut.call("get_total_physics_body_count")) == 14, "Equipment adds no independent rigid bodies")
	_check(int(astronaut.call("get_equipment_joint_count")) == 0, "Equipment creates no additional physics joints")
	_check(int(astronaut.call("get_equipment_collision_shape_count")) == 2, "Suit and backpack add two torso collision shapes")

	var torso: RigidBody2D = astronaut.get("torso") as RigidBody2D
	var suit_collision: CollisionShape2D = torso.get_node_or_null("EVASuitCollision") as CollisionShape2D
	var backpack_collision: CollisionShape2D = torso.get_node_or_null("BackpackCollision") as CollisionShape2D
	_check(is_instance_valid(suit_collision), "Suit collision geometry is attached to the torso")
	_check(is_instance_valid(backpack_collision), "Backpack collision geometry is attached to the torso")
	_check(is_instance_valid(backpack_collision) and backpack_collision.position.y < 0.0, "Backpack collision geometry is on the upper-torso/neck side")
	_check(is_instance_valid(suit_collision) and suit_collision.get_parent() == torso, "Suit collision shape shares torso rigid-body motion")
	_check(is_instance_valid(backpack_collision) and backpack_collision.get_parent() == torso, "Backpack collision shape shares torso rigid-body motion")

	_check(is_equal_approx(torso.mass, 146.219888685), "Torso absorbs suit and backpack mass")
	_check(is_equal_approx(float(astronaut.call("get_equipment_mass_kg")), 113.624888685), "EVA equipment mass is 113.6 kg")
	_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 188.624888685), "Equipped astronaut total mass is 188.6 kg")
	_check(torso.center_of_mass_mode == RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM, "Equipped torso uses explicit combined centre of mass")
	var expected_com: Vector2 = Vector2(0.0, -0.170074)
	var actual_com: Vector2 = astronaut.call("get_equipment_center_of_mass_m")
	_check(actual_com.is_equal_approx(expected_com), "Combined centre of mass accounts for backpack position")
	_check(actual_com.y < 0.0, "Backpack shifts combined centre of mass toward the neck")
	_check(
		is_equal_approx(PHYSICS_UNITS.engine_inertia_to_kg_m2(torso.inertia), 9.7475353),
		"Combined torso inertia includes garment and offset backpack"
	)
	_check(int(astronaut.call("get_cached_inertia_count")) == 14, "Integrated equipment does not add inertia-bearing rigid bodies")

	astronaut.call("set_suit_equipped", false)
	await process_frame
	await physics_frame
	await physics_frame
	_check(not bool(astronaut.get("suit_equipped")), "EVA equipment can be removed")
	_check(int(astronaut.call("get_total_physics_body_count")) == 14, "Removing equipment preserves the 14-body rig")
	_check(int(astronaut.call("get_equipment_collision_shape_count")) == 0, "Removing equipment frees attached collision shapes")
	_check(is_equal_approx(torso.mass, 32.595), "Removing equipment restores the original torso mass")
	_check(torso.center_of_mass_mode == RigidBody2D.CENTER_OF_MASS_MODE_AUTO, "Removing equipment restores automatic centre of mass")
	_check(is_zero_approx(torso.inertia), "Removing equipment restores automatic inertia")
	_check(is_equal_approx(float(astronaut.call("get_equipment_mass_kg")), 0.0), "Unequipped equipment mass returns to zero")
	_check(is_equal_approx(float(astronaut.call("get_total_mass_kg")), 75.0), "Removing equipment restores 75 kg total mass")

func _test_render_hierarchy(astronaut: Node) -> void:
	var expected_order: PackedStringArray = PackedStringArray([
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
		"RightUpperLeg", "RightLowerLeg", "RightFoot"
	])
	var actual_order: PackedStringArray = ASTRONAUT_RIG_014B.get_leg_render_order()
	_check(actual_order == expected_order, "Complete right leg renders over every element of the left leg")
	var torso: RigidBody2D = astronaut.get("torso") as RigidBody2D
	var head: RigidBody2D = astronaut.get("head") as RigidBody2D
	_check(torso.global_rotation < 0.0, "Neutral torso retains a slight chest-down pitch")
	_check(head.global_position.y < torso.global_position.y, "Head and neck remain on the upper side of the torso")

func _test_hud(astronaut: Node, main_scene: Node) -> void:
	var debug_panel: Control = main_scene.get_node_or_null("HUD/PhysicsCalibrationPanel") as Control
	_check(is_instance_valid(debug_panel), "F3 calibration panel exists")
	if is_instance_valid(debug_panel):
		_check(not debug_panel.visible, "Calibration panel starts hidden")
		astronaut.call("toggle_debug")
		_check(debug_panel.visible, "F3 debug signal opens calibration panel")
		astronaut.call("toggle_debug")
		_check(not debug_panel.visible, "F3 debug signal closes calibration panel")

func _test_si_units_and_anthropometry() -> void:
	_check(is_equal_approx(PHYSICS_UNITS.meters_to_pixels(1.0), 100.0), "SI scale maps one metre to 100 pixels")
	_check(is_equal_approx(PHYSICS_UNITS.pixels_to_meters(250.0), 2.5), "Pixel distances convert back to metres")
	_check(
		PHYSICS_UNITS.newtons_to_engine_force(Vector2.RIGHT * 10.0).is_equal_approx(Vector2.RIGHT * 1000.0),
		"10 N converts to the correct engine force scale"
	)
	_check(
		PHYSICS_UNITS.newton_seconds_to_engine_impulse(Vector2.RIGHT * 2.0).is_equal_approx(Vector2.RIGHT * 200.0),
		"Impulse converts using the metre-to-pixel scale"
	)
	_check(is_equal_approx(PHYSICS_UNITS.newton_meters_to_engine_torque(1.0), 10000.0), "1 N*m converts to engine torque units")
	_check(is_equal_approx(PHYSICS_UNITS.engine_inertia_to_kg_m2(10000.0), 1.0), "Engine inertia converts to kg*m^2")
	_check(is_equal_approx(float(HUMAN_MASS.total_profile_mass()), 75.0), "de Leva segment fractions sum to 100% of reference human mass")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("upper_arm", 2)), 2.0325), "Upper-arm fraction is assigned in full per side")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("forearm", 2)), 1.215), "Forearm fraction is assigned in full per side")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("hand", 2)), 0.4575), "Hand fraction is assigned in full per side")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("thigh", 2)), 10.62), "Thigh fraction is assigned in full per side")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("shank", 2)), 3.2475), "Shank fraction is assigned in full per side")
	_check(is_equal_approx(float(HUMAN_MASS.segment_mass("foot", 2)), 1.0275), "Foot fraction is assigned in full per side")

func _test_kick_calibration() -> void:
	_check(is_equal_approx(ASTRONAUT_RIG_014B.kick_torque_for_charge_014b(0.0), 45.0), "Kick charge clamps to 45 N*m minimum extension torque")
	_check(is_equal_approx(ASTRONAUT_RIG_014B.kick_torque_for_charge_014b(0.75), 135.0), "Maximum kick charge reaches 135 N*m extension torque")
	_check(
		ASTRONAUT_RIG_014B.kick_torque_for_charge_014b(0.4) > ASTRONAUT_RIG_014B.kick_torque_for_charge_014b(0.1),
		"Longer kick charge produces greater extension torque"
	)
	var hip_max_left: float = ASTRONAUT_RIG_014B.kick_hip_relative_target_014b(Vector2.RIGHT, 0.0)
	var hip_max_right: float = ASTRONAUT_RIG_014B.kick_hip_relative_target_014b(Vector2.LEFT, 0.0)
	var hip_neutral: float = ASTRONAUT_RIG_014B.kick_hip_relative_target_014b(Vector2.DOWN, 0.0)
	_check(is_equal_approx(hip_max_left, deg_to_rad(-38.0)), "Kick hip target clamps to negative anatomical limit")
	_check(is_equal_approx(hip_max_right, deg_to_rad(38.0)), "Kick hip target clamps to positive anatomical limit")
	_check(is_zero_approx(hip_neutral), "Straight extension target aligns with a down-screen leg")

func _test_input_controller_calibration() -> void:
	_check(
		ASTRONAUT_RIG_014C.arm_effort_for_distance_014c(0.8, 0.95)
		> ASTRONAUT_RIG_014C.arm_effort_for_distance_014c(0.1, 0.95),
		"Arm effort increases with cursor-to-hand distance"
	)
	_check(
		ASTRONAUT_RIG_014C.arm_effort_for_distance_014c(0.0, 0.95) >= 0.14,
		"Arm controller retains a low minimum holding effort"
	)
	_check(
		ASTRONAUT_RIG_014C.stationary_input_should_latch_014c(0.45),
		"Stationary input reaching 0.45 s can latch"
	)
	_check(
		not ASTRONAUT_RIG_014C.stationary_input_should_latch_014c(0.44),
		"Motion before 0.45 s does not satisfy the 0.45 s latch timer"
	)
	_check(
		ASTRONAUT_RIG_014C.kick_push_direction_from_surface_normal_014c(Vector2.UP).is_equal_approx(Vector2.DOWN),
		"Kick direction pushes into the surface opposite its outward normal"
	)
	_check(HAND_BODY_014C.can_capture_approach_014c(1350.0), "Approach speed at the capture limit is accepted")
	_check(not HAND_BODY_014C.can_capture_approach_014c(1350.1), "Approach speed above the capture limit is rejected")
	_check(
		is_zero_approx(ASTRONAUT_RIG_014D.kick_hip_relative_target_014d(Vector2.DOWN, 0.0)),
		"Kick leg target aligns with the neutral downward extension direction"
	)
	_check(
		absf(ASTRONAUT_RIG_014D.kick_hip_relative_target_014d(Vector2.LEFT, 0.0)) <= deg_to_rad(68.0) + 0.0001,
		"Kick hip target respects the temporary expanded joint range"
	)
	_check(
		ASTRONAUT_RIG_014D.is_kick_aim_aligned_014d(Vector2.UP, Vector2.DOWN),
		"Kick accepts an aim direction that sends the astronaut away from the contact surface"
	)
	_check(
		not ASTRONAUT_RIG_014D.is_kick_aim_aligned_014d(Vector2.DOWN, Vector2.DOWN),
		"Kick rejects an aim direction into the contact surface"
	)
	_check(
		is_equal_approx(ASTRONAUT_RIG_014D.kick_torque_for_charge_014d(0.75), 220.0),
		"Fully charged articulated kick reaches its configured 220 N*m motor torque"
	)

func _test_two_bone_ik() -> void:
	var forward_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(30.0, 0.0), 20.0, 20.0, 1.0)
	_check(not forward_solution.is_empty(), "Two-bone IK returns a solution for valid segment lengths")
	if not forward_solution.is_empty():
		var elbow: Vector2 = forward_solution["elbow"]
		var solved_target: Vector2 = forward_solution["target"]
		_check(is_equal_approx(elbow.length(), 20.0), "IK elbow remains one upper-arm length from shoulder")
		_check(elbow.distance_to(solved_target) <= 20.01, "IK elbow remains within lower-arm reach")
	var mirrored_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(30.0, 0.0), 20.0, 20.0, -1.0)
	if not forward_solution.is_empty() and not mirrored_solution.is_empty():
		_check(forward_solution["elbow"].y * mirrored_solution["elbow"].y < 0.0, "Bend sign mirrors elbow solution")
	else:
		_check(false, "Bend sign mirrors elbow solution")
	var extended_solution: Dictionary = TWO_BONE_IK.solve(Vector2.ZERO, Vector2(500.0, 0.0), 20.0, 20.0, 1.0)
	_check(not extended_solution.is_empty() and extended_solution["target"].length() < 40.0, "IK clamps targets beyond maximum arm reach")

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
	var strong_surface: StaticBody2D = StaticBody2D.new()
	strong_surface.add_to_group("grabbable")
	strong_surface.set_meta("grip_strength", 1.0)
	_check(GRIP_RULES.can_grab(strong_surface), "Strong tagged surface is grabbable")
	_check(is_equal_approx(GRIP_RULES.get_strength(strong_surface), 1.0), "Grip strength reads metadata")
	var weak_surface: StaticBody2D = StaticBody2D.new()
	weak_surface.add_to_group("grabbable")
	weak_surface.set_meta("grip_strength", 0.02)
	_check(not GRIP_RULES.can_grab(weak_surface), "Near-zero grip strength is rejected")
	var untagged_surface: StaticBody2D = StaticBody2D.new()
	_check(not GRIP_RULES.can_grab(untagged_surface), "Untagged body is not grabbable")
	var clamped_surface: StaticBody2D = StaticBody2D.new()
	clamped_surface.add_to_group("grabbable")
	clamped_surface.set_meta("grip_strength", 1.5)
	_check(is_equal_approx(GRIP_RULES.get_strength(clamped_surface), 1.0), "Grip strength is clamped to one")
	_check(GRIP_RULES.get_break_force(1.0) > GRIP_RULES.get_break_force(0.25), "Stronger surfaces tolerate greater applied force")
	var ordinary_surface: StaticBody2D = StaticBody2D.new()
	_check(is_equal_approx(GRIP_RULES_014C.get_strength(ordinary_surface), 0.35), "Ordinary physical surfaces receive default grip strength")
	_check(GRIP_RULES_014C.can_grab(ordinary_surface), "Ordinary physical surfaces are automatically grabbable")
	var excluded_surface: StaticBody2D = StaticBody2D.new()
	excluded_surface.add_to_group("ungrabbable")
	_check(is_zero_approx(GRIP_RULES_014C.get_strength(excluded_surface)), "Explicitly ungrabbable surfaces remain excluded")
	_check(
		2200.0 * 1.25 > GRIP_RULES_014C.get_break_force(1.0),
		"Maximum permitted spring extension can overload even a full-strength grip"
	)
	ordinary_surface.free()
	excluded_surface.free()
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

func _print_result_and_quit() -> void:
	if _failures == 0:
		print("\nRESULT: PASS — %d assertions, 0 failures." % _assertions)
	else:
		printerr("\nRESULT: FAIL — %d assertions, %d failures." % [_assertions, _failures])
	quit(_failures)
