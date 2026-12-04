class_name AnthropometryProfile
extends Resource
## Configurable anthropometric and EVA suit mass profile.
## Human proportions use a simple male/female composite of published de Leva
## segment percentages. Suit distribution is an explicit game-design estimate.

const SEGMENT_IDS: Array[String] = [
	"head_neck", "torso",
	"left_upper_arm", "left_forearm", "left_hand",
	"right_upper_arm", "right_forearm", "right_hand",
	"left_thigh", "left_lower_leg", "left_foot",
	"right_thigh", "right_lower_leg", "right_foot"
]

## Fractions are per segment, so bilateral limbs appear twice in SEGMENT_IDS.
const HUMAN_SEGMENT_MASS_FRACTIONS: Dictionary = {
	"head_neck": 0.0681,
	"torso": 0.4302,
	"upper_arm": 0.0263,
	"forearm": 0.0150,
	"hand": 0.00585,
	"thigh": 0.1447,
	"lower_leg": 0.0457,
	"foot": 0.0133
}

## Segment center of mass as a fraction from proximal (0) to distal (1).
## These are human anatomical reference values; the EVA suit's COM offset is
## approximated by the same segment-local reference until suit CAD exists.
const SEGMENT_COM_FRACTIONS: Dictionary = {
	# Head and neck are combined in this rig, so use a centered approximation.
	"head_neck": 0.5,
	# The combined trunk/pelvis proxy uses the mean de Leva trunk COM fraction.
	"torso": 0.5051,
	"upper_arm": 0.5763,
	"forearm": 0.45665,
	"hand": 0.7687,
	"thigh": 0.38535,
	"lower_leg": 0.44375,
	"foot": 0.42145
}

## Suit estimate: torso-heavy, with the remainder allocated to helmet and limbs.
## Fractions sum to 1.0 across the complete 14-body rig.
const SUIT_SEGMENT_MASS_FRACTIONS: Dictionary = {
	"head_neck": 0.05,
	"torso": 0.58,
	"upper_arm": 0.035,
	"forearm": 0.03,
	"hand": 0.015,
	"thigh": 0.055,
	"lower_leg": 0.035,
	"foot": 0.015
}

@export_group("Human baseline")
@export_range(30.0, 150.0, 0.5) var human_mass_kg: float = 75.0
@export_range(1.3, 2.2, 0.01) var human_height_m: float = 1.75

@export_group("EVA suit baseline")
@export_range(50.0, 200.0, 0.5) var real_eva_suit_mass_kg: float = 145.0
@export_range(0.1, 1.5, 0.01) var fictional_suit_mass_ratio: float = 0.75
@export var suit_mass_enabled: bool = true

@export_group("Grip baseline")
@export_range(50.0, 800.0, 1.0) var reference_peak_handgrip_n: float = 390.0

func get_suit_mass_kg() -> float:
	return real_eva_suit_mass_kg * fictional_suit_mass_ratio if suit_mass_enabled else 0.0

func get_segment_center_of_mass_fraction(segment_id: String) -> float:
	var category: String = _get_mass_category(segment_id)
	return float(SEGMENT_COM_FRACTIONS.get(category, 0.5))

func get_total_mass_kg() -> float:
	return human_mass_kg + get_suit_mass_kg()

func get_segment_mass_breakdown_by_source() -> Dictionary:
	var result: Dictionary = {}
	var suit_mass: float = get_suit_mass_kg()
	for segment_id in SEGMENT_IDS:
		var category: String = _get_mass_category(segment_id)
		var human_segment_mass: float = human_mass_kg * float(HUMAN_SEGMENT_MASS_FRACTIONS[category])
		var suit_segment_mass: float = suit_mass * float(SUIT_SEGMENT_MASS_FRACTIONS[category])
		result[segment_id] = {
			"human_kg": human_segment_mass,
			"suit_kg": suit_segment_mass,
			"total_kg": human_segment_mass + suit_segment_mass
		}
	return result

func get_segment_mass_breakdown() -> Dictionary:
	var result: Dictionary = {}
	var source_breakdown: Dictionary = get_segment_mass_breakdown_by_source()
	for segment_id in SEGMENT_IDS:
		result[segment_id] = float(source_breakdown[segment_id]["total_kg"])
	return result

func get_human_segment_mass_breakdown() -> Dictionary:
	var result: Dictionary = {}
	for segment_id in SEGMENT_IDS:
		var category: String = _get_mass_category(segment_id)
		result[segment_id] = human_mass_kg * float(HUMAN_SEGMENT_MASS_FRACTIONS[category])
	return result

func get_suit_segment_mass_breakdown() -> Dictionary:
	var result: Dictionary = {}
	var suit_mass: float = get_suit_mass_kg()
	for segment_id in SEGMENT_IDS:
		var category: String = _get_mass_category(segment_id)
		result[segment_id] = suit_mass * float(SUIT_SEGMENT_MASS_FRACTIONS[category])
	return result

func get_profile_summary() -> Dictionary:
	return {
		"human_mass_kg": human_mass_kg,
		"suit_mass_kg": get_suit_mass_kg(),
		"total_mass_kg": get_total_mass_kg(),
		"height_m": human_height_m,
		"peak_handgrip_n": reference_peak_handgrip_n,
		"suit_mass_enabled": suit_mass_enabled,
		"segment_masses_kg": get_segment_mass_breakdown()
	}

func _get_mass_category(segment_id: String) -> String:
	if segment_id.begins_with("left_"):
		return segment_id.substr(5)
	if segment_id.begins_with("right_"):
		return segment_id.substr(6)
	return segment_id
