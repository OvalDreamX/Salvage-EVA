extends SceneTree

const RigScene: PackedScene = preload("res://scenes/astronaut/astronaut_rig.tscn")
const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const Units = preload("res://scripts/physics/physics_units.gd")
const Profile = preload("res://scripts/physics/anthropometry_profile.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_unit_conversions()
	_test_anthropometry_profile()
	await _test_rig_scene()
	await _test_test_environment()
	print("\nSALVAGE-EVA v0.1.2 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_unit_conversions() -> void:
	_check_close("1 m = 100 px", Units.meters_to_pixels(1.0), 100.0)
	_check_close("250 px = 2.5 m", Units.pixels_to_meters(250.0), 2.5)
	_check_close("1.2 m/s = 120 px/s", Units.meters_per_second_to_pixels_per_second(1.2), 120.0)
	_check_close("120 px/s = 1.2 m/s", Units.pixels_per_second_to_meters_per_second(120.0), 1.2)
	_check_close("10 N = 1000 engine force units", Units.newtons_to_engine_force(10.0), 1000.0)
	_check_close("1 N*m = 10000 engine torque units", Units.newton_meters_to_engine_torque(1.0), 10000.0)
	_check_close("1 kg*m^2 = 10000 engine inertia units", Units.kg_m2_to_engine_inertia(1.0), 10000.0)

func _test_anthropometry_profile() -> void:
	var profile = Profile.new()
	profile.human_mass_kg = 75.0
	profile.human_height_m = 1.75
	profile.real_eva_suit_mass_kg = 145.0
	profile.fictional_suit_mass_ratio = 0.75
	profile.suit_mass_enabled = true

	var human_fractions: float = 0.0
	for category in Profile.HUMAN_SEGMENT_MASS_FRACTIONS:
		human_fractions += float(Profile.HUMAN_SEGMENT_MASS_FRACTIONS[category]) * _fraction_multiplicity(String(category))
	_check_close("Composite human segment mass fractions sum to 100%", human_fractions, 1.0)

	var suit_fractions: float = 0.0
	for category in Profile.SUIT_SEGMENT_MASS_FRACTIONS:
		suit_fractions += float(Profile.SUIT_SEGMENT_MASS_FRACTIONS[category]) * _fraction_multiplicity(String(category))
	_check_close("Fictional suit segment mass fractions sum to 100%", suit_fractions, 1.0)

	var human_masses: Dictionary = profile.get_human_segment_mass_breakdown()
	var suit_masses: Dictionary = profile.get_suit_segment_mass_breakdown()
	_check_close("Human segment masses sum to 75 kg", _sum_values(human_masses), 75.0)
	_check_close("Suit segment masses sum to 108.75 kg", _sum_values(suit_masses), 108.75)
	_check_close("Combined segment masses sum to 183.75 kg", _sum_values(profile.get_segment_mass_breakdown()), 183.75)
	_check_close("Torso human mass follows composite proportion", float(human_masses["torso"]), 32.265)
	_check_close("Torso suit mass follows weighted distribution", float(suit_masses["torso"]), 63.075)
	_check_close("Torso COM fraction uses shoulder-to-hip orientation", profile.get_segment_center_of_mass_fraction("torso"), 0.5051)
	_check_close("Upper arm COM fraction is loaded", profile.get_segment_center_of_mass_fraction("left_upper_arm"), 0.5763)
	_check_close("Forearm COM fraction is loaded", profile.get_segment_center_of_mass_fraction("right_forearm"), 0.45665)
	_check_close("Hand COM fraction uses wrist-to-hand orientation", profile.get_segment_center_of_mass_fraction("left_hand"), 0.7687)
	profile.suit_mass_enabled = false
	_check_close("Disabling suit mass returns 75 kg", _sum_values(profile.get_segment_mass_breakdown()), 75.0)

func _fraction_multiplicity(category: String) -> float:
	if category in ["head_neck", "torso"]:
		return 1.0
	return 2.0

func _sum_values(values: Dictionary) -> float:
	var total: float = 0.0
	for value in values.values():
		total += float(value)
	return total

func _test_rig_scene() -> void:
	var rig: Node2D = RigScene.instantiate() as Node2D
	root.add_child(rig)
	await process_frame

	_check("Rig reports no construction error", String(rig.call("get_build_error")) == "")
	_check("Rig creates PhysicsBodies container", rig.has_node("PhysicsBodies"))
	_check("Rig creates Joints container", rig.has_node("Joints"))
	_check("Rig creates JointControllers container", rig.has_node("JointControllers"))
	_check("Rig contains 14 independent rigid bodies", int(rig.call("get_body_count")) == 14)
	_check("Rig contains 13 pin joints", int(rig.call("get_joint_count")) == 13)
	_check("Rig contains one servo per joint", int(rig.call("get_servo_count")) == 13)
	_check_close("Equipped rig mass is 183.75 kg", float(rig.call("get_total_mass_kg")), 183.75)
	_check_close("1.75m profile applies correct geometry scale", float(rig.call("get_height_scale")), 1.75 / 1.27)

	var bodies: Array = rig.get_node("PhysicsBodies").get_children()
	var all_bodies_valid: bool = true
	var all_centers_of_mass_custom: bool = true
	for child in bodies:
		if not (child is RigidBody2D):
			all_bodies_valid = false
			all_centers_of_mass_custom = false
			continue
		var body: RigidBody2D = child as RigidBody2D
		all_bodies_valid = all_bodies_valid and body.has_node("CollisionShape2D")
		all_bodies_valid = all_bodies_valid and body.mass > 0.0
		all_bodies_valid = all_bodies_valid and is_zero_approx(body.gravity_scale)
		all_bodies_valid = all_bodies_valid and body.collision_layer == 1
		all_bodies_valid = all_bodies_valid and body.collision_mask == 6
		all_bodies_valid = all_bodies_valid and body.can_sleep == false
		all_centers_of_mass_custom = all_centers_of_mass_custom and body.center_of_mass_mode == RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	_check("Every segment has a shape, positive mass, zero gravity and self-collision exclusion", all_bodies_valid)
	_check("All segment bodies use explicit anatomical local center-of-mass offsets", all_centers_of_mass_custom)

	var head: RigidBody2D = rig.call("get_body", "head_neck") as RigidBody2D
	_check_close("Head geometry scales to the 1.75m reference height", head.position.y, -37.5 * 1.75 / 1.27)
	_check("Combined head/neck COM uses centered approximation", is_zero_approx(head.center_of_mass.length()))
	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	_check("Torso COM uses corrected trunk/pelvis reference offset", not is_zero_approx(torso.center_of_mass.y))

	var joints_valid: bool = true
	for child in rig.get_node("Joints").get_children():
		if not (child is PinJoint2D):
			joints_valid = false
			continue
		var joint: PinJoint2D = child as PinJoint2D
		joints_valid = joints_valid and not joint.node_a.is_empty() and not joint.node_b.is_empty()
		# Native PinJoint2D angular limits are intentionally disabled; the servo
		# owns the soft range to avoid relying on a reported engine defect.
		joints_valid = joints_valid and not joint.angular_limit_enabled
		joints_valid = joints_valid and joint.disable_collision
		joints_valid = joints_valid and joint.get_node_or_null(joint.node_a) is RigidBody2D
		joints_valid = joints_valid and joint.get_node_or_null(joint.node_b) is RigidBody2D
	_check("All 13 pin joints connect two rigid bodies without native angular-limit dependency", joints_valid)

	var servos_valid: bool = true
	for joint_id in ["neck", "left_shoulder", "right_shoulder", "left_elbow", "right_elbow", "left_wrist", "right_wrist", "left_hip", "right_hip", "left_knee", "right_knee", "left_ankle", "right_ankle"]:
		var servo: Node = rig.call("get_servo", String(joint_id)) as Node
		if not is_instance_valid(servo):
			servos_valid = false
			continue
		var servo_state: Dictionary = servo.call("get_debug_state")
		servos_valid = servos_valid and bool(servo_state["enabled"])
		servos_valid = servos_valid and float(servo_state["maximum_torque_nm"]) > 0.0
		servos_valid = servos_valid and float(servo_state["minimum_angle_offset_rad"]) < float(servo_state["maximum_angle_offset_rad"])
	_check("Each joint has one enabled torque-limited PD servo with a soft range", servos_valid)

	var left_elbow_servo: Node = rig.call("get_servo", "left_elbow") as Node
	var elbow_state: Dictionary = left_elbow_servo.call("get_debug_state")
	left_elbow_servo.call("set_target_angle_offset", deg_to_rad(200.0))
	elbow_state = left_elbow_servo.call("get_debug_state")
	_check_close(
		"Servo clamps requested elbow target to its soft angular range",
		float(elbow_state["target_angle_offset_rad"]),
		float(elbow_state["maximum_angle_offset_rad"])
	)
	left_elbow_servo.call("set_target_angle_offset", 0.0)

	var left_forearm: RigidBody2D = rig.call("get_body", "left_forearm") as RigidBody2D
	var right_forearm: RigidBody2D = rig.call("get_body", "right_forearm") as RigidBody2D
	_check("Left forearm is a separate physical body", is_instance_valid(left_forearm))
	_check("Right forearm is a separate physical body", is_instance_valid(right_forearm))

	rig.call("set_suit_mass_enabled", false)
	_check_close("Runtime suit toggle updates all segment masses to 75 kg", float(rig.call("get_total_mass_kg")), 75.0)
	rig.call("set_suit_mass_enabled", true)
	_check_close("Runtime suit toggle restores 183.75 kg", float(rig.call("get_total_mass_kg")), 183.75)

	var initial_transforms: Dictionary = {}
	for child in bodies:
		var body: RigidBody2D = child as RigidBody2D
		initial_transforms[body.name] = {"position": body.global_position, "rotation": body.global_rotation}
	for frame_index in range(120):
		await physics_frame

	var max_displacement: float = 0.0
	var max_rotation_change: float = 0.0
	var max_linear_speed: float = 0.0
	var max_angular_speed: float = 0.0
	for child in bodies:
		var body: RigidBody2D = child as RigidBody2D
		var initial: Dictionary = initial_transforms[body.name]
		max_displacement = maxf(max_displacement, body.global_position.distance_to(initial["position"]))
		max_rotation_change = maxf(max_rotation_change, absf(wrapf(body.global_rotation - float(initial["rotation"]), -PI, PI)))
		max_linear_speed = maxf(max_linear_speed, body.linear_velocity.length())
		max_angular_speed = maxf(max_angular_speed, absf(body.angular_velocity))
	_check("Neutral rig remains position-stable for 120 physics frames (max px: %.3f)" % max_displacement, max_displacement < 5.0)
	_check("Neutral rig remains rotation-stable for 120 physics frames (max rad: %.4f)" % max_rotation_change, max_rotation_change < 0.2)
	_check("Neutral rig has bounded linear velocity (max px/s: %.3f)" % max_linear_speed, max_linear_speed < 20.0)
	_check("Neutral rig has bounded angular velocity (max rad/s: %.4f)" % max_angular_speed, max_angular_speed < 0.5)

	rig.queue_free()
	await process_frame

func _test_test_environment() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	_check("Main test environment instantiates", is_instance_valid(environment.get_node_or_null("AstronautRig")))
	_check("Main scene includes the fixed handhold", is_instance_valid(environment.get_node_or_null("FixedHandhold")))
	var handhold: StaticBody2D = environment.get_node("FixedHandhold") as StaticBody2D
	_check("Handhold uses environment collision layer and astronaut-compatible mask", handhold.collision_layer == 2 and handhold.collision_mask == 5)

	var expected_cargo: Dictionary = {"Cargo10": 10.0, "Cargo30": 30.0, "Cargo75": 75.0, "Cargo150": 150.0}
	var cargo_valid: bool = true
	for cargo_name in expected_cargo:
		var cargo: RigidBody2D = environment.get_node_or_null(String(cargo_name)) as RigidBody2D
		if not is_instance_valid(cargo):
			cargo_valid = false
			continue
		cargo_valid = cargo_valid and is_equal_approx(cargo.mass, float(expected_cargo[cargo_name]))
		cargo_valid = cargo_valid and is_zero_approx(cargo.gravity_scale)
		cargo_valid = cargo_valid and cargo.collision_layer == 4 and cargo.collision_mask == 7
	_check("Test environment contains zero-g cargo bodies at 10, 30, 75 and 150 kg", cargo_valid)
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
