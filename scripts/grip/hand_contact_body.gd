extends RigidBody2D
## Captures the actual hand-body contact points during the physics integration callback.
## The grip controller consumes this snapshot on the following physics tick.

var _contact_records: Array[Dictionary] = []

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var next_records: Array[Dictionary] = []
	for contact_index in range(state.get_contact_count()):
		var collider_object: Object = state.get_contact_collider_object(contact_index)
		if not (collider_object is Node2D):
			continue
		var collider: Node2D = collider_object as Node2D
		if not is_instance_valid(collider):
			continue
		var hand_contact_world: Vector2 = state.get_contact_local_position(contact_index)
		var collider_contact_world: Vector2 = state.get_contact_collider_position(contact_index)
		next_records.append({
			"collider": collider,
			"world_position": (hand_contact_world + collider_contact_world) * 0.5,
			"hand_contact_world": hand_contact_world,
			"collider_contact_world": collider_contact_world,
			"normal_local": state.get_contact_local_normal(contact_index),
			"impulse": state.get_contact_impulse(contact_index)
		})
	_contact_records = next_records

func get_contact_records() -> Array[Dictionary]:
	return _contact_records.duplicate(true)
