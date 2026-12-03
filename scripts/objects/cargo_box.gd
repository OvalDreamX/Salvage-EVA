extends RigidBody2D

var box_size: Vector2 = Vector2(64.0, 56.0)
var grip_strength: float = 0.7
var box_color: Color = Color(0.65, 0.55, 0.4)

func configure(
	new_size: Vector2,
	new_mass: float,
	new_grip_strength: float,
	new_color: Color
) -> void:
	box_size = new_size
	mass = maxf(new_mass, 0.1)
	grip_strength = clampf(new_grip_strength, 0.0, 1.0)
	box_color = new_color

func _ready() -> void:
	gravity_scale = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	collision_layer = 1
	collision_mask = 3
	add_to_group("grabbable")
	set_meta("grip_strength", grip_strength)

	var shape := RectangleShape2D.new()
	shape.size = box_size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	queue_redraw()

func _draw() -> void:
	var bounds := Rect2(-box_size * 0.5, box_size)
	draw_rect(bounds, Color("1a2228"), true)
	draw_rect(bounds.grow(-3.0), box_color, true)
	draw_rect(bounds, Color("d5d0c4"), false, 2.0)
	draw_line(
		Vector2(-box_size.x * 0.32, -box_size.y * 0.32),
		Vector2(box_size.x * 0.32, -box_size.y * 0.32),
		Color(0.12, 0.16, 0.18, 0.65),
		2.0
	)
	draw_line(
		Vector2(-box_size.x * 0.32, box_size.y * 0.32),
		Vector2(box_size.x * 0.32, box_size.y * 0.32),
		Color(0.12, 0.16, 0.18, 0.65),
		2.0
	)
