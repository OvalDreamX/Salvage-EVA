extends "res://scripts/main.gd"

func _build_hud() -> void:
	super._build_hud()
	var title: Label = get_node_or_null("HUD/StatusPanel/VBoxContainer/Label") as Label
	if is_instance_valid(title):
		title.text = "SALVAGE TEST BAY  /  0.1.4c"

func _build_calibration_controls() -> void:
	super._build_calibration_controls()
	var layout: VBoxContainer = _debug_panel.get_child(0) as VBoxContainer
	var divider := HSeparator.new()
	layout.add_child(divider)

	var input_title := Label.new()
	input_title.text = "HAND INPUT CALIBRATION"
	input_title.add_theme_font_size_override("font_size", 14)
	layout.add_child(input_title)

	var row := HBoxContainer.new()
	layout.add_child(row)
	var caption := Label.new()
	caption.text = "Mouse-to-hand ratio"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var value_label := Label.new()
	value_label.text = "0.10x"
	value_label.custom_minimum_size.x = 58.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = 0.02
	slider.max_value = 0.75
	slider.step = 0.01
	slider.value = 0.10
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value: float):
		value_label.text = "%.2fx" % value
		astronaut.call("set_mouse_hand_ratio", value)
	)
	layout.add_child(slider)
