class_name PhysicsUnits
extends RefCounted
## Centralized SI <-> Godot 2D unit conversion.
## Project scale: 100 pixels per metre.

const PIXELS_PER_METER: float = 100.0
const PIXELS_PER_METER_SQUARED: float = PIXELS_PER_METER * PIXELS_PER_METER

static func meters_to_pixels(value_m: float) -> float:
	return value_m * PIXELS_PER_METER

static func pixels_to_meters(value_px: float) -> float:
	return value_px / PIXELS_PER_METER

static func meters_per_second_to_pixels_per_second(value_mps: float) -> float:
	return value_mps * PIXELS_PER_METER

static func pixels_per_second_to_meters_per_second(value_pxps: float) -> float:
	return value_pxps / PIXELS_PER_METER

static func newtons_to_engine_force(value_n: float) -> float:
	# F_engine = m * a_px; a_px = a_m * 100.
	return value_n * PIXELS_PER_METER

static func engine_force_to_newtons(value_engine: float) -> float:
	return value_engine / PIXELS_PER_METER

static func newton_seconds_to_engine_impulse(value_ns: float) -> float:
	return value_ns * PIXELS_PER_METER

static func engine_impulse_to_newton_seconds(value_engine: float) -> float:
	return value_engine / PIXELS_PER_METER

static func newton_meters_to_engine_torque(value_nm: float) -> float:
	# Godot 2D torque uses pixel-distance lever arms: N * px = 100 N*m
	# but the engine's angular inertia is also pixel-scaled. With inertia
	# expressed in kg*px^2, torque scale is 100^2 = 10,000.
	return value_nm * PIXELS_PER_METER_SQUARED

static func engine_torque_to_newton_meters(value_engine: float) -> float:
	return value_engine / PIXELS_PER_METER_SQUARED

static func kg_m2_to_engine_inertia(value_kg_m2: float) -> float:
	return value_kg_m2 * PIXELS_PER_METER_SQUARED

static func engine_inertia_to_kg_m2(value_engine: float) -> float:
	return value_engine / PIXELS_PER_METER_SQUARED
