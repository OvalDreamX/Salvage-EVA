extends "res://scripts/room/room.gd"

const CARGO_BOX_SCRIPT_014D: Script = preload("res://scripts/objects/cargo_box_014d.gd")
const COLLISION_INSET_PX_014D: float = 3.0
const MIN_COLLISION_SIZE_PX_014D: float = 4.0

func _make_grabbable_static(
	body_name: String,
	local_position_m: Vector2,
	shape_size_m: Vector2,
	grip_strength: float
) -> StaticBody2D:
	var body: StaticBody2D = super._make_grabbable_static(
		body_name, local_position_m, shape_size_m, grip_strength
	)
	# Keep the room's outer boundary colliders unchanged. Handholds and the
	# starting panel are inset so their physical edge sits inside the artwork.
	if body_name.begins_with("Handhold_") or body_name.begins_with("WallPanel_"):
		var collision: CollisionShape2D = body.get_child(0) as CollisionShape2D
		if is_instance_valid(collision) and collision.shape is RectangleShape2D:
			var shape: RectangleShape2D = (collision.shape as RectangleShape2D).duplicate() as RectangleShape2D
			shape.size = inset_collision_size_014d(shape.size)
			collision.shape = shape
	return body

func _make_cargo_box(
	box_name: String,
	local_position_m: Vector2,
	box_size_m: Vector2,
	box_mass: float,
	grip_strength: float,
	box_color: Color
) -> void:
	var box: RigidBody2D = CARGO_BOX_SCRIPT_014D.new() as RigidBody2D
	box.name = box_name
	box.position = PHYSICS_UNITS.vector_meters_to_pixels(local_position_m)
	box.call("configure", box_size_m, box_mass, grip_strength, box_color)
	add_child(box)

static func inset_collision_size_014d(size_px: Vector2) -> Vector2:
	return Vector2(
		maxf(size_px.x - COLLISION_INSET_PX_014D * 2.0, MIN_COLLISION_SIZE_PX_014D),
		maxf(size_px.y - COLLISION_INSET_PX_014D * 2.0, MIN_COLLISION_SIZE_PX_014D)
	)
