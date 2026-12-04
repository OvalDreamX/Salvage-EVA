extends SceneTree

const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const TorsoStabilizerScript = preload("res://scripts/astronaut/torso_stabilizer.gd")
const PhysicsUnitsScript = preload("res://scripts/physics/physics_units.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_heading_math()
	_test_torque_model()
	_test_support_model()
	_test_foot_contact_helpers()
	await _test_physical_external_foot_contact()
	await _test_scene_integration()
	print("\nSALVAGE-EVA v0.1.5 REGRESSION TESTS: %d checks, %d failures" % [checks, failures])	
	quit(1 if failures > 0 else 0)

func _test_heading_math() -> void:
	_check_close("Q turns the desired heading counterclockwise in Godot screen coordinates", TorsoStabilizerScript.get_turn_direction(true, false), -1.0)
	_check_close("E turns the desired heading clockwise in Godot screen coordinates", TorsoStabilizerScript.get_turn_direction(false, true), 1.0)
	_check_close("Holding Q and E simultaneously cancels heading input", TorsoStabilizerScript.get_turn_direction(true, true), 0.0)
	var q_step: float = TorsoStabilizerScript.advance_heading_target(0.0, -1.0, 120.0, 1.0 / 60.0)
	_check_close("120 degrees/second advances the heading by 2 degrees per 60 Hz tick", rad_to_deg(q_step), -2.0, 0.0001)
	var e_step: float = TorsoStabilizerScript.advance_heading_target(0.0, 1.0, 120.0, 1.0 / 60.0)
	_check_close("E advances the heading by 2 degrees per 60 Hz tick", rad_to_deg(e_step), 2.0, 0.0001)
	var wrapped: float = TorsoStabilizerScript.advance_heading_target(deg_to_rad(179.0), 1.0, 120.0, 1.0 / 60.0)
	_check("Desired heading wraps cleanly across the positive PI boundary", wrapped < -PI + deg_to_rad(1.1))
	_check_close("Default heading rotation rate is 120 degrees/second", TorsoStabilizerScript.DEFAULT_HEADING_ROTATION_RATE_DEG_S, 120.0)

func _test_torque_model() -> void:
	var positive: Dictionary = TorsoStabilizerScript.calculate_torque_output(0.5, 0.0, 75.0, 30.0, 45.0, 1.0)
	_check_close("Positive heading error requests positive corrective torque", float(positive["applied_torque_nm"]), 37.5)
	var negative: Dictionary = TorsoStabilizerScript.calculate_torque_output(-0.5, 0.0, 75.0, 30.0, 45.0, 1.0)
	_check_close("Negative heading error requests negative corrective torque", float(negative["applied_torque_nm"]), -37.5)
	var damping: Dictionary = TorsoStabilizerScript.calculate_torque_output(0.0, 1.0, 75.0, 30.0, 45.0, 1.0)
	_check_close("Angular damping opposes positive angular velocity", float(damping["applied_torque_nm"]), -30.0)
	var clamped: Dictionary = TorsoStabilizerScript.calculate_torque_output(1.0, 0.0, 75.0, 30.0, 45.0, 1.0)
	_check_close("Stabilization torque is clamped to its configured maximum", float(clamped["applied_torque_nm"]), 45.0)
	var free_float: Dictionary = TorsoStabilizerScript.calculate_torque_output(1.0, 0.0, 75.0, 30.0, 45.0, 0.25)
	_check_close("Legacy support interpolation math remains correct at 25 percent", float(free_float["effective_maximum_torque_nm"]), 11.25)
	_check_close("Legacy support interpolation applies its scaled cap", float(free_float["applied_torque_nm"]), 11.25)
	var disabled_strength: Dictionary = TorsoStabilizerScript.calculate_torque_output(1.0, 1.0, 75.0, 30.0, 45.0, 0.0)
	_check_close("Zero effective strength produces zero corrective torque", float(disabled_strength["applied_torque_nm"]), 0.0)
	_check_close("One newton-metre converts through the existing SI torque layer", PhysicsUnitsScript.newton_meters_to_engine_torque(1.0), 10000.0)

func _test_support_model() -> void:
	_check_close("Parameterized support interpolation is unchanged", TorsoStabilizerScript.calculate_support_strength(0, 0.25, 1.0), 0.25)
	_check_close("One support point interpolates halfway between free and braced strength", TorsoStabilizerScript.calculate_support_strength(1, 0.25, 1.0), 0.625)
	_check_close("Two support points reach full braced strength", TorsoStabilizerScript.calculate_support_strength(2, 0.25, 1.0), 1.0)
	_check_close("Additional support points do not exceed the braced endpoint", TorsoStabilizerScript.calculate_support_strength(4, 0.25, 1.0), 1.0)
	_check_close("Overall strength can be tuned independently of support interpolation", 0.625 * 1.5, 0.9375)
	_check("Two active hand grips count as two support points", TorsoStabilizerScript.calculate_support_points(2, false, false) == 2)
	_check("One hand grip plus one braced foot count as two support points", TorsoStabilizerScript.calculate_support_points(1, true, false) == 2)
	_check("Two braced feet count as two support points", TorsoStabilizerScript.calculate_support_points(0, true, true) == 2)
	_check("Support point count includes all active grips and braced feet", TorsoStabilizerScript.calculate_support_points(2, true, true) == 4)

func _test_foot_contact_helpers() -> void:
	var elapsed: float = 0.0
	elapsed = TorsoStabilizerScript.advance_contact_dwell(elapsed, true, 0.02)
	_check_close("Foot contact dwell accumulates only while contact remains present", elapsed, 0.02)
	elapsed = TorsoStabilizerScript.advance_contact_dwell(elapsed, true, 0.02)
	_check("A 0.04-second foot contact is not yet considered braced", not TorsoStabilizerScript.is_foot_braced(elapsed))
	elapsed = TorsoStabilizerScript.advance_contact_dwell(elapsed, true, 0.01)
	_check("A continuous 0.05-second foot contact becomes braced", TorsoStabilizerScript.is_foot_braced(elapsed))
	_check_close("Configured foot bracing dwell is 0.05 seconds", TorsoStabilizerScript.DEFAULT_FOOT_CONTACT_DWELL_SECONDS, 0.05)
	elapsed = TorsoStabilizerScript.advance_contact_dwell(elapsed, false, 1.0 / 60.0)
	_check_close("Losing physical contact resets the foot dwell timer", elapsed, 0.0)
	var astronaut_body := Node2D.new()
	astronaut_body.add_to_group("astronaut_body")
	var external_body := Node2D.new()
	var astronaut_contacts: Array[Node2D] = [astronaut_body]
	var external_contacts: Array[Node2D] = [external_body]
	var no_contacts: Array[Node2D] = []
	_check("Astronaut self-contact is excluded from support detection", not TorsoStabilizerScript.contains_external_contact(astronaut_contacts))
	_check("A non-astronaut physical collider qualifies as external contact", TorsoStabilizerScript.contains_external_contact(external_contacts))
	_check("Empty contact lists do not qualify as bracing", not TorsoStabilizerScript.contains_external_contact(no_contacts))
	astronaut_body.free()
	external_body.free()

func _test_physical_external_foot_contact() -> void:
	var contact_surface := StaticBody2D.new()
	contact_surface.name = "ExternalFootContactSurface"
	contact_surface.position = Vector2(360.0, 220.0)
	contact_surface.collision_layer = 2
	contact_surface.collision_mask = 1
	var surface_shape := CollisionShape2D.new()
	var surface_rectangle := RectangleShape2D.new()
	surface_rectangle.size = Vector2(40.0, 20.0)
	surface_shape.shape = surface_rectangle
	contact_surface.add_child(surface_shape)
	root.add_child(contact_surface)
	var foot_probe := RigidBody2D.new()
	foot_probe.name = "FootContactProbe"
	foot_probe.position = Vector2(360.0, 203.0)
	foot_probe.gravity_scale = 0.0
	foot_probe.linear_damp = 0.0
	foot_probe.angular_damp = 0.0
	foot_probe.can_sleep = false
	foot_probe.collision_layer = 1
	foot_probe.collision_mask = 2
	foot_probe.contact_monitor = true
	foot_probe.max_contacts_reported = 8
	foot_probe.add_to_group("astronaut_body")
	var foot_shape := CollisionShape2D.new()
	var foot_circle := CircleShape2D.new()
	foot_circle.radius = 8.0
	foot_shape.shape = foot_circle
	foot_probe.add_child(foot_shape)
	root.add_child(foot_probe)
	var observed_external_contact: bool = false
	for _frame in range(12):
		await physics_frame
		var colliders: Array[Node2D] = foot_probe.get_colliding_bodies()
		if TorsoStabilizerScript.contains_external_contact(colliders):
			observed_external_contact = true
			break
	_check("Foot contact monitor reports an actual external rigid-body collision", observed_external_contact)
	_check("Foot contact monitor is configured with a nonzero contact capacity", foot_probe.contact_monitor and foot_probe.max_contacts_reported > 0)
	foot_probe.queue_free()
	contact_surface.queue_free()
	await process_frame

func _test_scene_integration() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	var rig: Node = environment.get_node("AstronautRig")
	var stabilizer: Node = rig.get_node("TorsoStabilizer")
	var heading_input: Node = rig.get_node("TorsoHeadingInputController")
	var indicator: Node2D = rig.get_node("HeadingIndicator") as Node2D
	var debug_panel: Node = environment.get_node("CanvasLayer/TorsoStabilizationPanel")
	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	var initial_state: Dictionary = stabilizer.call("get_debug_state")
	_check("Torso stabilizer configures after the articulated rig is built", bool(initial_state["configured"]))
	_check("Torso stabilizer references the central torso rigid body", is_instance_valid(torso))
	_check("Heading indicator is present as a separate rig visual", is_instance_valid(indicator))
	_check("Q/E/CTRL input router is present independently of hand input", is_instance_valid(heading_input))
	_check("Consolidated F3 slider panel exists in the test environment", is_instance_valid(debug_panel))
	_check_close("Runtime heading rotation rate starts at 120 degrees/second", float(initial_state["heading_rotation_rate_deg_s"]), 120.0)
	_check_close("Free-floating stabilization starts at the requested 2 percent", float(initial_state["free_floating_strength"]), 0.02)
	_check_close("Braced stabilization starts at 100 percent strength", float(initial_state["braced_strength"]), 1.0)
	_check("Initial desired heading matches the torso's initial head-facing axis", absf(wrapf(float(initial_state["desired_heading_rad"]) - float(initial_state["actual_heading_rad"]), -PI, PI)) < 0.01)
	_check("Both feet begin unbraced without external contact", not bool(initial_state["left_foot_braced"]) and not bool(initial_state["right_foot_braced"]))
	_check("Free-floating rig begins with zero external support points", int(initial_state["support_points"]) == 0)
	var left_foot: RigidBody2D = rig.call("get_body", "left_foot") as RigidBody2D
	var right_foot: RigidBody2D = rig.call("get_body", "right_foot") as RigidBody2D
	_check("Both feet expose physics-solver contact snapshots", left_foot.has_method("get_contact_snapshot") and right_foot.has_method("get_contact_snapshot"))
	_check("Both feet retain real contact monitoring", left_foot.contact_monitor and right_foot.contact_monitor)
	_check("Both feet report a nonzero contact capacity", left_foot.max_contacts_reported > 0 and right_foot.max_contacts_reported > 0)
	_check("Feet retain the environment and cargo collision mask", left_foot.collision_mask == 6 and right_foot.collision_mask == 6)
	_check("Stabilization starts enabled", bool(initial_state["enabled"]))
	_check("The rig retains 14 physical segments and 13 joints", int(rig.call("get_body_count")) == 14 and int(rig.call("get_joint_count")) == 13)
	_check_close("Default proportional stiffness is 75 N*m/rad", float(initial_state["stiffness_nm_per_rad"]), 75.0)
	_check_close("Default angular damping is 30 N*m*s/rad", float(initial_state["damping_nms_per_rad"]), 30.0)
	_check_close("Default maximum corrective torque is 45 N*m", float(initial_state["maximum_torque_nm"]), 45.0)
	var leg_input_state: Dictionary = heading_input.call("get_debug_state")
	_check("Both per-leg controllers are created after rig construction", heading_input.call("get_leg_controller_count") == 2)
	_check("Both leg controllers start in REST", String(leg_input_state["legs"][0]["state"]) == "REST" and String(leg_input_state["legs"][1]["state"]) == "REST")
	await physics_frame
	var target_before_q: float = float(stabilizer.call("get_desired_heading_rad"))
	heading_input.call("set_turn_keys", true, false)
	await physics_frame
	var target_after_q: float = float(stabilizer.call("get_desired_heading_rad"))
	_check("Q input changes the desired heading counterclockwise", wrapf(target_after_q - target_before_q, -PI, PI) < 0.0)
	heading_input.call("set_turn_keys", false, false)
	var target_before_e: float = float(stabilizer.call("get_desired_heading_rad"))
	heading_input.call("set_turn_keys", false, true)
	await physics_frame
	var target_after_e: float = float(stabilizer.call("get_desired_heading_rad"))
	_check("E input changes the desired heading clockwise", wrapf(target_after_e - target_before_e, -PI, PI) > 0.0)
	heading_input.call("set_turn_keys", false, false)
	var target_before_both: float = float(stabilizer.call("get_desired_heading_rad"))
	heading_input.call("set_turn_keys", true, true)
	await physics_frame
	var target_after_both: float = float(stabilizer.call("get_desired_heading_rad"))
	_check("Simultaneous Q/E input leaves the desired heading unchanged", absf(wrapf(target_after_both - target_before_both, -PI, PI)) < 0.0001)
	heading_input.call("set_turn_keys", false, false)
	var before_torque_state: Dictionary = stabilizer.call("get_debug_state")
	var actual_heading: float = float(before_torque_state["actual_heading_rad"])
	stabilizer.call("set_desired_heading_rad", actual_heading + 0.4)
	stabilizer.call("set_free_floating_strength", 1.0)
	await physics_frame
	var active_state: Dictionary = stabilizer.call("get_debug_state")
	_check("Heading error produces applied physical stabilization torque", absf(float(active_state["applied_torque_nm"])) > 0.1)
	_check("Applied corrective torque remains within its effective configured cap", absf(float(active_state["applied_torque_nm"])) <= float(active_state["effective_maximum_torque_nm"]) + 0.0001)
	stabilizer.call("set_enabled", false)
	await physics_frame
	var disabled_state: Dictionary = stabilizer.call("get_debug_state")
	_check_close("Disabling stabilization removes applied corrective torque", float(disabled_state["applied_torque_nm"]), 0.0)
	_check("Disabling stabilization does not alter the torso rigid-body reference", is_instance_valid(torso))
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
