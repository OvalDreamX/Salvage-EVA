extends Node2D

const CARGO_BOX_SCRIPT: Script = preload("res://scripts/objects/cargo_box.gd")

const ROOM_HALF_SIZE: Vector2 = Vector2(560.0, 330.0)
const WALL_THICKNESS: float = 32.0
const WORLD_LAYER: int = 1
const ASTRONAUT_LAYER: int = 2

func _ready() -> void:
	_build_room_boundaries()
	_build_handholds()
	_build_cargo()
	queue_redraw()

func _build_room_boundaries() -> void:
	var width: float = ROOM_HALF_SIZE.x * 2.0 + WALL_THICKNESS
	_make_grabbable_static(
		"Wall_Top",
		Vector2(0.0, -ROOM_HALF_SIZE.y - WALL_THICKNESS * 0.5),
		Vector2(width, WALL_THICKNESS),
		0.42
	)
	_make_grabbable_static(
		"Wall_Bottom",
		Vector2(0.0, ROOM_HALF_SIZE.y + WALL_THICKNESS * 0.5),
		Vector2(width, WALL_THICKNESS),
		0.42
	)
	_make_grabbable_static(
		"Wall_Left",
		Vector2(-ROOM_HALF_SIZE.x - WALL_THICKNESS * 0.5, 0.0),
		Vector2(WALL_THICKNESS, ROOM_HALF_SIZE.y * 2.0),
		0.42
	)
	_make_grabbable_static(
		"Wall_Right",
		Vector2(ROOM_HALF_SIZE.x + WALL_THICKNESS * 0.5, 0.0),
		Vector2(WALL_THICKNESS, ROOM_HALF_SIZE.y * 2.0),
		0.42
	)

func _build_handholds() -> void:
	_make_grabbable_static("Handhold_Entry", Vector2(-182.0, 0.0), Vector2(12.0, 120.0), 1.0)
	_make_grabbable_static("Handhold_Left", Vector2(-455.0, 0.0), Vector2(12.0, 150.0), 1.0)
	_make_grabbable_static("Handhold_Right", Vector2(455.0, 0.0), Vector2(12.0, 150.0), 1.0)
	_make_grabbable_static("Handhold_Upper", Vector2(0.0, -260.0), Vector2(150.0, 12.0), 1.0)

func _build_cargo() -> void:
	_make_cargo_box(
		"CargoBox_Small",
		Vector2(-55.0, -10.0),
		Vector2(58.0, 52.0),
		2.4,
		0.72,
		Color(0.67, 0.55, 0.37)
	)
	_make_cargo_box(
		"CargoBox_Medium",
		Vector2(235.0, 58.0),
		Vector2(86.0, 76.0),
		6.5,
		0.68,
		Color(0.48, 0.56, 0.61)
	)
	_make_cargo_box(
		"CargoBox_Heavy",
		Vector2(-300.0, 155.0),
		Vector2(112.0, 86.0),
		13.0,
		0.64,
		Color(0.53, 0.49, 0.40)
	)

func _make_grabbable_static(
	body_name: String,
	local_position: Vector2,
	shape_size: Vector2,
	grip_strength: float
) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = body_name
	body.position = local_position
	body.collision_layer = WORLD_LAYER
	body.collision_mask = ASTRONAUT_LAYER
	body.add_to_group("grabbable")
	body.set_meta("grip_strength", grip_strength)

	var shape := RectangleShape2D.new()
	shape.size = shape_size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

func _make_cargo_box(
	box_name: String,
	local_position: Vector2,
	box_size: Vector2,
	box_mass: float,
	grip_strength: float,
	box_color: Color
) -> void:
	var box: RigidBody2D = CARGO_BOX_SCRIPT.new() as RigidBody2D
	box.name = box_name
	box.position = local_position
	box.call("configure", box_size, box_mass, grip_strength, box_color)
	add_child(box)

func _draw() -> void:
	# Background beyond the room.
	draw_rect(Rect2(-900.0, -600.0, 1800.0, 1200.0), Color("101820"), true)
	draw_rect(
		Rect2(-ROOM_HALF_SIZE, ROOM_HALF_SIZE * 2.0),
		Color("182630"),
		true
	)

	var grid_color := Color(0.34, 0.43, 0.48, 0.18)
	var x: float = -ROOM_HALF_SIZE.x
	while x <= ROOM_HALF_SIZE.x:
		draw_line(
			Vector2(x, -ROOM_HALF_SIZE.y),
			Vector2(x, ROOM_HALF_SIZE.y),
			grid_color,
			1.0
		)
		x += 64.0
	var y: float = -ROOM_HALF_SIZE.y
	while y <= ROOM_HALF_SIZE.y:
		draw_line(
			Vector2(-ROOM_HALF_SIZE.x, y),
			Vector2(ROOM_HALF_SIZE.x, y),
			grid_color,
			1.0
		)
		y += 64.0

	# Room frame and obvious high-strength handholds.
	draw_rect(
		Rect2(-ROOM_HALF_SIZE, ROOM_HALF_SIZE * 2.0),
		Color(0.48, 0.61, 0.66, 0.9),
		false,
		4.0
	)
	draw_line(Vector2(-182.0, -60.0), Vector2(-182.0, 60.0), Color("c4d8d7"), 7.0, true)
	draw_line(Vector2(-455.0, -75.0), Vector2(-455.0, 75.0), Color("c4d8d7"), 7.0, true)
	draw_line(Vector2(455.0, -75.0), Vector2(455.0, 75.0), Color("c4d8d7"), 7.0, true)
	draw_line(Vector2(-75.0, -260.0), Vector2(75.0, -260.0), Color("c4d8d7"), 7.0, true)
