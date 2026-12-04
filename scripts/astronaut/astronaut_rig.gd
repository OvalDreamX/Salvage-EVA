class_name AstronautRig
extends Node2D
## Builds the articulated, zero-gravity 14-body astronaut rig.
## Physics bodies are children of a stationary container, never of one another.

const JointServoScript = preload("res://scripts/physics/joint_servo_controller.gd")
const RigDebugOverlayScript = preload("res://scripts/astronaut/rig_debug_overlay.gd")
const ArmControllerScript = preload("res://scripts/astronaut/arm_controller.gd")
const HandInputControllerScript = preload("res://scripts/astronaut/hand_input_controller.gd")
const HandContactBodyScript = preload("res://scripts/grip/hand_contact_body.gd")
const HandGripControllerScript = preload("res://scripts/grip/hand_grip_controller.gd")

const ASTRONAUT_COLLISION_LAYER: int = 1 << 0
const ENVIRONMENT_COLLISION_LAYER: int = 1 << 1
const CARGO_COLLISION_LAYER: int = 1 << 2
const ASTRONAUT_COLLISION_MASK: int = ENVIRONMENT_COLLISION_LAYER | CARGO_COLLISION_LAYER
const BASE_GEOMETRY_HEIGHT_M: float = 1.27

@export var anthropometry_profile: AnthropometryProfile

var _physics_bodies: Node2D
var _joints_root: Node2D
var _controllers_root: Node2D
var _arm_controllers_root: Node2D
var _grip_controllers_root: Node2D
var _arm_controllers: Dictionary = {}
var _grip_controllers: Dictionary = {}
var _hand_input_controller: Node
var _body_nodes: Dictionary = {}
var _joint_nodes: Dictionary = {}
var _servo_nodes: Dictionary = {}
var _joint_specs: Array[Dictionary] = []
var _rig_debug_visible: bool = false
var _debug_overlay: Node2D
var _build_error: String = ""
var _height_scale: float = 1.0

func _ready() -> void:
	if anthropometry_profile == null:
		anthropometry_profile = load("res://resources/default_anthropometry.tres") as AnthropometryProfile
	if anthropometry_profile == null:
		_build_error = "Missing anthropometry profile."
		push_error(_build_error)
		return
	_build_rig()

func _build_rig() -> void:
	_physics_bodies = Node2D.new()
	_physics_bodies.name = "PhysicsBodies"
	add_child(_physics_bodies)
	_joints_root = Node2D.new()
	_joints_root.name = "Joints"
	add_child(_joints_root)
	_controllers_root = Node2D.new()
	_controllers_root.name = "JointControllers"
	add_child(_controllers_root)

	_height_scale = anthropometry_profile.human_height_m / BASE_GEOMETRY_HEIGHT_M
	var mass_breakdown: Dictionary = anthropometry_profile.get_segment_mass_breakdown()
	var source_breakdown: Dictionary = anthropometry_profile.get_segment_mass_breakdown_by_source()
	for raw_segment_spec in _get_segment_specs():
		var segment_spec: Dictionary = _scale_segment_spec(raw_segment_spec, _height_scale)
		var segment_id: String = String(segment_spec["id"])
		var body: RigidBody2D = _create_segment_body(segment_spec, float(mass_breakdown[segment_id]))
		var source_mass: Dictionary = source_breakdown[segment_id]
		body.set_meta("human_mass_kg", float(source_mass["human_kg"]))
		body.set_meta("suit_mass_kg", float(source_mass["suit_kg"]))
		_physics_bodies.add_child(body)
		_body_nodes[segment_id] = body

	_joint_specs = _get_joint_specs()
	for joint_spec in _joint_specs:
		var scaled_joint_spec: Dictionary = joint_spec.duplicate(true)
		scaled_joint_spec["anchor"] = Vector2(joint_spec["anchor"]) * _height_scale
		_create_joint_and_servo(scaled_joint_spec)

	_build_hand_proximity_sensors()
	_build_arm_controllers()
	_build_hand_grip_controllers()
	_build_hand_input_controller()

	_debug_overlay = RigDebugOverlayScript.new() as Node2D
	_debug_overlay.name = "DebugOverlay"
	_debug_overlay.z_index = 100
	add_child(_debug_overlay)
	_debug_overlay.call("configure", self)
	_debug_overlay.visible = _rig_debug_visible

	if _body_nodes.size() != 14 or _joint_nodes.size() != 13:
		_build_error = "Rig construction mismatch: expected 14 bodies and 13 joints."
		push_error(_build_error)

