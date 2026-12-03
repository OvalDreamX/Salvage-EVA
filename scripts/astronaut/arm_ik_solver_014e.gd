extends RefCounted

## Two-bone arm IK with near-full geometric flexion and continuity-based
## branch selection. The physical elbow hinge has no angular stop; these small
## singularity margins only keep the position solver numerically well-defined.
## Angles are returned in world space, in radians.
const DEFAULT_MIN_FLEXION_DEGREES: float = 1.0
const DEFAULT_MAX_FLEXION_DEGREES: float = 179.0
const DISTANCE_EPSILON_PX: float = 0.01
const BRANCH_TIE_EPSILON: float = 0.0001

static func solve(
	start_world: Vector2,
	requested_target_world: Vector2,
	upper_length_px: float,
	lower_length_px: float,
	previous_elbow_world: Vector2,
	preferred_bend_world: Vector2,
	fallback_bend_sign: float = 1.0,
	minimum_flexion_degrees: float = DEFAULT_MIN_FLEXION_DEGREES,
	maximum_flexion_degrees: float = DEFAULT_MAX_FLEXION_DEGREES
) -> Dictionary:
	if upper_length_px <= 0.0 or lower_length_px <= 0.0:
		return {}

	var minimum_flexion: float = deg_to_rad(clampf(
		minimum_flexion_degrees, 1.0, 80.0
	))
	var maximum_flexion: float = deg_to_rad(clampf(
		maximum_flexion_degrees,
		rad_to_deg(minimum_flexion) + 1.0,
		179.0
	))
	if maximum_flexion <= minimum_flexion:
		return {}

	# For two rigid segments, the hand-to-shoulder distance is determined by
	# their lengths and the relative elbow flexion. This keeps the arm away
	# from both the straight-arm singularity and the fully folded singularity.
	var minimum_reach: float = sqrt(maxf(
		0.0,
		upper_length_px * upper_length_px
		+ lower_length_px * lower_length_px
		+ 2.0 * upper_length_px * lower_length_px * cos(maximum_flexion)
	))
	var maximum_reach: float = sqrt(maxf(
		0.0,
		upper_length_px * upper_length_px
		+ lower_length_px * lower_length_px
		+ 2.0 * upper_length_px * lower_length_px * cos(minimum_flexion)
	))
	minimum_reach = maxf(minimum_reach, absf(upper_length_px - lower_length_px) + DISTANCE_EPSILON_PX)
	if maximum_reach <= minimum_reach:
		return {}

	var displacement: Vector2 = requested_target_world - start_world
	var requested_distance: float = displacement.length()
	var direction: Vector2 = Vector2.DOWN
	if requested_distance > 0.001:
		direction = displacement / requested_distance
	var solved_distance: float = clampf(requested_distance, minimum_reach, maximum_reach)
	var solved_target_world: Vector2 = start_world + direction * solved_distance

	var shoulder_cosine: float = (
		upper_length_px * upper_length_px
		+ solved_distance * solved_distance
		- lower_length_px * lower_length_px
	) / (2.0 * upper_length_px * solved_distance)
	var shoulder_offset: float = acos(clampf(shoulder_cosine, -1.0, 1.0))

	var positive_solution: Dictionary = _make_solution(
		start_world, solved_target_world, direction, upper_length_px,
		shoulder_offset, 1.0
	)
	var negative_solution: Dictionary = _make_solution(
		start_world, solved_target_world, direction, upper_length_px,
		shoulder_offset, -1.0
	)

	# Prefer the branch nearest the last desired elbow location. Unlike choosing
	# a sign from cursor height, this remains stable as the cursor crosses the
	# shoulder line. The preferred bend vector resolves exact/near ties.
	var positive_elbow: Vector2 = positive_solution["elbow"]
	var negative_elbow: Vector2 = negative_solution["elbow"]
	var positive_error: float = positive_elbow.distance_squared_to(previous_elbow_world)
	var negative_error: float = negative_elbow.distance_squared_to(previous_elbow_world)
	var selected: Dictionary
	if absf(positive_error - negative_error) <= BRANCH_TIE_EPSILON:
		var line_normal := Vector2(-direction.y, direction.x)
		var preferred_perpendicular: Vector2 = preferred_bend_world - direction * preferred_bend_world.dot(direction)
		var preferred_score: float = preferred_perpendicular.dot(line_normal)
		var selected_sign: float = signf(preferred_score)
		if is_zero_approx(selected_sign):
			selected_sign = signf(fallback_bend_sign)
		if is_zero_approx(selected_sign):
			selected_sign = 1.0
		selected = positive_solution if selected_sign > 0.0 else negative_solution
	else:
		selected = positive_solution if positive_error < negative_error else negative_solution

	var elbow_world: Vector2 = selected["elbow"]
	var upper_angle: float = (elbow_world - start_world).angle() - PI * 0.5
	var lower_angle: float = (solved_target_world - elbow_world).angle() - PI * 0.5
	var relative_elbow_angle: float = wrapf(lower_angle - upper_angle, -PI, PI)
	selected["target"] = solved_target_world
	selected["upper_angle"] = upper_angle
	selected["lower_angle"] = lower_angle
	selected["relative_elbow_angle"] = relative_elbow_angle
	selected["flexion_degrees"] = rad_to_deg(absf(relative_elbow_angle))
	selected["extension_limited"] = requested_distance > maximum_reach
	selected["folding_limited"] = requested_distance < minimum_reach
	selected["minimum_reach_px"] = minimum_reach
	selected["maximum_reach_px"] = maximum_reach
	return selected

static func _make_solution(
	start_world: Vector2,
	target_world: Vector2,
	direction: Vector2,
	upper_length_px: float,
	shoulder_offset: float,
	bend_sign: float
) -> Dictionary:
	var elbow_world: Vector2 = start_world + direction.rotated(bend_sign * shoulder_offset) * upper_length_px
	return {
		"elbow": elbow_world,
		"bend_sign": bend_sign,
		"target": target_world
	}
