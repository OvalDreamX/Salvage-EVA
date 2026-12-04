class_name AstronautMassModel
extends RefCounted
## Converts the anthropometry resource into a per-segment mass allocation.

var profile: AnthropometryProfile

func _init(source_profile: AnthropometryProfile) -> void:
	profile = source_profile

func get_total_mass_kg() -> float:
	return profile.get_total_mass_kg()

func get_mass_breakdown() -> Dictionary:
	return profile.get_profile_summary()

func get_segment_mass_breakdown() -> Dictionary:
	return profile.get_segment_mass_breakdown()

func get_segment_mass_breakdown_by_source() -> Dictionary:
	return profile.get_segment_mass_breakdown_by_source()
