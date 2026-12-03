extends RefCounted

## SI adapter for Godot 2D physics.
## Godot's 2D length coordinates are pixels. The project defines 100 px = 1 m.
## RigidBody2D.mass is stored directly in kg. Physics forces/torques/impulses
## are converted at the API boundary to preserve SI acceleration and momentum.
const PIXELS_PER_METER: float = 100.0
const PIXELS_PER_METER_SQUARED: float = PIXELS_PER_METER * PIXELS_PER_METER

static func meters_to_pixels(value_m: float) -> float:
	return value_m * PIXELS_PER_METER

static func pixels_to_meters(value_px: float) -> float:
	return value_px / PIXELS_PER_METER

static func vector_meters_to_pixels(value_m: Vector2) -> Vector2:
	return value_m * PIXELS_PER_METER

static func vector_pixels_to_meters(value_px: Vector2) -> Vector2:
	return value_px / PIXELS_PER_METER

static func meters_per_second_to_pixels_per_second(value_m_s: Vector2) -> Vector2:
	return value_m_s * PIXELS_PER_METER

static func pixels_per_second_to_meters_per_second(value_px_s: Vector2) -> Vector2:
	return value_px_s / PIXELS_PER_METER

static func newtons_to_engine_force(force_n: Vector2) -> Vector2:
	return force_n * PIXELS_PER_METER

static func newton_seconds_to_engine_impulse(impulse_ns: Vector2) -> Vector2:
	return impulse_ns * PIXELS_PER_METER

static func newton_meters_to_engine_torque(torque_nm: float) -> float:
	return torque_nm * PIXELS_PER_METER_SQUARED

static func engine_inertia_to_kg_m2(inertia_px: float) -> float:
	return inertia_px / PIXELS_PER_METER_SQUARED

static func kg_m2_to_engine_inertia(inertia_kg_m2: float) -> float:
	return inertia_kg_m2 * PIXELS_PER_METER_SQUARED