func _get_segment_specs() -> Array[Dictionary]:
	return [
		{
			"id": "head_neck", "proximal": Vector2(0.0, -25.0), "distal": Vector2(0.0, -50.0),
			"shape": "circle", "visual_radius": 13.5, "collision_radius": 12.5,
			"color": Color(0.35, 0.72, 0.82, 1.0), "z_index": 5
		},
		{
			"id": "torso", "proximal": Vector2(0.0, -25.0), "distal": Vector2(0.0, 25.0),
			"shape": "torso", "visual_radius": 22.0, "collision_radius": 17.0, "shape_height": 68.0,
			"color": Color(0.70, 0.76, 0.82, 1.0), "z_index": 0
		},
		{
			"id": "left_upper_arm", "proximal": Vector2(-17.0, -13.0), "distal": Vector2(-38.0, -7.0),
			"shape": "capsule", "visual_radius": 7.5, "collision_radius": 5.5,
			"color": Color(0.79, 0.82, 0.85, 1.0), "z_index": -1
		},
		{
			"id": "left_forearm", "proximal": Vector2(-38.0, -7.0), "distal": Vector2(-44.0, -26.0),
			"shape": "capsule", "visual_radius": 6.5, "collision_radius": 4.5,
			"color": Color(0.87, 0.89, 0.91, 1.0), "z_index": 2
		},
		{
			"id": "left_hand", "proximal": Vector2(-44.0, -26.0), "distal": Vector2(-56.0, -31.0),
			"shape": "capsule", "visual_radius": 5.5, "collision_radius": 4.0,
			"color": Color(0.28, 0.58, 0.72, 1.0), "z_index": 4
		},
		{
			"id": "right_upper_arm", "proximal": Vector2(17.0, -13.0), "distal": Vector2(38.0, -7.0),
			"shape": "capsule", "visual_radius": 7.5, "collision_radius": 5.5,
			"color": Color(0.79, 0.82, 0.85, 1.0), "z_index": -1
		},
		{
			"id": "right_forearm", "proximal": Vector2(38.0, -7.0), "distal": Vector2(44.0, -26.0),
			"shape": "capsule", "visual_radius": 6.5, "collision_radius": 4.5,
			"color": Color(0.87, 0.89, 0.91, 1.0), "z_index": 2
		},
		{
			"id": "right_hand", "proximal": Vector2(44.0, -26.0), "distal": Vector2(56.0, -31.0),
			"shape": "capsule", "visual_radius": 5.5, "collision_radius": 4.0,
			"color": Color(0.28, 0.58, 0.72, 1.0), "z_index": 4
		},
		{
			"id": "left_thigh", "proximal": Vector2(-9.0, 20.0), "distal": Vector2(-41.0, 48.0),
			"shape": "capsule", "visual_radius": 10.0, "collision_radius": 7.0,
			"color": Color(0.68, 0.73, 0.79, 1.0), "z_index": -2
		},
		{
			"id": "left_lower_leg", "proximal": Vector2(-41.0, 48.0), "distal": Vector2(-3.0, 67.0),
			"shape": "capsule", "visual_radius": 8.0, "collision_radius": 5.5,
			"color": Color(0.82, 0.85, 0.88, 1.0), "z_index": -1
		},
		{
			"id": "left_foot", "proximal": Vector2(-3.0, 67.0), "distal": Vector2(-23.0, 77.0),
			"shape": "capsule", "visual_radius": 7.0, "collision_radius": 5.0,
			"color": Color(0.26, 0.52, 0.64, 1.0), "z_index": 0
		},
		{
			"id": "right_thigh", "proximal": Vector2(9.0, 20.0), "distal": Vector2(41.0, 48.0),
			"shape": "capsule", "visual_radius": 10.0, "collision_radius": 7.0,
			"color": Color(0.68, 0.73, 0.79, 1.0), "z_index": -2
		},
		{
			"id": "right_lower_leg", "proximal": Vector2(41.0, 48.0), "distal": Vector2(3.0, 67.0),
			"shape": "capsule", "visual_radius": 8.0, "collision_radius": 5.5,
			"color": Color(0.82, 0.85, 0.88, 1.0), "z_index": -1
		},
		{
			"id": "right_foot", "proximal": Vector2(3.0, 67.0), "distal": Vector2(23.0, 77.0),
			"shape": "capsule", "visual_radius": 7.0, "collision_radius": 5.0,
			"color": Color(0.26, 0.52, 0.64, 1.0), "z_index": 0
		}
	]

