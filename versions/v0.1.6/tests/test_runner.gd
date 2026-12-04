extends SceneTree

const TestEnvironmentScene: PackedScene = preload("res://scenes/test_environment.tscn")
const JointServoScript = preload("res://scripts/physics/joint_servo_controller.gd")
const TorsoStabilizerScript = preload("res://scripts/astronaut/torso_stabilizer.gd")
const LegControllerScript = preload("res://scripts/astronaut/leg_controller.gd")
const LegInputControllerScript = preload("res://scripts/astronaut/torso_heading_input_controller.gd")
const FootContactBodyScript = preload("res://scripts/astronaut/foot_contact_body.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_servo_modes()
	_test_leg_selection()
	_test_leg_bend_and_rearm()
	_test_contact_alignment()
	_test_default_stabilization()
	await _test_physical_contact_snapshot()
	await _test_runtime_integration()
	print("\nSALVAGE-EVA v0.1.6 TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_servo_modes() -> void:
	var active: Dictionary = JointServoScript.calculate_mode_output(20.0, 12.0, true, 0.5, 0.25)
	_check_close("Active motor output uses the muscle-force multiplier", float(active["requested_torque_nm"]), 10.0)
	_check_close("Active motor torque capacity also scales with muscle force", float(active["maximum_torque_nm"]), 6.0)
	_check_close("Active mode clamps against its scaled torque capacity", float(active["applied_torque_nm"]), 6.0)
	var rest: Dictionary = JointServoScript.calculate_mode_output(20.0, 12.0, false, 0.5, 0.25)
	_check_close("Rest mode ignores muscle force and uses passive resistance", float(rest["requested_torque_nm"]), 5.0)
	_check_close("Rest mode torque capacity uses only passive resistance", float(rest["maximum_torque_nm"]), 3.0)
	var zero_muscle: Dictionary = JointServoScript.calculate_mode_output(20.0, 12.0, true, 0.0, 1.0)
	_check_close("Zero muscle force removes active motor torque", float(zero_muscle["applied_torque_nm"]), 0.0)
	var zero_rest: Dictionary = JointServoScript.calculate_mode_output(20.0, 12.0, false, 2.0, 0.0)
	_check_close("Zero rest resistance removes passive restorative torque", float(zero_rest["applied_torque_nm"]), 0.0)

func _test_leg_selection() -> void:
	var forward: Vector2 = Vector2.UP
	var centered: Array[String] = LegInputControllerScript.choose_leg_sides(Vector2.UP * 100.0, forward, 50.0, 40.0)
	_check("A target on the head-forward axis activates both legs", centered.size() == 2 and centered.has("left") and centered.has("right"))
	var inside_cone: Vector2 = Vector2.UP.rotated(deg_to_rad(14.0)) * 100.0
	var inside: Array[String] = LegInputControllerScript.choose_leg_sides(inside_cone, forward, 100.0, 1.0)
	_check("A target within the plus/minus 15-degree cone activates both legs", inside.size() == 2)
	var outside_cone: Vector2 = Vector2.UP.rotated(deg_to_rad(16.0)) * 100.0
	var outside_left: Array[String] = LegInputControllerScript.choose_leg_sides(outside_cone, forward, 1.0, 10.0)
	_check("A target outside the cone selects only the best-positioned leg", outside_left.size() == 1 and outside_left[0] == "left")
	var outside_right: Array[String] = LegInputControllerScript.choose_leg_sides(outside_cone, forward, 10.0, 1.0)
	_check("Best-leg selection respects the lower reachable-target cost", outside_right.size() == 1 and outside_right[0] == "right")
	var zero_target: Array[String] = LegInputControllerScript.choose_leg_sides(Vector2.ZERO, forward, 4.0, 9.0)
	_check("A cursor at torso center resolves to both legs instead of an undefined aim", zero_target.size() == 2)
	var visible_cursor: Vector2 = Vector2(120.0, 80.0)
	var captured_cursor: Vector2 = Vector2(900.0, 450.0)
	_check("Uncaptured leg aim uses the visible world cursor", LegInputControllerScript.resolve_shared_cursor(visible_cursor, {"mouse_captured": false, "virtual_cursor_world": captured_cursor}) == visible_cursor)
	_check("Captured leg aim follows the hand system's virtual cursor", LegInputControllerScript.resolve_shared_cursor(visible_cursor, {"mouse_captured": true, "virtual_cursor_world": captured_cursor}) == captured_cursor)

func _test_leg_bend_and_rearm() -> void:
	_check("Left leg bends outward when aiming forward", LegControllerScript.bend_sign_for_aim("left", Vector2.UP, 0.0) < 0.0)
	_check("Right leg bends outward when aiming forward", LegControllerScript.bend_sign_for_aim("right", Vector2.UP, 0.0) > 0.0)
	_check("Left leg bends outward when aiming backward", LegControllerScript.bend_sign_for_aim("left", Vector2.DOWN, 0.0) > 0.0)
	_check("Right leg bends outward when aiming backward", LegControllerScript.bend_sign_for_aim("right", Vector2.DOWN, 0.0) < 0.0)

	var controller: Node = LegControllerScript.new()
	root.add_child(controller)
	controller.set("_requires_input_release", true)
	controller.call("set_aim_input", true, Vector2(100.0, 100.0))
	var held_state: Dictionary = controller.call("get_debug_state")
	_check("A completed kick cannot rearm while CTRL remains held", not bool(held_state["input_active"]) and String(held_state["state"]) == "REST")
	controller.call("set_aim_input", false, Vector2.ZERO)
	_check("Releasing CTRL clears the one-kick latch", not bool(controller.get("_requires_input_release")))
	controller.free()

func _test_contact_alignment() -> void:
	var approach: Vector2 = Vector2.RIGHT
	_check("A normal aligned with the leg approach is accepted", LegControllerScript.is_contact_alignment_valid(Vector2.LEFT, approach))
	_check("A slightly awkward 45-degree contact remains accepted", LegControllerScript.is_contact_alignment_valid(Vector2.from_angle(deg_to_rad(135.0)), approach))
	_check("A 60-degree oblique contact remains inside the forgiving tolerance", LegControllerScript.is_contact_alignment_valid(Vector2.from_angle(deg_to_rad(120.0)), approach))
	_check("A clearly sideways 70-degree edge contact is rejected", not LegControllerScript.is_contact_alignment_valid(Vector2.from_angle(deg_to_rad(110.0)), approach))
	_check("A zero-length contact normal cannot be considered kick-ready", not LegControllerScript.is_contact_alignment_valid(Vector2.ZERO, approach))
	var contact: Vector2 = Vector2(300.0, 200.0)
	var push_direction: Vector2 = Vector2.UP
	var push_target: Vector2 = LegControllerScript.make_push_target(contact, push_direction, 24.0)
	_check_close("Physical push target moves 24 pixels into the contacted surface", push_target.distance_to(contact), 24.0)
	_check("Push target lies opposite the reaction direction", push_target.y > contact.y)

func _test_default_stabilization() -> void:
	_check_close("Free-floating stabilization default is 2 percent", TorsoStabilizerScript.DEFAULT_FREE_FLOATING_STRENGTH, 0.02)
	_check_close("Braced stabilization remains 100 percent by default", TorsoStabilizerScript.DEFAULT_BRACED_STRENGTH, 1.0)
	_check_close("Overall stabilization remains 100 percent by default", TorsoStabilizerScript.DEFAULT_OVERALL_STRENGTH, 1.0)

func _test_physical_contact_snapshot() -> void:
	var contact_surface := StaticBody2D.new()
	contact_surface.name = "FootSnapshotSurface"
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
	foot_probe.name = "FootSnapshotProbe"
	foot_probe.position = Vector2(360.0, 203.0)
	foot_probe.gravity_scale = 0.0
	foot_probe.linear_damp = 0.0
	foot_probe.angular_damp = 0.0
	foot_probe.can_sleep = false
	foot_probe.collision_layer = 1
	foot_probe.collision_mask = 2
	foot_probe.contact_monitor = true
	foot_probe.max_contacts_reported = 8
	foot_probe.set_script(FootContactBodyScript)
	var foot_shape := CollisionShape2D.new()
	var foot_circle := CircleShape2D.new()
	foot_circle.radius = 8.0
	foot_shape.shape = foot_circle
	foot_probe.add_child(foot_shape)
	root.add_child(foot_probe)
	var observed: Array[Dictionary] = []
	for _frame in range(20):
		await physics_frame
		observed = foot_probe.call("get_contact_snapshot")
		if not observed.is_empty():
			break
	_check("Foot callback records an actual external physics contact", not observed.is_empty())
	if not observed.is_empty():
		var record: Dictionary = observed[0]
		var collider_object: Object = record.get("collider") as Object
		_check("Contact snapshot includes the external collider reference", collider_object != null and is_instance_valid(collider_object))
		_check("Contact snapshot includes a world-space point", Vector2(record.get("contact_world", Vector2.ZERO)).x > 0.0)
		_check("Contact snapshot includes a normalized world-space normal", absf(Vector2(record.get("normal_world", Vector2.ZERO)).length() - 1.0) < 0.05)
		_check("Contact snapshot records contact impulse", record.has("impulse_world"))
	foot_probe.queue_free()
	contact_surface.queue_free()
	await process_frame

func _test_runtime_integration() -> void:
	var environment: Node2D = TestEnvironmentScene.instantiate() as Node2D
	root.add_child(environment)
	await process_frame
	await physics_frame
	var rig: Node = environment.get_node("AstronautRig")
	var input_router: Node = rig.get_node("TorsoHeadingInputController")
	var left_leg: Node = input_router.call("get_leg_controller", "left") as Node
	var right_leg: Node = input_router.call("get_leg_controller", "right") as Node
	var left_foot: RigidBody2D = rig.call("get_body", "left_foot") as RigidBody2D
	var right_foot: RigidBody2D = rig.call("get_body", "right_foot") as RigidBody2D
	_check("Both articulated leg controllers are instantiated", input_router.call("get_leg_controller_count") == 2)
	_check("Left foot has physics-solver contact recording", left_foot.has_method("get_contact_snapshot"))
	_check("Right foot has physics-solver contact recording", right_foot.has_method("get_contact_snapshot"))
	var left_leg_initial_state: Dictionary = left_leg.call("get_debug_state")
	var right_leg_initial_state: Dictionary = right_leg.call("get_debug_state")
	_check("Both leg controllers start retracted in REST", String(left_leg_initial_state["state"]) == "REST" and String(right_leg_initial_state["state"]) == "REST")
	_check("The base rig still contains exactly 14 bodies and 13 joints", int(rig.call("get_body_count")) == 14 and int(rig.call("get_joint_count")) == 13)
	var shoulder_servo: Node = rig.call("get_servo", "left_shoulder") as Node
	var hip_servo: Node = rig.call("get_servo", "left_hip") as Node
	var right_hip_servo: Node = rig.call("get_servo", "right_hip") as Node
	_check("An idle arm starts in passive REST mode", String(shoulder_servo.call("get_debug_state")["control_mode"]) == "REST")
	rig.call("set_arm_reaching", "left", true)
	await physics_frame
	_check("Reaching switches the arm servos to ACTIVE mode", String(shoulder_servo.call("get_debug_state")["control_mode"]) == "ACTIVE")
	rig.call("set_arm_reaching", "left", false)
	await physics_frame
	_check("Releasing arm reach returns its servos to REST mode", String(shoulder_servo.call("get_debug_state")["control_mode"]) == "REST")

	var torso: RigidBody2D = rig.call("get_body", "torso") as RigidBody2D
	var hand_input: Node = rig.get_node("HandInputController")
	# Freeze the input controller's cursor-follow process and simulate the captured
	# cursor data that the hand controller normally owns after a grip.
	hand_input.set_process(false)
	hand_input.set("_mouse_captured", true)
	var virtual_aim: Vector2 = torso.global_position + Vector2.UP * 250.0
	hand_input.set("_virtual_cursor_world", virtual_aim)
	input_router.set("_ctrl_held", true)
	await physics_frame
	var left_leg_aim_state: Dictionary = left_leg.call("get_debug_state")
	var right_leg_aim_state: Dictionary = right_leg.call("get_debug_state")
	_check("CTRL on the head-forward axis activates both leg controllers", String(left_leg_aim_state["state"]) in ["ALIGN", "PROBE"] and String(right_leg_aim_state["state"]) in ["ALIGN", "PROBE"])
	_check("Leg activation places both hip motors in ACTIVE mode", String(hip_servo.call("get_debug_state")["control_mode"]) == "ACTIVE" and String(right_hip_servo.call("get_debug_state")["control_mode"]) == "ACTIVE")
	# Probe in unobstructed space: the leg must not generate a kick without
	# solver-reported external contact, even after the full probe interval.
	rig.call("set_arm_reaching", "left", true)
	for _frame in range(32):
		await physics_frame
	var left_no_contact: Dictionary = left_leg.call("get_debug_state")
	var right_no_contact: Dictionary = right_leg.call("get_debug_state")
	_check("Both legs may probe freely without entering KICK_READY or PUSH_OFF", String(left_no_contact["state"]) in ["PROBE", "ALIGN"] and String(right_no_contact["state"]) in ["PROBE", "ALIGN"])
	_check("Hand reaching remains active while both legs are probing", String(shoulder_servo.call("get_debug_state")["control_mode"]) == "ACTIVE")
	_check("Leg muscles remain active during the independent hand interaction", String(hip_servo.call("get_debug_state")["control_mode"]) == "ACTIVE")
	rig.call("set_arm_reaching", "left", false)
	input_router.set("_ctrl_held", false)
	await physics_frame
	var left_leg_cancel_state: Dictionary = left_leg.call("get_debug_state")
	var right_leg_cancel_state: Dictionary = right_leg.call("get_debug_state")
	_check("Releasing CTRL before readiness begins RETRACT", String(left_leg_cancel_state["state"]) == "RETRACT" and String(right_leg_cancel_state["state"]) == "RETRACT")
	for _frame in range(30):
		await physics_frame
	var left_leg_rest_state: Dictionary = left_leg.call("get_debug_state")
	var right_leg_rest_state: Dictionary = right_leg.call("get_debug_state")
	_check("Cancelled leg actions return to REST", String(left_leg_rest_state["state"]) == "REST" and String(right_leg_rest_state["state"]) == "REST")
	_check("Completed retraction returns leg motors to passive mode", String(hip_servo.call("get_debug_state")["control_mode"]) == "REST")
	hand_input.set("_mouse_captured", false)
	hand_input.set_process(true)

	var panel: Control = environment.get_node("CanvasLayer/TorsoStabilizationPanel") as Control
	_check("A single consolidated F3 panel is present", is_instance_valid(panel))
	_check("Consolidated F3 panel starts hidden", not panel.visible)
	_check("F3 interface contains no CheckBox controls", not _contains_node_type(panel, "CheckBox"))
	_check("F3 interface exposes nine sliders", _count_node_type(panel, "HSlider") == 9)
	var panel_sliders: Dictionary = panel.get("_sliders")
	var muscle_slider: HSlider = panel_sliders.get("Muscle force") as HSlider
	var rest_slider: HSlider = panel_sliders.get("Rest joint resistance") as HSlider
	muscle_slider.value = 1.5
	rest_slider.value = 0.5
	_check_close("Muscle force slider updates every joint servo's active multiplier", float(shoulder_servo.call("get_debug_state")["muscle_force_multiplier"]), 1.5)
	_check_close("Rest resistance slider updates every joint servo's passive multiplier", float(shoulder_servo.call("get_debug_state")["rest_joint_resistance_multiplier"]), 0.5)
	_check_close("Leg servos receive the same global active multiplier", float(hip_servo.call("get_debug_state")["muscle_force_multiplier"]), 1.5)
	var stabilizer: Node = rig.get_node("TorsoStabilizer")
	_check_close("Runtime stabilization starts at two percent free-floating strength", float(stabilizer.call("get_debug_state")["free_floating_strength"]), 0.02)
	_check("The previous hand input controller remains functional and present", is_instance_valid(rig.get_node("TorsoHeadingInputController")) and rig.has_method("get_input_debug_state"))
	environment.queue_free()
	await process_frame

func _contains_node_type(node: Node, type_name: String) -> bool:
	if node.get_class() == type_name:
		return true
	for child in node.get_children():
		if _contains_node_type(child, type_name):
			return true
	return false

func _count_node_type(node: Node, type_name: String) -> int:
	var count: int = 1 if node.get_class() == type_name else 0
	for child in node.get_children():
		count += _count_node_type(child, type_name)
	return count

func _check(label: String, condition: bool) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _check_close(label: String, actual: float, expected: float, tolerance: float = 0.0001) -> void:
	_check(label, absf(actual - expected) <= tolerance)
