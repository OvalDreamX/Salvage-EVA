extends Node
## Minimal target receiver used by the grip-controller integration test.

var is_reaching: bool = false
var last_cursor_target_world: Vector2 = Vector2.ZERO
var target_update_count: int = 0

func set_reaching(value: bool) -> void:
	is_reaching = value

func set_cursor_target_world(target_world: Vector2) -> void:
	last_cursor_target_world = target_world
	target_update_count += 1
