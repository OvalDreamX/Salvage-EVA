class_name ArmIKSolver
extends RefCounted
## Stateless two-bone IK geometry. This script never moves physics bodies.
## The previous elbow reference position selects a continuous IK branch;
## a preferred bend vector is used only as a deterministic fallback.

const EPSILON: float = 0.001

static func clamp_direction_to_arc(
	direction: Vector2,
	center_direction: Vector2,
	arc_degrees: float
) -> Vector2:
	var normalized_center: Vector2 = center_direction.normalized()
	if normalized_center.length_squared() <= EPSILON:
		normalized_center = Vector2.LEFT
	var normalized_direction: Vector2 = direction.normalized()
	if normalized_direction.length_squared() <= EPSILON:
		return normalized_center

	var half_arc_rad: float = deg_to_rad(clampf(arc_degrees, 1.0, 359.0) * 0.5)
	var angular_offset: float = wrapf(
		normalized_center.angle_to(normalized_direction),
		-PI,
		PI
	)
	return normalized_center.rotated(clampf(angular_offset, -half_arc_rad, half_arc_rad)).normalized()

static func solve_two_bone(
	shoulder_position: Vector2,
	target_wrist_position: Vector2,
	upper_arm_length: float,
	forearm_length: float,
	preferred_bend_direction: Vector2,
	previous_elbow_position: Vector2,
	has_previous_elbow: bool
) -> Dictionary:
	if upper_arm_length <= EPSILON or forearm_length <= EPSILON:
		return {"valid": false, "reason": "Bone lengths must be positive."}

	var target_delta: Vector2 = target_wrist_position - shoulder_position
	var target_distance: float = target_delta.length()
	var direction: Vector2 = target_delta.normalized()
	if target_distance <= EPSILON:
		direction = preferred_bend_direction.normalized().rotated(-PI * 0.5)
		if direction.length_squared() <= EPSILON:
			direction = Vector2.UP

	var minimum_distance: float = absf(upper_arm_length - forearm_length) + 0.5
	var maximum_distance: float = upper_arm_length + forearm_length - 0.5
	if maximum_distance <= minimum_distance:
		return {"valid": false, "reason": "Bone lengths leave no stable reachable interval."}

	var clamped_distance: float = clampf(target_distance, minimum_distance, maximum_distance)
	var reachable_wrist: Vector2 = shoulder_position + direction * clamped_distance
	var along_axis: float = (
		upper_arm_length * upper_arm_length
		- forearm_length * forearm_length
		+ clamped_distance * clamped_distance
	) / (2.0 * clamped_distance)
	var height_squared: float = upper_arm_length * upper_arm_length - along_axis * along_axis
	var height: float = sqrt(maxf(0.0, height_squared))
	var base_position: Vector2 = shoulder_position + direction * along_axis
	var perpendicular: Vector2 = direction.rotated(PI * 0.5)
	var candidate_a: Vector2 = base_position + perpendicular * height
	var candidate_b: Vector2 = base_position - perpendicular * height

	var preferred_bend: Vector2 = preferred_bend_direction.normalized()
	if preferred_bend.length_squared() <= EPSILON:
		preferred_bend = perpendicular

	var elbow_position: Vector2
	var elbow_branch: String
	if has_previous_elbow:
		# Select the mathematically valid solution nearest the actual elbow from
		# the previous physics state. This preserves branch continuity as the
		# cursor moves through the full reach sector and while the torso drifts.
		var distance_a: float = candidate_a.distance_squared_to(previous_elbow_position)
		var distance_b: float = candidate_b.distance_squared_to(previous_elbow_position)
		if distance_a <= distance_b:
			elbow_position = candidate_a
			elbow_branch = "A_CONTINUOUS"
		else:
			elbow_position = candidate_b
			elbow_branch = "B_CONTINUOUS"
	else:
		# Deterministic initial fallback when no physical elbow pose is available.
		var bend_score_a: float = (candidate_a - base_position).dot(preferred_bend)
		var bend_score_b: float = (candidate_b - base_position).dot(preferred_bend)
		if bend_score_a >= bend_score_b:
			elbow_position = candidate_a
			elbow_branch = "A_POLE"
		else:
			elbow_position = candidate_b
			elbow_branch = "B_POLE"

	return {
		"valid": true,
		"shoulder_position": shoulder_position,
		"elbow_position": elbow_position,
		"wrist_position": reachable_wrist,
		"requested_wrist_position": target_wrist_position,
		"target_distance": target_distance,
		"reachable_distance": clamped_distance,
		"maximum_reach": maximum_distance,
		"minimum_reach": minimum_distance,
		"reach_error": target_wrist_position.distance_to(reachable_wrist),
		"elbow_branch": elbow_branch,
		"elbow_height": height,
		"preferred_bend_direction": preferred_bend
	}


