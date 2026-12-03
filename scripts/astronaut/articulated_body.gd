extends RigidBody2D

const PHYSICS_UNITS: Script = preload("res://scripts/physics/physics_units.gd")

## Cached physical moment of inertia in kg*m^2 (not Godot's kg*px^2 value).
var computed_inertia: float = 0.0

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if state.inverse_inertia > 0.0:
		computed_inertia = PHYSICS_UNITS.engine_inertia_to_kg_m2(1.0 / state.inverse_inertia)
