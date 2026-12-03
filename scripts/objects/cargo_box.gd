extends RigidBody2D

const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")

var box_size_m: Vector2 = Vector2(0.64, 0.56)
var box_size_px: Vector2 = Vector2.ZERO
var grip_strength: float = 0.7
var box_color: Color = Color(0.65, 0.55, 0.4)

func configure(new_size_m: Vector2, new_mass_kg: float, new_grip_strength: float, new_color: Color) -> void:
	box_size_m = new_size_m
	box_size_px = PHYSICS_UNITS.vector_meters_to_pixels(new_size_m)
	mass = maxf(new_mass_kg, 0.1)
	grip_strength = clampf(new_grip_strength, 0.0, 1.0)
	box_color = new_color

func _ready() -> void:
	if box_size_px == Vector2.ZERO:
		box_size_px = PHYSICS_UNITS.vector_meters_to_pixels(box_size_m)
	gravity_scale = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	can_sleep = false
	collision_layer = 1
	collision_mask = 3
	add_to_group("grabbable")
	set_meta("grip_strength", grip_strength)
	var shape := RectangleShape2D.new()
	shape.size = box_size_px
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	queue_redraw()

func _draw() -> void:
	var bounds := Rect2(-box_size_px * 0.5, box_size_px)
	draw_rect(bounds, Color("1a2228"), true)
	draw_rect(bounds.grow(-3.0), box_color, true)
	draw_rect(bounds, Color("d5d0c4"), false, 2.0)
	draw_line(
		Vector2(-box_size_px.x * 0.32, -box_size_px.y * 0.32),
		Vector2(box_size_px.x * 0.32, -box_size_px.y * 0.32),
		Color(0.12, 0.16, 0.18, 0.65), 2.0
	)
	draw_line(
		Vector2(-box_size_px.x * 0.32, box_size_px.y * 0.32),
		Vector2(box_size_px.x * 0.32, box_size_px.y * 0.32),
		Color(0.12, 0.16, 0.18, 0.65), 2.0
	)
