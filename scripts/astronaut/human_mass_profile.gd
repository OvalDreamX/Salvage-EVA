extends RefCounted

## de Leva (1996) segment mass fractions for an adult male.
## Limb fractions describe one limb; each is therefore assigned in full to
## both the left and right segment. Bilateral totals are formed by multiplying
## the per-limb values by two in total_profile_mass().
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

## _side_count is retained for compatibility with 0.1.4 callers. The source
## fractions are already per-side, so this parameter must not divide mass.
static func segment_mass(segment: String, _side_count: int = 1) -> float:
	return REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS.get(segment, 0.0))

static func total_profile_mass() -> float:
	var total: float = REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS["torso"] + MASS_FRACTIONS["head"])
	for key in ["upper_arm", "forearm", "hand", "thigh", "shank", "foot"]:
		total += REFERENCE_HUMAN_MASS_KG * float(MASS_FRACTIONS[key]) * 2.0
	return total
