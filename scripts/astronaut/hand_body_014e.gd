extends "res://scripts/astronaut/hand_body_014d.gd"

## 0.1.4e: robust proximity polling for a held or free-space-latched hand.
## The 0.1.4d Area2D remains for enter/exit events; this query is the reliable
## per-physics-tick fallback when a hand was teleported or overlap cache lags.
const CAPTURE_WORLD_LAYER_014E: int = 1
const CAPTURE_SENSOR_RADIUS_M_014E: float = 0.13
const GRIP_RULES_014E: Script = preload("res://scripts/physics/grip_rules_014c.gd")

var _capture_poll_shape_014e: CircleShape2D

func _ready() -> void:
	super._ready()
	_capture_poll_shape_014e = CircleShape2D.new()
	_capture_poll_shape_014e.radius = PHYSICS_UNITS.meters_to_pixels(CAPTURE_SENSOR_RADIUS_M_014E)

func _try_capture_overlapping_bodies() -> void:
	if not is_control_active and not is_latched:
		return
	if is_gripping or _capture_cooldown > 0.0:
		return
	if not is_inside_tree() or not is_instance_valid(_capture_poll_shape_014e):
		return

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _capture_poll_shape_014e
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = CAPTURE_WORLD_LAYER_014E
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = [get_rid()]

	var hits: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(query, 32)
	var best_target: PhysicsBody2D
	var best_distance: float = INF
	for hit in hits:
		var candidate: Object = hit.get("collider")
		if not (candidate is PhysicsBody2D):
			continue
		var candidate_body := candidate as PhysicsBody2D
		if candidate_body == _suppressed_capture_target:
			continue
		if not GRIP_RULES_014E.can_grab(candidate_body):
			continue
		var distance: float = global_position.distance_squared_to(candidate_body.global_position)
		if distance < best_distance:
			best_distance = distance
			best_target = candidate_body
	if is_instance_valid(best_target):
		try_grab_body(best_target)
