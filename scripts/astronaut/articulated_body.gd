extends RigidBody2D

## Caches the exact moment of inertia calculated by the active physics backend.
## RigidBody2D.inertia remains zero when automatic inertia is enabled, so read
## the inverse inertia supplied during the body's force-integration callback.
var computed_inertia: float = 0.0

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if state.inverse_inertia > 0.0:
		computed_inertia = 1.0 / state.inverse_inertia
