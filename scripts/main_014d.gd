extends "res://scripts/main_014c.gd"

func _build_hud() -> void:
	super._build_hud()
	var title: Label = get_node_or_null("HUD/StatusPanel/VBoxContainer/Label") as Label
	if is_instance_valid(title):
		title.text = "SALVAGE TEST BAY  /  0.1.4d"