func _scale_segment_spec(source: Dictionary, scale_factor: float) -> Dictionary:
	var result: Dictionary = source.duplicate(true)
	result["proximal"] = Vector2(source["proximal"]) * scale_factor
	result["distal"] = Vector2(source["distal"]) * scale_factor
	for dimension_key in ["visual_radius", "collision_radius", "shape_height"]:
		if source.has(dimension_key):
			result[dimension_key] = float(source[dimension_key]) * scale_factor
	return result

func _create_segment_body(spec: Dictionary, segment_mass_kg: float) -> RigidBody2D:
	var proximal: Vector2 = spec["proximal"]
	var distal: Vector2 = spec["distal"]
	var segment_delta: Vector2 = distal - proximal
	var segment_length: float = segment_delta.length()
	var body: RigidBody2D = RigidBody2D.new()
	if String(spec["id"]).ends_with("_hand"):
		body.set_script(HandContactBodyScript)
		body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	body.name = String(spec["id"]).capitalize()
	body.position = (proximal + distal) * 0.5
	body.rotation = Vector2.UP.angle_to(segment_delta.normalized())
	body.mass = segment_mass_kg
	var segment_id: String = String(spec["id"])
	var center_of_mass_fraction: float = anthropometry_profile.get_segment_center_of_mass_fraction(segment_id)
	body.center_of_mass_mode = RigidBody2D.CENTER_OF_MASS_MODE_CUSTOM
	# Local +Y points opposite the proximal-to-distal axis because body.rotation
	# aligns local UP with that axis. This converts the published fraction to local coordinates.
	body.center_of_mass = Vector2(0.0, -(center_of_mass_fraction - 0.5) * segment_length)
	body.gravity_scale = 0.0
	body.linear_damp = 0.0
	body.angular_damp = 0.0
	body.can_sleep = false
	body.collision_layer = ASTRONAUT_COLLISION_LAYER
	body.collision_mask = ASTRONAUT_COLLISION_MASK
	body.contact_monitor = true
	body.max_contacts_reported = 8
	body.add_to_group("astronaut_body")
	var collision_radius: float = float(spec["collision_radius"])
	body.set_meta("segment_id", String(spec["id"]))
	body.set_meta("visual_radius_px", float(spec["visual_radius"]))
	body.set_meta("collision_radius_px", collision_radius)
	body.set_meta("proximal_local", Vector2(0.0, segment_length * 0.5))
	body.set_meta("distal_local", Vector2(0.0, -segment_length * 0.5))

	var collision_shape: CollisionShape2D = CollisionShape2D.new()
	collision_shape.name = "CollisionShape2D"
	if String(spec["shape"]) == "circle":
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = collision_radius
		collision_shape.shape = circle
	else:
		var capsule: CapsuleShape2D = CapsuleShape2D.new()
		capsule.radius = collision_radius
		var collision_height: float = float(spec.get("shape_height", segment_length + 2.0 * collision_radius))
		capsule.height = maxf(collision_height, collision_radius * 2.0)
		collision_shape.shape = capsule
	body.add_child(collision_shape)

	var visual: Polygon2D = Polygon2D.new()
	visual.name = "Visual"
	visual.color = spec["color"]
	visual.z_index = int(spec["z_index"])
	if String(spec["shape"]) == "circle":
		visual.polygon = _make_circle_polygon(float(spec["visual_radius"]), 20)
	else:
		var visual_radius: float = float(spec["visual_radius"])
		var visual_height: float = float(spec.get("shape_height", segment_length + 2.0 * visual_radius))
		visual.polygon = _make_capsule_polygon(visual_height, visual_radius, 8)
	body.add_child(visual)
	return body

