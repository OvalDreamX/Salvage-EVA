extends "res://scripts/objects/cargo_box.gd"

## Collision is inset slightly from the visible cargo shell, leaving the hand
## proximity sensor room to register the object before physical contact.
const COLLISION_INSET_PX_014D: float = 2.5
const MIN_COLLISION_SIZE_PX_014D: float = 8.0

func _ready() -> void:
	super._ready()
	for child in get_children():
		if not (child is CollisionShape2D):
			continue
		var collision: CollisionShape2D = child as CollisionShape2D
		if not (collision.shape is RectangleShape2D):
			continue
		var shape: RectangleShape2D = (collision.shape as RectangleShape2D).duplicate() as RectangleShape2D
		shape.size = inset_collision_size_014d(shape.size)
		collision.shape = shape
		break

static func inset_collision_size_014d(size_px: Vector2) -> Vector2:
	return Vector2(
		maxf(size_px.x - COLLISION_INSET_PX_014D * 2.0, MIN_COLLISION_SIZE_PX_014D),
		maxf(size_px.y - COLLISION_INSET_PX_014D * 2.0, MIN_COLLISION_SIZE_PX_014D)
	)
