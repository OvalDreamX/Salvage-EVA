extends RefCounted

## Analytic two-link inverse kinematics shared by arm and leg controllers.
## Returns the solved target and middle-joint position without moving bodies.

static func solve(
	start: Vector2,
	target: Vector2,
	upper_length: float,
	lower_length: float,
	bend_sign: float
) -> Dictionary:
	if upper_length <= 0.0 or lower_length <= 0.0:
		return {}

	var displacement: Vector2 = target - start
	var requested_distance: float = displacement.length()
	var direction: Vector2 = Vector2.UP
	if requested_distance > 0.001:
		direction = displacement / requested_distance

	var minimum_reach: float = absf(upper_length - lower_length) + 0.01
	var maximum_reach: float = maxf(minimum_reach, upper_length + lower_length - 0.01)
	var solved_distance: float = clampf(requested_distance, minimum_reach, maximum_reach)
	var solved_target: Vector2 = start + direction * solved_distance

	var cosine: float = (
		upper_length * upper_length
		+ solved_distance * solved_distance
		- lower_length * lower_length
	) / (2.0 * upper_length * solved_distance)
	var shoulder_offset: float = acos(clampf(cosine, -1.0, 1.0))
	var elbow_direction: Vector2 = Vector2.RIGHT.rotated(
		direction.angle() + signf(bend_sign) * shoulder_offset
	)
	var elbow: Vector2 = start + elbow_direction * upper_length

	return {
		"target": solved_target,
		"elbow": elbow,
		"upper_angle": (elbow - start).angle() - PI * 0.5,
		"lower_angle": (solved_target - elbow).angle() - PI * 0.5
	}
