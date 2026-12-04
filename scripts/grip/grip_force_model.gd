class_name GripForceModel
extends RefCounted
## Pure SI-space helpers for the compliant hand-to-surface attachment.

const PIXELS_PER_METER: float = 100.0

static func calculate_spring_damper_force_n(
	anchor_error_px: Vector2,
	relative_velocity_px_s: Vector2,
	stiffness_n_per_m: float,
	damping_ns_per_m: float
) -> Vector2:
	var displacement_m: Vector2 = anchor_error_px / PIXELS_PER_METER
	var relative_velocity_m_s: Vector2 = relative_velocity_px_s / PIXELS_PER_METER
	return displacement_m * maxf(stiffness_n_per_m, 0.0) + relative_velocity_m_s * maxf(damping_ns_per_m, 0.0)

static func clamp_force_n(force_n: Vector2, maximum_force_n: float) -> Vector2:
	return force_n.limit_length(maxf(maximum_force_n, 0.0))

static func update_overload_elapsed(
	current_elapsed: float,
	force_demand_n: float,
	maximum_force_n: float,
	delta: float
) -> float:
	if force_demand_n > maximum_force_n:
		return current_elapsed + maxf(delta, 0.0)
	return 0.0

static func newtons_to_engine_force(force_n: Vector2) -> Vector2:
	return force_n * PIXELS_PER_METER
