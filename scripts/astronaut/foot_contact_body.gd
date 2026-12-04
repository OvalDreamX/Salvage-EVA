extends RigidBody2D
## Records external foot contacts from the physics solver, including their geometry.
## This data is a snapshot of the most recent physics integration; it is never
## inferred from Area2D overlap or a raycast.

var _contact_snapshot: Array[Dictionary] = []

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	_contact_snapshot.clear()
	for contact_index in range(state.get_contact_count()):
		var collider: Object = state.get_contact_collider_object(contact_index)
		if not (collider is Node2D):
			continue
		var collider_node: Node2D = collider as Node2D
		if not is_instance_valid(collider_node) or collider_node.is_in_group("astronaut_body"):
			continue

		# Godot reports the contact point in world coordinates. The normal is
		# local to this body and must use the current direct-state transform.
		var contact_world: Vector2 = state.get_contact_local_position(contact_index)
		var normal_local: Vector2 = state.get_contact_local_normal(contact_index)
		var normal_world: Vector2 = state.transform.basis_xform(normal_local).normalized()
		_contact_snapshot.append({
			"collider": collider_node,
			"contact_world": contact_world,
			"normal_world": normal_world,
			"self_velocity_world": state.get_contact_local_velocity_at_position(contact_index),
			"collider_velocity_world": state.get_contact_collider_velocity_at_position(contact_index),
			"impulse_world": state.get_contact_impulse(contact_index)
		})

func get_contact_snapshot() -> Array[Dictionary]:
	return _contact_snapshot.duplicate(true)
