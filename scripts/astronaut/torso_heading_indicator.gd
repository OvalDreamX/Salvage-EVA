extends Node2D
## World-space desired-heading ring. It follows torso position, not torso rotation.

const RING_RADIUS_PX: float = 44.0
const DOT_COUNT: int = 36
const DOT_RADIUS_PX: float = 1.6

var _torso: RigidBody2D
var _stabilizer: Node

func _ready() -> void:
	z_index = 90
	set_process(true)
	call_deferred("_configure_from_parent")

func _configure_from_parent() -> void:
	var rig: Node = get_parent()
	if not is_instance_valid(rig) or not rig.has_method("get_body"):
		push_error("TorsoHeadingIndicator requires an AstronautRig parent.")
		return
	_torso = rig.call("get_body", "torso") as RigidBody2D
	_stabilizer = rig.get_node_or_null("TorsoStabilizer")
	if not is_instance_valid(_torso) or not is_instance_valid(_stabilizer):
		push_error("TorsoHeadingIndicator could not resolve torso or stabilizer.")

func _process(_delta: float) -> void:
	if not is_instance_valid(_torso):
		return
	global_position = _torso.global_position
	queue_redraw()

func _draw() -> void:
	for dot_index in range(DOT_COUNT):
		var angle: float = TAU * float(dot_index) / float(DOT_COUNT)
		var dot_position: Vector2 = Vector2.RIGHT.rotated(angle) * RING_RADIUS_PX
		draw_circle(dot_position, DOT_RADIUS_PX, Color(0.45, 0.82, 0.96, 0.62))

	if not is_instance_valid(_stabilizer):
		return
	var desired_heading: float = float(_stabilizer.call("get_desired_heading_rad"))
	var world_direction: Vector2 = Vector2.RIGHT.rotated(desired_heading)
	var local_direction: Vector2 = global_transform.basis_xform_inv(world_direction).normalized()
	var notch_inner: Vector2 = local_direction * (RING_RADIUS_PX - 7.0)
	var notch_outer: Vector2 = local_direction * (RING_RADIUS_PX + 9.0)
	draw_line(notch_inner, notch_outer, Color(0.95, 0.86, 0.36, 1.0), 3.0, true)
	draw_circle(notch_outer, 2.5, Color(0.95, 0.86, 0.36, 1.0))
