extends RefCounted

## Segment mass fractions based on the de Leva (1996) adult male segment model.
## Applied to a configurable 75 kg reference crewmember. Fractions sum to 1.0.
const REFERENCE_HUMAN_MASS_KG: float = 75.0
const MASS_FRACTIONS := {
	"torso": 0.4346,
	"head": 0.0694,
	"upper_arm": 0.0271,
	"forearm": 0.0162,
	"hand": 0.0061,
	"thigh": 0.1416,
	"shank": 0.0433,
	"foot": 0.0137
}

static func segment_mass(segment: String, side_count: int = 1) -> float:
	return REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS.get(segment, 0.0)) / float(maxi(side_count, 1))

static func total_profile_mass() -> float:
	var total: float = REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS["torso"] + MASS_FRACTIONS["head"])
	for key in ["upper_arm", "forearm", "hand", "thigh", "shank", "foot"]:
		total += REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS[key]) * 2.0
	return total
