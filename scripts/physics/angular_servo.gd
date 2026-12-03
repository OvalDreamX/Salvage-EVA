extends RefCounted

## Calculates a damped rotational position-servo torque for two connected bodies.
## The effective inertia makes the response less sensitive to body mass distribution.
static func calculate_torque(
	parent_inertia: float,
	child_inertia: float,
	angle_error: float,
	relative_angular_velocity: float,
	natural_frequency_hz: float,
	damping_ratio: float,
	maximum_angular_speed: float,
	maximum_torque: float
) -> float:
	if parent_inertia <= 0.0 or child_inertia <= 0.0:
		return 0.0
	if maximum_torque <= 0.0 or natural_frequency_hz <= 0.0:
		return 0.0

	var effective_inertia: float = (
		parent_inertia * child_inertia
		/ (parent_inertia + child_inertia)
	)
	var natural_frequency: float = TAU * natural_frequency_hz
	var safe_damping_ratio: float = maxf(damping_ratio, 0.001)
	var damping: float = (
		2.0 * safe_damping_ratio * effective_inertia * natural_frequency
	)
	var target_angular_speed: float = (
		angle_error * natural_frequency / (2.0 * safe_damping_ratio)
	)
	if maximum_angular_speed > 0.0:
		target_angular_speed = clampf(
			target_angular_speed,
			-maximum_angular_speed,
			maximum_angular_speed
		)
	var requested_torque: float = damping * (
		target_angular_speed - relative_angular_velocity
	)
	return clampf(requested_torque, -maximum_torque, maximum_torque)
