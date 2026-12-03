extends Node2D

const CARGO_BOX_SCRIPT: Script = preload("res://scripts/objects/cargo_box.gd")
const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")

const ROOM_HALF_SIZE_M: Vector2 = Vector2(5.6, 3.3)
const WALL_THICKNESS_M: float = 0.32
const WORLD_LAYER: int = 1
const ASTRONAUT_LAYER: int = 2

var room_half_size_px: Vector2

func _ready() -> void:
	room_half_size_px = PHYSICS_UNITS.vector_meters_to_pixels(ROOM_HALF_SIZE_M)
	_build_room_boundaries()
	_build_handholds()
	_build_cargo()
	queue_redraw()

func _build_room_boundaries() -> void:
	var width_m: float = ROOM_HALF_SIZE_M.x * 2.0 + WALL_THICKNESS_M
	_make_grabbable_static(
		"Wall_Top",
		Vector2(0.0, -ROOM_HALF_SIZE_M.y - WALL_THICKNESS_M * 0.5),
		Vector2(width_m, WALL_THICKNESS_M),
		0.42
	)
	_make_grabbable_static(
		"Wall_Bottom",
		Vector2(0.0, ROOM_HALF_SIZE_M.y + WALL_THICKNESS_M * 0.5),
		Vector2(width_m, WALL_THICKNESS_M),
		0.42
	)
	_make_grabbable_static(
		"Wall_Left",
		Vector2(-ROOM_HALF_SIZE_M.x - WALL_THICKNESS_M * 0.5, 0.0),
		Vector2(WALL_THICKNESS_M, ROOM_HALF_SIZE_M.y * 2.0),
		0.42
	)
	_make_grabbable_static(
		"Wall_Right",
		Vector2(ROOM_HALF_SIZE_M.x + WALL_THICKNESS_M * 0.5, 0.0),
		Vector2(WALL_THICKNESS_M, ROOM_HALF_SIZE_M.y * 2.0),
		0.42
	)

func _build_handholds() -> void:
	# Small wall panel beside the starting astronaut, with a dedicated full-strength rail.
	_make_grabbable_static("WallPanel_Starting", Vector2(-1.90, 0.30), Vector2(0.18, 1.20), 0.45)
	_make_grabbable_static("Handhold_Starting", Vector2(-1.78, 0.30), Vector2(0.10, 0.80), 1.0)
	_make_grabbable_static("Handhold_Left", Vector2(-4.55, 0.0), Vector2(0.12, 1.50), 1.0)
	_make_grabbable_static("Handhold_Right", Vector2(4.55, 0.0), Vector2(0.12, 1.50), 1.0)
	_make_grabbable_static("Handhold_Upper", Vector2(0.0, -2.60), Vector2(1.50, 0.12), 1.0)

func _build_cargo() -> void:
	_make_cargo_box(
		"CargoBox_Small",
		Vector2(-0.55, -0.10),
		Vector2(0.58, 0.52),
		2.4, 0.72, Color(0.67, 0.55, 0.37)
	)
	_make_cargo_box(
		"CargoBox_Medium",
		Vector2(2.35, 0.58),
		Vector2(0.86, 0.76),
		6.5, 0.68, Color(0.48, 0.56, 0.61)
	)
	_make_cargo_box(
		"CargoBox_Heavy",
		Vector2(-3.0, 1.55),
		Vector2(1.12, 0.86),
		13.0, 0.64, Color(0.53, 0.49, 0.40)
	)

func _make_grabbable_static(body_name: String, local_position_m: Vector2, shape_size_m: Vector2, grip_strength: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = body_name
	body.position = PHYSICS_UNITS.vector_meters_to_pixels(local_position_m)
	body.collision_layer = WORLD_LAYER
	body.collision_mask = ASTRONAUT_LAYER
	body.add_to_group("grabbable")
	body.set_meta("grip_strength", grip_strength)
	var shape := RectangleShape2D.new()
	shape.size = PHYSICS_UNITS.vector_meters_to_pixels(shape_size_m)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body

func _make_cargo_box(box_name: String, local_position_m: Vector2, box_size_m: Vector2, box_mass: float, grip_strength: float, box_color: Color) -> void:
	var box: RigidBody2D = CARGO_BOX_SCRIPT.new() as RigidBody2D
	box.name = box_name
	box.position = PHYSICS_UNITS.vector_meters_to_pixels(local_position_m)
	box.call("configure", box_size_m, box_mass, grip_strength, box_color)
	add_child(box)

func _draw() -> void:
	draw_rect(Rect2(-900.0, -600.0, 1800.0, 1200.0), Color("101820"), true)
	draw_rect(Rect2(-room_half_size_px, room_half_size_px * 2.0), Color("182630"), true)
	var grid_color := Color(0.34, 0.43, 0.48, 0.18)
	var grid_spacing_px: float = PHYSICS_UNITS.meters_to_pixels(0.64)
	var x: float = -room_half_size_px.x
	while x <= room_half_size_px.x:
		draw_line(Vector2(x, -room_half_size_px.y), Vector2(x, room_half_size_px.y), grid_color, 1.0)
		x += grid_spacing_px
	var y: float = -room_half_size_px.y
	while y <= room_half_size_px.y:
		draw_line(Vector2(-room_half_size_px.x, y), Vector2(room_half_size_px.x, y), grid_color, 1.0)
		y += grid_spacing_px
	draw_rect(Rect2(-room_half_size_px, room_half_size_px * 2.0), Color(0.48, 0.61, 0.66, 0.9), false, 4.0)
	draw_rect(Rect2(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-1.99, -0.30)), PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.18, 1.20))), Color("465b65"), true)
	draw_line(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-1.78, -0.10)), PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-1.78, 0.70)), Color("f2d27d"), 9.0, true)
	draw_line(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-4.55, -0.75)), PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-4.55, 0.75)), Color("c4d8d7"), 7.0, true)
	draw_line(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(4.55, -0.75)), PHYSICS_UNITS.vector_meters_to_pixels(Vector2(4.55, 0.75)), Color("c4d8d7"), 7.0, true)
	draw_line(PHYSICS_UNITS.vector_meters_to_pixels(Vector2(-0.75, -2.60)), PHYSICS_UNITS.vector_meters_to_pixels(Vector2(0.75, -2.60)), Color("c4d8d7"), 7.0, true)
