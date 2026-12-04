extends Node
## Surface component. Add as a child named "GrabbableSurface" to a PhysicsBody2D.

@export var enabled: bool = true
@export_range(0.0, 1.0, 0.01) var grip_strength_multiplier: float = 1.0
@export var surface_label: String = "Grabbable surface"

func _ready() -> void:
	if not (get_parent() is PhysicsBody2D):
		push_warning("GrabbableSurface must be a child of a PhysicsBody2D.")

func is_grabbable() -> bool:
	return enabled and grip_strength_multiplier > 0.0 and get_parent() is PhysicsBody2D

func get_grip_strength_multiplier() -> float:
	return clampf(grip_strength_multiplier, 0.0, 1.0) if enabled else 0.0

func get_surface_label() -> String:
	return surface_label
