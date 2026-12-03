extends RefCounted

const MINIMUM_GRIP_STRENGTH: float = 0.05
const MINIMUM_BREAK_FORCE: float = 350.0
const MAXIMUM_BREAK_FORCE: float = 2500.0

static func get_strength(target: Object) -> float:
	if not (target is Node):
		return 0.0
	var target_node := target as Node
	if not target_node.is_in_group("grabbable"):
		return 0.0
	if not target_node.has_meta("grip_strength"):
		return 0.0
	return clampf(float(target_node.get_meta("grip_strength")), 0.0, 1.0)

static func can_grab(target: Object) -> bool:
	return get_strength(target) >= MINIMUM_GRIP_STRENGTH

static func get_break_force(strength: float) -> float:
	return lerpf(
		MINIMUM_BREAK_FORCE,
		MAXIMUM_BREAK_FORCE,
		clampf(strength, 0.0, 1.0)
	)
