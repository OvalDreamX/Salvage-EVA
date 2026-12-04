extends SceneTree

const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const GripForceModel = preload("res://scripts/grip/grip_force_model.gd")
const Units = preload("res://scripts/physics/physics_units.gd")
const HandInputControllerScript = preload("res://scripts/astronaut/hand_input_controller.gd")
const HandContactBodyScript = preload("res://scripts/grip/hand_contact_body.gd")
const HandGripControllerScript = preload("res://scripts/grip/hand_grip_controller.gd")
const MockArmControllerScript = preload("res://versions/v0.1.4/tests/mock_arm_controller.gd")
const GrabbableSurfaceScript = preload("res://scripts/grip/grabbable_surface.gd")


var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_grip_force_model()
	_test_mouse_coordinate_conversion()
	_test_capture_cursor_reference()
	_test_grip_target_offset_preservation()
	await _test_physical_contact_collection()
	await _test_rig_and_test_environment()
	print("\nSALVAGE-EVA v0.1.4 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_grip_force_model() -> void:
	var spring_only: Vector2 = GripForceModel.calculate_spring_damper_force_n(
		Vector2(100.0, 0.0), Vector2.ZERO, 1800.0, 90.0
	)
	_check_close("100 px spring error represents 1 m and yields 1800 N", spring_only.x, 1800.0)
	_check_close("Spring-only force has no unintended perpendicular component", spring_only.y, 0.0)

	var damping_only: Vector2 = GripForceModel.calculate_spring_damper_force_n(
		Vector2.ZERO, Vector2(100.0, 0.0), 1800.0, 90.0
	)
	_check_close("100 px/s relative speed represents 1 m/s and yields 90 N damping", damping_only.x, 90.0)

	var combined: Vector2 = GripForceModel.calculate_spring_damper_force_n(
		Vector2(100.0, 0.0), Vector2(0.0, 100.0), 1800.0, 90.0
	)
	_check_close("Spring and damping terms combine independently on X", combined.x, 1800.0)
	_check_close("Relative velocity contributes damping on Y", combined.y, 90.0)

	var clamped: Vector2 = GripForceModel.clamp_force_n(Vector2(500.0, 0.0), 390.0)
	_check_close("Grip force clamps to the 390 N reference", clamped.length(), 390.0)
	var below_limit: Vector2 = GripForceModel.clamp_force_n(Vector2(120.0, 40.0), 390.0)
	_check("Grip force below limit is not artificially amplified", below_limit.is_equal_approx(Vector2(120.0, 40.0)))

	var elapsed: float = 0.0
	for _step in range(4):
		elapsed = GripForceModel.update_overload_elapsed(elapsed, 391.0, 390.0, 1.0 / 60.0)
	_check_close("Four 60 Hz overload steps remain below the 0.08 s grace period", elapsed, 4.0 / 60.0, 0.00001)
	_check("Four overload steps do not yet reach the configured grace period", elapsed < 0.08)
	elapsed = GripForceModel.update_overload_elapsed(elapsed, 391.0, 390.0, 1.0 / 60.0)
	_check("Fifth continuous overload step reaches the 0.08 s grace period", elapsed >= 0.08)
	elapsed = GripForceModel.update_overload_elapsed(elapsed, 389.0, 390.0, 1.0 / 60.0)
	_check_close("Overload timer resets when force demand returns below the limit", elapsed, 0.0)
	_check_close("Newton-to-engine force conversion uses 100 px/m", GripForceModel.newtons_to_engine_force(Vector2(10.0, -2.0)).x, Units.newtons_to_engine_force(10.0))
	_check_close("Newton-to-engine force conversion preserves vector Y", GripForceModel.newtons_to_engine_force(Vector2(10.0, -2.0)).y, Units.newtons_to_engine_force(-2.0))

func _test_mouse_coordinate_conversion() -> void:
	var viewport_scale := Transform2D(Vector2(0.8, 0.0), Vector2(0.0, 0.8), Vector2.ZERO)
	var canvas_scale := Transform2D(Vector2(1.5, 0.0), Vector2(0.0, 1.5), Vector2.ZERO)
	var converted: Vector2 = HandInputControllerScript.screen_delta_to_world(
		Vector2(80.0, -40.0), viewport_scale, canvas_scale
	)
	_check_close("Captured mouse deltas account for viewport stretch and canvas scale (X)", converted.x, 66.6666667, 0.0001)
	_check_close("Captured mouse deltas account for viewport stretch and canvas scale (Y)", converted.y, -33.3333333, 0.0001)

func _test_capture_cursor_reference() -> void:
	var fallback := Vector2(90.0, 70.0)
	var records: Array = [
		{"side": "left", "is_gripped": false, "desired_hand_target_world": Vector2(10.0, 20.0)},
		{"side": "right", "is_gripped": true, "desired_hand_target_world": Vector2(240.0, 150.0)}
	]
	var reference: Vector2 = HandInputControllerScript.choose_capture_cursor_reference(records, fallback)
	_check("First cursor capture aligns the virtual cursor with the first gripping hand", reference.is_equal_approx(Vector2(240.0, 150.0)))
	var no_grips: Vector2 = HandInputControllerScript.choose_capture_cursor_reference([], fallback)
	_check("Cursor reference falls back safely when no grip record exists", no_grips.is_equal_approx(fallback))

func _test_grip_target_offset_preservation() -> void:
	var target := Node2D.new()
	target.position = Vector2(120.0, 80.0)
	target.rotation = deg_to_rad(35.0)
	var anchor_local := Vector2(4.0, -3.0)
	var initial_offset_local := Vector2(-5.0, 2.0)
	var zero_delta: Vector2 = HandGripControllerScript.calculate_desired_grip_point_world(
		target, anchor_local, initial_offset_local, Vector2.ZERO
	)
	var expected_initial: Vector2 = target.to_global(anchor_local + initial_offset_local)
	_check("Grip acquisition preserves the hand's existing distal-point offset", zero_delta.is_equal_approx(expected_initial))
	var relative_delta := Vector2(8.0, -6.0)
	var displaced: Vector2 = HandGripControllerScript.calculate_desired_grip_point_world(
		target, anchor_local, initial_offset_local, relative_delta
	)
	_check("Relative mouse displacement is added in world coordinates", displaced.is_equal_approx(expected_initial + relative_delta))
	target.rotation += deg_to_rad(20.0)
	var rotated: Vector2 = HandGripControllerScript.calculate_desired_grip_point_world(
		target, anchor_local, initial_offset_local, relative_delta
	)
	var expected_rotated: Vector2 = target.to_global(anchor_local + initial_offset_local) + relative_delta
	_check("Grip-point offset follows target rotation while mouse delta stays world-relative", rotated.is_equal_approx(expected_rotated))
	target.free()

func _test_physical_contact_collection() -> void:
	var contact_target := StaticBody2D.new()
	contact_target.name = "ContactProbeTarget"
	contact_target.position = Vector2(300.0, 200.0)
	contact_target.collision_layer = 2
	contact_target.collision_mask = 1
	var target_shape := CollisionShape2D.new()
	var target_rectangle := RectangleShape2D.new()
	target_rectangle.size = Vector2(40.0, 20.0)
	target_shape.shape = target_rectangle
	contact_target.add_child(target_shape)
	var grabbable_surface: Node = GrabbableSurfaceScript.new()
	grabbable_surface.name = "GrabbableSurface"
	grabbable_surface.set("grip_strength_multiplier", 1.0)
	contact_target.add_child(grabbable_surface)
	root.add_child(contact_target)

	var contact_probe := RigidBody2D.new()
	contact_probe.set_script(HandContactBodyScript)
	contact_probe.name = "ContactProbeHand"
	contact_probe.position = Vector2(300.0, 184.0)
	contact_probe.gravity_scale = 0.0
	contact_probe.linear_damp = 0.0
	contact_probe.angular_damp = 0.0
	contact_probe.can_sleep = false
	contact_probe.collision_layer = 1
	contact_probe.collision_mask = 2
	contact_probe.contact_monitor = true
	contact_probe.max_contacts_reported = 8
	contact_probe.set_meta("distal_local", Vector2(0.0, -6.0))
	contact_probe.set_meta("collision_radius_px", 8.0)
	var probe_shape := CollisionShape2D.new()
	var probe_circle := CircleShape2D.new()
	probe_circle.radius = 8.0
	probe_shape.shape = probe_circle
	contact_probe.add_child(probe_shape)
	var probe_sensor := Area2D.new()
	probe_sensor.name = "GripProximitySensor"
	probe_sensor.collision_layer = 0
	probe_sensor.collision_mask = 2
	probe_sensor.monitoring = true
	var sensor_shape := CollisionShape2D.new()
	var sensor_circle := CircleShape2D.new()
	sensor_circle.radius = 10.0
	sensor_shape.shape = sensor_circle
	probe_sensor.add_child(sensor_shape)
	contact_probe.add_child(probe_sensor)
	root.add_child(contact_probe)

	var grip_test_rig := Node2D.new()
	root.add_child(grip_test_rig)
	var mock_arm: Node = MockArmControllerScript.new()
	grip_test_rig.add_child(mock_arm)
	var grip_controller: Node = HandGripControllerScript.new()
	grip_controller.call("configure", grip_test_rig, "left", contact_probe, probe_sensor, mock_arm, 390.0)
	grip_test_rig.add_child(grip_controller)
	grip_controller.call("set_input_held", true, false)

	# Contact records are a per-physics-step snapshot, not a persistent contact history.
	# Sample every step and retain the first observed real contact. The solver may resolve
	# the initial overlap and the hand may leave contact after the grip is acquired, so
	# checking only the final frame creates a timing-dependent false failure.
	var observed_contact_records: Array = []
	for _frame in range(12):
		await physics_frame
		var frame_records: Array = contact_probe.call("get_contact_records")
		if observed_contact_records.is_empty() and not frame_records.is_empty():
			observed_contact_records = frame_records.duplicate(true)
		if not observed_contact_records.is_empty() and bool(grip_controller.call("is_gripped")):
			break
	var records: Array = observed_contact_records
	_check("Hand contact recorder observes a real rigid-body contact during the physics sweep", records.size() > 0)
	if not records.is_empty():
		var first_record: Dictionary = records[0]
		_check("Contact recorder identifies the colliding physics body", first_record.get("collider") == contact_target)
		_check("Contact recorder supplies a finite contact point", Vector2(first_record.get("world_position", Vector2.INF)).is_finite())
	_check("Physical contact with a grabbable surface enters GRIPPED", bool(grip_controller.call("is_gripped")))
	_check("Acquired grip references the actual contacted physics body", grip_controller.call("get_target_body") == contact_target)
	_check("Grip acquisition sends the preserved distal target to the arm controller", int(mock_arm.get("target_update_count")) > 0)
	var acquired_state: Dictionary = grip_controller.call("get_debug_state")
	var initial_grip_target: Vector2 = Vector2(acquired_state["desired_hand_target_world"])
	_check("Relative displacement starts at zero on physical contact", Vector2(acquired_state["relative_mouse_displacement_world"]).is_zero_approx())
	grip_controller.call("add_relative_mouse_delta", Vector2(10.0, -5.0))
	var moved_state: Dictionary = grip_controller.call("get_debug_state")
	_check("Post-contact mouse displacement accumulates independently", Vector2(moved_state["relative_mouse_displacement_world"]).is_equal_approx(Vector2(10.0, -5.0)))
	_check("Desired distal grip target follows the accumulated mouse delta", Vector2(moved_state["desired_hand_target_world"]).is_equal_approx(initial_grip_target + Vector2(10.0, -5.0)))
	grip_controller.call("add_relative_mouse_delta", Vector2(2.0, 3.0))
	var accumulated_state: Dictionary = grip_controller.call("get_debug_state")
	_check("Relative mouse displacement accumulates rather than replacing prior motion", Vector2(accumulated_state["relative_mouse_displacement_world"]).is_equal_approx(Vector2(12.0, -2.0)))
	grip_controller.call("set_input_held", false, false)
	_check("Releasing the mouse button detaches the test grip", not bool(grip_controller.call("is_gripped")))
	contact_probe.queue_free()
	if is_instance_valid(contact_target):
		contact_target.queue_free()
	grip_test_rig.queue_free()
	await process_frame

func _test_rig_and_test_environment() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	for _frame in range(6):
		await physics_frame

	var rig: Node = environment.get_node("AstronautRig")
	_check("Articulated astronaut rig still has 14 physical bodies", int(rig.call("get_body_count")) == 14)
	_check("Articulated astronaut rig still has 13 physical joints", int(rig.call("get_joint_count")) == 13)
	_check("Both independent arm controllers remain present", int(rig.call("get_arm_controller_count")) == 2)
	_check("Two independent grip controllers are constructed", int(rig.call("get_grip_controller_count")) == 2)
	var right_grip_for_independence: Node = rig.call("get_hand_grip_controller", "right") as Node
	_check("Both grip controllers begin independently in REST", String(right_grip_for_independence.call("get_state_name")) == "REST")
	_check_close("Relative mouse sensitivity starts at 0.10", float(rig.call("get_mouse_sensitivity")), 0.10)

	var starter_handle: StaticBody2D = environment.get_node("StarterHandle") as StaticBody2D
	var starter_surface: Node = starter_handle.get_node("GrabbableSurface")
	_check("Starter handle exists in the initial test scene", is_instance_valid(starter_handle))
	_check("Starter handle is enabled for gripping", bool(starter_surface.call("is_grabbable")))
	_check_close("Starter handle has 100% grabbability", float(starter_surface.call("get_grip_strength_multiplier")), 1.0)

	var left_arm_lengths: Dictionary = rig.call("get_arm_link_lengths_px", "left")
	var left_arm_state: Dictionary = (rig.call("get_arm_controller", "left") as Node).call("get_debug_state")
	var shoulder_world: Vector2 = Vector2(left_arm_state["shoulder_world"])
	var handle_distance: float = shoulder_world.distance_to(starter_handle.global_position)
	_check("Starter handle lies inside the left arm's maximum reach", handle_distance < float(left_arm_lengths["total"]))
	var left_head: RigidBody2D = rig.call("get_body", "head_neck") as RigidBody2D
	var left_outward: Vector2 = Vector2.UP.rotated(left_head.global_rotation).rotated(-PI * 0.5)
	var handle_direction: Vector2 = (starter_handle.global_position - shoulder_world).normalized()
	var handle_arc_error: float = absf(wrapf(handle_direction.angle() - left_outward.angle(), -PI, PI))
	_check("Starter handle is inside the left arm's 200-degree reach sector", handle_arc_error <= deg_to_rad(100.0))
	var torso_body: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	_check("Starter handle is not placed inside the torso origin", starter_handle.global_position.distance_to(torso_body.global_position) > 20.0)

	var left_hand: RigidBody2D = rig.call("get_body", "left_hand") as RigidBody2D
	var right_hand: RigidBody2D = rig.call("get_body", "right_hand") as RigidBody2D
	_check("Left hand records physics contact points", left_hand.has_method("get_contact_records"))
	_check("Right hand records physics contact points", right_hand.has_method("get_contact_records"))
	_check("Hand contact monitoring is enabled", left_hand.contact_monitor and right_hand.contact_monitor)
	_check("Hand contact buffers have a positive configured capacity", left_hand.max_contacts_reported > 0 and right_hand.max_contacts_reported > 0)

	var left_sensor: Area2D = left_hand.get_node("GripProximitySensor") as Area2D
	var right_sensor: Area2D = right_hand.get_node("GripProximitySensor") as Area2D
	_check("Both hands have proximity sensors", is_instance_valid(left_sensor) and is_instance_valid(right_sensor))
	_check("Proximity sensors do not generate physical collision layers", left_sensor.collision_layer == 0 and right_sensor.collision_layer == 0)
	_check("Proximity sensors detect environment and cargo layers", left_sensor.collision_mask == 6 and right_sensor.collision_mask == 6)
	var left_sensor_shape: CircleShape2D = left_sensor.get_node("ProximityShape").shape as CircleShape2D
	_check("Proximity sensor is larger than physical hand collision", left_sensor_shape.radius > float(left_hand.get_meta("collision_radius_px")))

	for cargo_name in ["Cargo10", "Cargo30", "Cargo75", "Cargo150", "FixedHandhold", "StarterHandle"]:
		var cargo_body: PhysicsBody2D = environment.get_node(cargo_name) as PhysicsBody2D
		var cargo_surface: Node = cargo_body.get_node("GrabbableSurface")
		_check("%s has an enabled 100%% grabbable surface" % cargo_name, bool(cargo_surface.call("is_grabbable")) and is_equal_approx(float(cargo_surface.call("get_grip_strength_multiplier")), 1.0))

	var left_grip: Node = rig.call("get_hand_grip_controller", "left") as Node
	_check("Left hand starts in REST state", String(left_grip.call("get_state_name")) == "REST")
	_check("A hand cannot grip merely because an input controller exists", not bool(left_grip.call("is_gripped")))
	left_grip.call("set_input_held", true, false)
	_check("LMB hand command enters REACHING state", String(left_grip.call("get_state_name")) == "REACHING")
	_check("Reaching without a contact does not create a grip", not bool(left_grip.call("is_gripped")))
	left_grip.call("set_input_held", false, false)
	_check("Normal release returns the hand controller to REST", String(left_grip.call("get_state_name")) == "REST")
	left_grip.call("set_input_held", true, true)
	_check("Shift-click enters forced-release block state", String(left_grip.call("get_state_name")) == "FORCE_RELEASED")
	_check("Forced release blocks reacquisition until button release", bool(left_grip.call("is_blocked_until_release")))
	left_grip.call("set_input_held", false, false)
	_check("Button release clears the forced-release block", not bool(left_grip.call("is_blocked_until_release")))

	var sensitivity: float = float(rig.call("get_mouse_sensitivity"))
	rig.call("set_mouse_sensitivity", 0.23)
	_check_close("Debug sensitivity API updates the runtime sensitivity", float(rig.call("get_mouse_sensitivity")), 0.23)
	rig.call("set_mouse_sensitivity", sensitivity)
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