static func point_to_segment_distance(point: Vector2, segment_start: Vector2, segment_end: Vector2) -> float:
	var segment: Vector2 = segment_end - segment_start
	var length_squared: float = segment.length_squared()
	if length_squared <= EPSILON:
		return point.distance_to(segment_start)
	var projection: float = clampf((point - segment_start).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(segment_start + segment * projection)

static func calculate_head_clearance(
	head_center: Vector2,
	head_radius: float,
	shoulder_position: Vector2,
	elbow_position: Vector2,
	wrist_position: Vector2,
	grip_position: Vector2,
	upper_arm_radius: float,
	forearm_radius: float,
	hand_radius: float
) -> float:
	## Signed visual clearance: positive means all three arm capsules clear the head circle.
	var upper_clearance: float = point_to_segment_distance(
		head_center, shoulder_position, elbow_position
	) - head_radius - upper_arm_radius
	var forearm_clearance: float = point_to_segment_distance(
		head_center, elbow_position, wrist_position
	) - head_radius - forearm_radius
	var hand_clearance: float = point_to_segment_distance(
		head_center, wrist_position, grip_position
	) - head_radius - hand_radius
	return minf(upper_clearance, minf(forearm_clearance, hand_clearance))

static func solve_grip_target_clear_of_head(
	shoulder_position: Vector2,
	requested_grip_position: Vector2,
	preferred_hand_direction: Vector2,
	upper_arm_length: float,
	forearm_length: float,
	hand_length: float,
	preferred_bend_direction: Vector2,
	previous_elbow_position: Vector2,
	has_previous_elbow: bool,
	previous_hand_orientation_offset_rad: float,
	head_center: Vector2,
	head_radius: float,
	upper_arm_radius: float,
	forearm_radius: float,
	hand_radius: float,
	clearance_margin: float = 0.25,
	maximum_hand_orientation_offset_degrees: float = 60.0
) -> Dictionary:
	## Keeps the grip point near the cursor while rotating the hand as needed
	## to keep the visible upper-arm, forearm and hand capsules clear of the head.
	var safe_grip_target: Vector2 = requested_grip_position
	var target_from_head: Vector2 = safe_grip_target - head_center
	var minimum_head_distance: float = maxf(0.0, head_radius + hand_radius + clearance_margin)
	if target_from_head.length() < minimum_head_distance:
		var projection_direction: Vector2 = target_from_head.normalized()
		if projection_direction.length_squared() <= EPSILON:
			projection_direction = preferred_hand_direction.normalized()
		if projection_direction.length_squared() <= EPSILON:
			projection_direction = Vector2.UP
		safe_grip_target = head_center + projection_direction * minimum_head_distance

	var base_hand_direction: Vector2 = (safe_grip_target - shoulder_position).normalized()
	if base_hand_direction.length_squared() <= EPSILON:
		base_hand_direction = preferred_hand_direction.normalized()
	if base_hand_direction.length_squared() <= EPSILON:
		base_hand_direction = Vector2.UP

	var maximum_steps: int = int(ceil(maximum_hand_orientation_offset_degrees / 5.0))
	var previous_offset_degrees: float = rad_to_deg(previous_hand_orientation_offset_rad)
	var best_safe_solution: Dictionary = {}
	var best_safe_score: float = INF
	var best_fallback_solution: Dictionary = {}
	var best_fallback_clearance: float = -INF

	for step in range(maximum_steps + 1):
		var candidate_offsets: Array = [0.0]
		if step > 0:
			candidate_offsets = [float(step) * 5.0, -float(step) * 5.0]
		for raw_offset_degrees in candidate_offsets:
			var offset_degrees: float = float(raw_offset_degrees)
			if absf(offset_degrees) > maximum_hand_orientation_offset_degrees + 0.001:
				continue
			var offset_rad: float = deg_to_rad(offset_degrees)
			var hand_direction: Vector2 = base_hand_direction.rotated(offset_rad).normalized()
			var requested_wrist: Vector2 = safe_grip_target - hand_direction * hand_length
			var solved: Dictionary = solve_two_bone(
				shoulder_position,
				requested_wrist,
				upper_arm_length,
				forearm_length,
				preferred_bend_direction,
				previous_elbow_position,
				has_previous_elbow
			)
			if not bool(solved.get("valid", false)):
				continue

			var elbow_position: Vector2 = Vector2(solved["elbow_position"])
			var wrist_position: Vector2 = Vector2(solved["wrist_position"])
			var grip_position: Vector2 = wrist_position + hand_direction * hand_length
			var head_clearance: float = calculate_head_clearance(
				head_center,
				head_radius,
				shoulder_position,
				elbow_position,
				wrist_position,
				grip_position,
				upper_arm_radius,
				forearm_radius,
				hand_radius
			)
			var grip_error: float = grip_position.distance_to(safe_grip_target)
			var elbow_travel: float = elbow_position.distance_to(previous_elbow_position) if has_previous_elbow else 0.0
			var score: float = (
				absf(offset_degrees)
				+ 0.5 * absf(offset_degrees - previous_offset_degrees)
				+ grip_error * 2.0
				+ elbow_travel * 0.02
			)
			solved["grip_position"] = grip_position
			solved["hand_direction"] = hand_direction
			solved["hand_orientation_offset_rad"] = offset_rad
			solved["hand_orientation_offset_degrees"] = offset_degrees
			solved["head_clearance_px"] = head_clearance
			solved["grip_error_px"] = grip_error
			solved["effective_requested_grip_position"] = safe_grip_target
			solved["head_target_projected"] = not safe_grip_target.is_equal_approx(requested_grip_position)

			if head_clearance > best_fallback_clearance:
				best_fallback_clearance = head_clearance
				best_fallback_solution = solved.duplicate(true)
			if head_clearance >= clearance_margin and score < best_safe_score:
				best_safe_score = score
				best_safe_solution = solved.duplicate(true)

	if not best_safe_solution.is_empty():
		best_safe_solution["head_clearance_unresolved"] = false
		return best_safe_solution
	if not best_fallback_solution.is_empty():
		best_fallback_solution["head_clearance_unresolved"] = true
		return best_fallback_solution
	return {"valid": false, "reason": "No valid two-bone solution was available for the requested grip point."}
