extends SceneTree

const Units = preload("res://scripts/physics/physics_units.gd")
const Profile = preload("res://scripts/physics/anthropometry_profile.gd")
const MassModel = preload("res://scripts/physics/astronaut_mass_model.gd")
const TestScene = preload("res://scenes/test_environment.tscn")

var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_close("1 m = 100 px", Units.meters_to_pixels(1.0), 100.0)
	_check_close("250 px = 2.5 m", Units.pixels_to_meters(250.0), 2.5)
	_check_close("1.2 m/s = 120 px/s", Units.meters_per_second_to_pixels_per_second(1.2), 120.0)
	_check_close("120 px/s = 1.2 m/s", Units.pixels_per_second_to_meters_per_second(120.0), 1.2)
	_check_close("10 N = 1000 engine force units", Units.newtons_to_engine_force(10.0), 1000.0)
	_check_close("1000 engine force units = 10 N", Units.engine_force_to_newtons(1000.0), 10.0)
	_check_close("1 N*s = 100 engine impulse units", Units.newton_seconds_to_engine_impulse(1.0), 100.0)
	_check_close("1 N*m = 10000 engine torque units", Units.newton_meters_to_engine_torque(1.0), 10000.0)
	_check_close("1 kg*m^2 = 10000 engine inertia units", Units.kg_m2_to_engine_inertia(1.0), 10000.0)

	var profile := Profile.new()
	profile.human_mass_kg = 75.0
	profile.real_eva_suit_mass_kg = 145.0
	profile.fictional_suit_mass_ratio = 0.75
	profile.suit_mass_enabled = true
	_check_close("75% EVA suit mass", profile.get_suit_mass_kg(), 108.75)
	_check_close("Total astronaut mass with suit", profile.get_total_mass_kg(), 183.75)

	var model := MassModel.new(profile)
	_check_close("Mass model total with suit", model.get_total_mass_kg(), 183.75)
	profile.suit_mass_enabled = false
	_check_close("Suit toggle off mass", profile.get_suit_mass_kg(), 0.0)
	_check_close("Total astronaut mass without suit", model.get_total_mass_kg(), 75.0)

	var cargo_masses: Array[float] = [10.0, 30.0, 75.0, 150.0]
	_check("Cargo mass cases are ascending", cargo_masses[0] < cargo_masses[1] and cargo_masses[1] < cargo_masses[2] and cargo_masses[2] < cargo_masses[3])

	var scene_instance: Node2D = TestScene.instantiate() as Node2D
	root.add_child(scene_instance)
	await process_frame
	var astronaut_rig: Node2D = scene_instance.get_node_or_null("AstronautRig") as Node2D
	_check("Test scene contains articulated astronaut rig", astronaut_rig != null)
	if astronaut_rig != null:
		_check_close("Articulated rig starts at configured total mass", float(astronaut_rig.call("get_total_mass_kg")), 183.75)
		var segment_nodes: Array = astronaut_rig.get_node("PhysicsBodies").get_children()
		var all_segments_zero_gravity: bool = true
		for segment_node in segment_nodes:
			if segment_node is RigidBody2D:
				all_segments_zero_gravity = all_segments_zero_gravity and is_zero_approx((segment_node as RigidBody2D).gravity_scale)
		_check("All astronaut segments have zero gravity", all_segments_zero_gravity)
	var expected_cargo_masses: Dictionary = {"Cargo10": 10.0, "Cargo30": 30.0, "Cargo75": 75.0, "Cargo150": 150.0}
	for cargo_name in expected_cargo_masses:
		var cargo := scene_instance.get_node_or_null(String(cargo_name)) as RigidBody2D
		_check("Test scene contains " + String(cargo_name), cargo != null)
		if cargo != null:
			_check_close(String(cargo_name) + " mass", cargo.mass, float(expected_cargo_masses[cargo_name]))
			_check_close(String(cargo_name) + " gravity scale is zero", cargo.gravity_scale, 0.0)
	scene_instance.queue_free()
	await process_frame

	print("\nSALVAGE-EVA v0.1.1 TESTS: %d checks, %d failures" % [checks, failures])
	if failures > 0:
		quit(1)
	else:
		quit(0)

func _check(label: String, condition: bool) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _check_close(label: String, actual: float, expected: float, tolerance: float = 0.0001) -> void:
	_check(label, absf(actual - expected) <= tolerance)