func _make_circle_polygon(radius: float, steps: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for index in range(steps):
		var angle: float = TAU * float(index) / float(steps)
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points

func _make_capsule_polygon(height: float, radius: float, arc_steps: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var half_height: float = height * 0.5
	var cap_center_offset: float = maxf(0.0, half_height - radius)
	for index in range(arc_steps + 1):
		var angle: float = PI + PI * float(index) / float(arc_steps)
		points.append(Vector2(cos(angle) * radius, -cap_center_offset + sin(angle) * radius))
	for index in range(arc_steps + 1):
		var angle: float = PI * float(index) / float(arc_steps)
		points.append(Vector2(cos(angle) * radius, cap_center_offset + sin(angle) * radius))
	return points

func _get_joint_specs() -> Array[Dictionary]:
	return [
		{"id": "neck", "body_a": "torso", "body_b": "head_neck", "anchor": Vector2(0.0, -25.0), "limit": 65.0, "kp": 2.5, "kd": 0.8, "max_torque": 12.0},
		{"id": "left_shoulder", "body_a": "torso", "body_b": "left_upper_arm", "anchor": Vector2(-17.0, -13.0), "limit": 165.0, "kp": 3.5, "kd": 1.2, "max_torque": 28.0},
		{"id": "right_shoulder", "body_a": "torso", "body_b": "right_upper_arm", "anchor": Vector2(17.0, -13.0), "limit": 165.0, "kp": 3.5, "kd": 1.2, "max_torque": 28.0},
		{"id": "left_elbow", "body_a": "left_upper_arm", "body_b": "left_forearm", "anchor": Vector2(-38.0, -7.0), "limit": 155.0, "kp": 2.5, "kd": 0.9, "max_torque": 18.0},
		{"id": "right_elbow", "body_a": "right_upper_arm", "body_b": "right_forearm", "anchor": Vector2(38.0, -7.0), "limit": 155.0, "kp": 2.5, "kd": 0.9, "max_torque": 18.0},
		{"id": "left_wrist", "body_a": "left_forearm", "body_b": "left_hand", "anchor": Vector2(-44.0, -26.0), "limit": 135.0, "kp": 0.8, "kd": 0.3, "max_torque": 6.0},
		{"id": "right_wrist", "body_a": "right_forearm", "body_b": "right_hand", "anchor": Vector2(44.0, -26.0), "limit": 135.0, "kp": 0.8, "kd": 0.3, "max_torque": 6.0},
		{"id": "left_hip", "body_a": "torso", "body_b": "left_thigh", "anchor": Vector2(-9.0, 20.0), "limit": 165.0, "kp": 4.0, "kd": 1.2, "max_torque": 36.0},
		{"id": "right_hip", "body_a": "torso", "body_b": "right_thigh", "anchor": Vector2(9.0, 20.0), "limit": 165.0, "kp": 4.0, "kd": 1.2, "max_torque": 36.0},
		{"id": "left_knee", "body_a": "left_thigh", "body_b": "left_lower_leg", "anchor": Vector2(-41.0, 48.0), "limit": 155.0, "kp": 3.0, "kd": 1.0, "max_torque": 26.0},
		{"id": "right_knee", "body_a": "right_thigh", "body_b": "right_lower_leg", "anchor": Vector2(41.0, 48.0), "limit": 155.0, "kp": 3.0, "kd": 1.0, "max_torque": 26.0},
		{"id": "left_ankle", "body_a": "left_lower_leg", "body_b": "left_foot", "anchor": Vector2(-3.0, 67.0), "limit": 145.0, "kp": 1.0, "kd": 0.4, "max_torque": 8.0},
		{"id": "right_ankle", "body_a": "right_lower_leg", "body_b": "right_foot", "anchor": Vector2(3.0, 67.0), "limit": 145.0, "kp": 1.0, "kd": 0.4, "max_torque": 8.0}
	]

func _create_joint_and_servo(spec: Dictionary) -> void:
	var joint: PinJoint2D = PinJoint2D.new()
	joint.name = String(spec["id"]).capitalize()
	joint.position = spec["anchor"]
	# PinJoint2D provides the physical hinge. Angular range is enforced as a
	# torque-limited soft limit by this joint's single PD controller.
	joint.angular_limit_enabled = false
	joint.motor_enabled = false
	joint.softness = 0.0
	joint.disable_collision = true
	_joints_root.add_child(joint)

	var body_a: RigidBody2D = _body_nodes[String(spec["body_a"])] as RigidBody2D
	var body_b: RigidBody2D = _body_nodes[String(spec["body_b"])] as RigidBody2D
	joint.set_meta("body_a_anchor_local", body_a.to_local(joint.global_position))
	joint.set_meta("body_b_anchor_local", body_b.to_local(joint.global_position))
	joint.node_a = joint.get_path_to(body_a)
	joint.node_b = joint.get_path_to(body_b)
	_joint_nodes[String(spec["id"])] = joint

	var servo: Node = JointServoScript.new()
	servo.name = String(spec["id"]).capitalize() + "Servo"
	_controllers_root.add_child(servo)
	servo.call(
		"configure",
		body_a,
		body_b,
		float(spec["kp"]),
		float(spec["kd"]),
		float(spec["max_torque"]),
		-float(spec["limit"]),
		float(spec["limit"])
	)
	_servo_nodes[String(spec["id"])] = servo

func _build_hand_proximity_sensors() -> void:
	for side in ["left", "right"]:
		var hand: RigidBody2D = get_body(side + "_hand")
		if not is_instance_valid(hand):
			continue
		var sensor: Area2D = Area2D.new()
		sensor.name = "GripProximitySensor"
		sensor.position = Vector2(hand.get_meta("distal_local"))
		sensor.collision_layer = 0
		sensor.collision_mask = ENVIRONMENT_COLLISION_LAYER | CARGO_COLLISION_LAYER
		sensor.monitoring = true
		sensor.monitorable = false
		var sensor_shape: CollisionShape2D = CollisionShape2D.new()
		sensor_shape.name = "ProximityShape"
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = float(hand.get_meta("collision_radius_px")) * 1.35
		sensor_shape.shape = circle
		sensor.add_child(sensor_shape)
		hand.add_child(sensor)
		hand.set_meta("grip_proximity_sensor", sensor)

func _build_hand_grip_controllers() -> void:
	_grip_controllers_root = Node2D.new()
	_grip_controllers_root.name = "HandGripControllers"
	add_child(_grip_controllers_root)
	for side in ["left", "right"]:
		var hand: RigidBody2D = get_body(side + "_hand")
		var sensor: Area2D = hand.get_meta("grip_proximity_sensor") as Area2D
		var arm_controller: Node = _arm_controllers.get(side) as Node
		var grip_controller: Node = HandGripControllerScript.new()
		grip_controller.name = side.capitalize() + "HandGripController"
		grip_controller.call("configure", self, side, hand, sensor, arm_controller, anthropometry_profile.reference_peak_handgrip_n)
		_grip_controllers_root.add_child(grip_controller)
		_grip_controllers[side] = grip_controller

func _build_arm_controllers() -> void:
	_arm_controllers_root = Node2D.new()
	_arm_controllers_root.name = "ArmControllers"
	add_child(_arm_controllers_root)

	_create_arm_controller("left", -1.0)
	_create_arm_controller("right", 1.0)

func _create_arm_controller(side: String, side_sign: float) -> void:
	var shoulder_joint_id: String = side + "_shoulder"
	var elbow_joint_id: String = side + "_elbow"
	var wrist_joint_id: String = side + "_wrist"
	var upper_arm_id: String = side + "_upper_arm"
	var forearm_id: String = side + "_forearm"
	var hand_id: String = side + "_hand"

	var torso: RigidBody2D = get_body("torso")
	var head: RigidBody2D = get_body("head_neck")
	var upper_arm: RigidBody2D = get_body(upper_arm_id)
	var forearm: RigidBody2D = get_body(forearm_id)
	var hand: RigidBody2D = get_body(hand_id)
	var shoulder_joint: PinJoint2D = get_joint(shoulder_joint_id)
	var elbow_joint: PinJoint2D = get_joint(elbow_joint_id)
	var wrist_joint: PinJoint2D = get_joint(wrist_joint_id)

	var shoulder_anchor_local: Vector2 = Vector2(shoulder_joint.get_meta("body_a_anchor_local"))
	var upper_arm_proximal_local: Vector2 = Vector2(shoulder_joint.get_meta("body_b_anchor_local"))
	var upper_arm_distal_local: Vector2 = Vector2(elbow_joint.get_meta("body_a_anchor_local"))
	var forearm_proximal_local: Vector2 = Vector2(elbow_joint.get_meta("body_b_anchor_local"))
	var forearm_distal_local: Vector2 = Vector2(wrist_joint.get_meta("body_a_anchor_local"))
	var hand_proximal_local: Vector2 = Vector2(wrist_joint.get_meta("body_b_anchor_local"))
	var hand_grip_local: Vector2 = Vector2(hand.get_meta("distal_local"))

	var controller: Node = ArmControllerScript.new()
	controller.name = side.capitalize() + "ArmController"
	controller.call(
		"configure",
		self,
		side,
		side_sign,
		torso,
		head,
		upper_arm,
		forearm,
		hand,
		get_servo(shoulder_joint_id),
		get_servo(elbow_joint_id),
		get_servo(wrist_joint_id),
		shoulder_anchor_local,
		upper_arm_distal_local,
		forearm_distal_local,
		hand_grip_local,
		upper_arm_proximal_local.distance_to(upper_arm_distal_local),
		forearm_proximal_local.distance_to(forearm_distal_local),
		hand_proximal_local.distance_to(hand_grip_local)
	)
	_arm_controllers_root.add_child(controller)
	_arm_controllers[side] = controller

func _build_hand_input_controller() -> void:
	_hand_input_controller = HandInputControllerScript.new()
	_hand_input_controller.name = "HandInputController"
	_hand_input_controller.call("configure", self)
	add_child(_hand_input_controller)

func set_hand_input_held(side: String, held: bool, force_release: bool = false) -> void:
	var grip_controller: Node = _grip_controllers.get(side) as Node
	if is_instance_valid(grip_controller):
		grip_controller.call("set_input_held", held, force_release)

func set_hand_absolute_target(side: String, target_world: Vector2) -> void:
	var grip_controller: Node = _grip_controllers.get(side) as Node
	if is_instance_valid(grip_controller):
		grip_controller.call("set_absolute_target_world", target_world)

func add_hand_relative_mouse_delta(side: String, delta_world: Vector2) -> void:
	var grip_controller: Node = _grip_controllers.get(side) as Node
	if is_instance_valid(grip_controller):
		grip_controller.call("add_relative_mouse_delta", delta_world)

func get_hand_grip_controller(side: String) -> Node:
	return _grip_controllers.get(side) as Node

func get_hand_grip_debug_data() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for side in ["left", "right"]:
		var controller: Node = _grip_controllers.get(side) as Node
		if not is_instance_valid(controller):
			continue
		var state: Dictionary = controller.call("get_debug_state")
		for key in ["hand_anchor_world", "target_anchor_world", "desired_hand_target_world"]:
			if state.has(key):
				state[key] = to_local(Vector2(state[key]))
		result.append(state)
	return result

func get_active_grip_count() -> int:
	var count: int = 0
	for controller_variant in _grip_controllers.values():
		var controller: Node = controller_variant as Node
		if is_instance_valid(controller) and bool(controller.call("is_gripped")):
			count += 1
	return count

func set_mouse_sensitivity(value: float) -> void:
	if is_instance_valid(_hand_input_controller):
		_hand_input_controller.call("set_mouse_sensitivity", value)

func get_mouse_sensitivity() -> float:
	if is_instance_valid(_hand_input_controller):
		return float(_hand_input_controller.call("get_mouse_sensitivity"))
	return 0.10

func get_input_debug_state() -> Dictionary:
	if is_instance_valid(_hand_input_controller):
		return _hand_input_controller.call("get_debug_state")
	return {}

func set_arm_reaching(side: String, should_reach: bool) -> void:
	var controller: Node = _arm_controllers.get(side) as Node
	if is_instance_valid(controller):
		controller.call("set_reaching", should_reach)

func set_arm_target_world(side: String, target_world: Vector2) -> void:
	var controller: Node = _arm_controllers.get(side) as Node
	if is_instance_valid(controller):
		controller.call("set_cursor_target_world", target_world)

func get_arm_controller(side: String) -> Node:
	return _arm_controllers.get(side) as Node

func get_arm_link_lengths_px(side: String) -> Dictionary:
	var controller: Node = get_arm_controller(side)
	if not is_instance_valid(controller):
		return {}
	return controller.call("get_link_lengths_px")

func get_arm_debug_data() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for side in ["left", "right"]:
		var controller: Node = _arm_controllers.get(side) as Node
		if not is_instance_valid(controller):
			continue
		var state: Dictionary = controller.call("get_debug_state")
		for key in ["shoulder_world", "actual_elbow_world", "actual_wrist_world", "actual_grip_world", "raw_cursor_target", "elbow_position", "wrist_position", "desired_grip_world", "requested_grip_world", "effective_requested_grip_world", "head_center_world"]:
			if state.has(key):
				state[key] = to_local(Vector2(state[key]))
		for direction_key in ["outward_direction", "hand_direction"]:
			if state.has(direction_key):
				state[direction_key] = Vector2(state[direction_key]).rotated(-global_rotation).normalized()
		if state.has("arc_center_angle_rad"):
			state["arc_center_angle_rad"] = float(state["arc_center_angle_rad"]) - global_rotation
		result.append(state)
	return result

func _get_joint_spec(joint_id: String) -> Dictionary:
	for spec in _joint_specs:
		if String(spec["id"]) == joint_id:
			return spec
	return {}

func set_suit_mass_enabled(enabled: bool) -> void:
	if anthropometry_profile == null:
		return
	anthropometry_profile.suit_mass_enabled = enabled
	_apply_profile_masses()

func _apply_profile_masses() -> void:
	var source_masses: Dictionary = anthropometry_profile.get_segment_mass_breakdown_by_source()
	for segment_id in _body_nodes:
		var body: RigidBody2D = _body_nodes[segment_id] as RigidBody2D
		var segment_source: Dictionary = source_masses[String(segment_id)]
		body.mass = float(segment_source["total_kg"])
		body.set_meta("human_mass_kg", float(segment_source["human_kg"]))
		body.set_meta("suit_mass_kg", float(segment_source["suit_kg"]))

func set_rig_debug_visible(enabled: bool) -> void:
	_rig_debug_visible = enabled
	if is_instance_valid(_debug_overlay):
		_debug_overlay.visible = enabled
		_debug_overlay.queue_redraw()

func get_rig_debug_visible() -> bool:
	return _rig_debug_visible

func get_debug_draw_data() -> Dictionary:
	var joint_records: Array[Dictionary] = []
	for joint_id in _joint_nodes:
		var joint: PinJoint2D = _joint_nodes[joint_id] as PinJoint2D
		var spec: Dictionary = _get_joint_spec(String(joint_id))
		var body_a: RigidBody2D = _body_nodes[String(spec["body_a"])] as RigidBody2D
		var body_b: RigidBody2D = _body_nodes[String(spec["body_b"])] as RigidBody2D
		var servo: Node = _servo_nodes[String(joint_id)] as Node
		joint_records.append({
			"id": String(joint_id),
			"anchor": to_local(joint.global_position),
			"body_a": to_local(body_a.global_position),
			"body_b": to_local(body_b.global_position),
			"servo_state": servo.call("get_debug_state")
		})
	var body_records: Array[Dictionary] = []
	for segment_id in _body_nodes:
		var body: RigidBody2D = _body_nodes[segment_id] as RigidBody2D
		body_records.append({
			"id": String(segment_id),
			"position": to_local(body.global_position),
			"center_of_mass": to_local(body.to_global(body.center_of_mass)),
			"mass_kg": body.mass,
			"linear_speed_px_s": body.linear_velocity.length(),
			"angular_velocity_rad_s": body.angular_velocity
		})
	return {"joints": joint_records, "bodies": body_records}

func get_body(segment_id: String) -> RigidBody2D:
	return _body_nodes.get(segment_id) as RigidBody2D

func get_joint(joint_id: String) -> PinJoint2D:
	return _joint_nodes.get(joint_id) as PinJoint2D

func get_servo(joint_id: String) -> Node:
	return _servo_nodes.get(joint_id) as Node

func get_body_count() -> int:
	return _body_nodes.size()

func get_joint_count() -> int:
	return _joint_nodes.size()

func get_servo_count() -> int:
	return _controllers_root.get_child_count() if is_instance_valid(_controllers_root) else 0

func get_arm_controller_count() -> int:
	return _arm_controllers.size()

func get_grip_controller_count() -> int:
	return _grip_controllers.size()

func get_total_mass_kg() -> float:
	var total: float = 0.0
	for segment_id in _body_nodes:
		var body: RigidBody2D = _body_nodes[segment_id] as RigidBody2D
		total += body.mass
	return total

func get_segment_mass_breakdown() -> Dictionary:
	var result: Dictionary = {}
	for segment_id in _body_nodes:
		var body: RigidBody2D = _body_nodes[segment_id] as RigidBody2D
		result[String(segment_id)] = body.mass
	return result

func get_mass_breakdown_by_source() -> Dictionary:
	return anthropometry_profile.get_segment_mass_breakdown_by_source() if anthropometry_profile != null else {}

func get_build_error() -> String:
	return _build_error

func get_height_scale() -> float:
	return _height_scale
