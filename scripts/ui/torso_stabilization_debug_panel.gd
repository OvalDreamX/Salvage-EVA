extends PanelContainer
## F3 companion panel for torso heading and stabilization calibration.

var _stabilizer: Node
var _enabled_toggle: CheckBox
var _rotation_rate_slider: HSlider
var _overall_strength_slider: HSlider
var _free_strength_slider: HSlider
var _braced_strength_slider: HSlider
var _diagnostics_label: Label
var _refresh_elapsed: float = 0.0

func _ready() -> void:
	position = Vector2(538.0, 18.0)
	size = Vector2(370.0, 430.0)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_stabilizer = _find_stabilizer()
	_build_interface()
	_refresh_values()
	_sync_visibility()

func _process(delta: float) -> void:
	_sync_visibility()
	if not visible:
		return
	_refresh_elapsed += delta
	if _refresh_elapsed >= 0.10:
		_refresh_elapsed = 0.0
		_update_diagnostics()

func _find_stabilizer() -> Node:
	var ancestor: Node = get_parent()
	while is_instance_valid(ancestor):
		var rig: Node = ancestor.get_node_or_null("AstronautRig")
		if is_instance_valid(rig):
			return rig.get_node_or_null("TorsoStabilizer")
		ancestor = ancestor.get_parent()
	return null

func _sync_visibility() -> void:
	var canvas_layer: Node = get_parent()
	if not is_instance_valid(canvas_layer):
		return
	var main_debug_panel: Control = canvas_layer.get_node_or_null("DebugPanel") as Control
	if is_instance_valid(main_debug_panel):
		visible = main_debug_panel.visible

func _build_interface() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 7)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "TORSO HEADING / STABILIZATION"
	title.add_theme_font_size_override("font_size", 16)
	layout.add_child(title)

	var controls := Label.new()
	controls.text = "Q: rotate counterclockwise   E: clockwise\nHeading notch is world-relative and independent of torso rotation."
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.add_theme_font_size_override("font_size", 11)
	layout.add_child(controls)

	_enabled_toggle = CheckBox.new()
	_enabled_toggle.text = "Enable active torso stabilization"
	layout.add_child(_enabled_toggle)
	_enabled_toggle.toggled.connect(func(value: bool):
		if is_instance_valid(_stabilizer):
			_stabilizer.call("set_enabled", value)
	)

	_rotation_rate_slider = _add_slider(layout, "Heading rotation", 10.0, 360.0, 5.0, " deg/s", func(value: float):
		if is_instance_valid(_stabilizer):
			_stabilizer.call("set_heading_rotation_rate", value)
	)
	_overall_strength_slider = _add_slider(layout, "Overall strength", 0.0, 2.0, 0.05, "x", func(value: float):
		if is_instance_valid(_stabilizer):
			_stabilizer.call("set_overall_strength", value)
	)
	_free_strength_slider = _add_slider(layout, "Free-floating strength", 0.0, 1.0, 0.05, "x", func(value: float):
		if is_instance_valid(_stabilizer):
			_stabilizer.call("set_free_floating_strength", value)
	)
	_braced_strength_slider = _add_slider(layout, "Braced strength", 0.0, 1.0, 0.05, "x", func(value: float):
		if is_instance_valid(_stabilizer):
			_stabilizer.call("set_braced_strength", value)
	)

	var separator := HSeparator.new()
	layout.add_child(separator)
	var diagnostics_title := Label.new()
	diagnostics_title.text = "LIVE PHYSICS DIAGNOSTICS"
	diagnostics_title.add_theme_font_size_override("font_size", 13)
	layout.add_child(diagnostics_title)

	_diagnostics_label = Label.new()
	_diagnostics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diagnostics_label.add_theme_font_size_override("font_size", 11)
	_diagnostics_label.text = "Waiting for torso stabilizer..."
	layout.add_child(_diagnostics_label)

	if not is_instance_valid(_stabilizer):
		var warning := Label.new()
		warning.text = "WARNING: TorsoStabilizer is unavailable."
		warning.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35, 1.0))
		layout.add_child(warning)

func _add_slider(
	parent: VBoxContainer,
	caption: String,
	minimum: float,
	maximum: float,
	step: float,
	suffix: String,
	callback: Callable
) -> HSlider:
	var caption_label := Label.new()
	caption_label.text = caption
	parent.add_child(caption_label)
	var row := HBoxContainer.new()
	parent.add_child(row)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 62.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float):
		var number_format: String = "%.0f" if suffix == " deg/s" else "%.2f"
		value_label.text = number_format % value + suffix
		callback.call(value)
	)
	slider.set_meta("value_label", value_label)
	return slider

func _refresh_values() -> void:
	if not is_instance_valid(_stabilizer):
		return
	var state: Dictionary = _stabilizer.call("get_debug_state")
	_enabled_toggle.button_pressed = bool(state.get("enabled", true))
	_set_slider_value(_rotation_rate_slider, float(state.get("heading_rotation_rate_deg_s", 120.0)))
	_set_slider_value(_overall_strength_slider, float(state.get("overall_strength", 1.0)))
	_set_slider_value(_free_strength_slider, float(state.get("free_floating_strength", 0.25)))
	_set_slider_value(_braced_strength_slider, float(state.get("braced_strength", 1.0)))

func _set_slider_value(slider: HSlider, value: float) -> void:
	if not is_instance_valid(slider):
		return
	slider.set_value_no_signal(value)
	var value_label: Label = slider.get_meta("value_label") as Label
	if is_instance_valid(value_label):
		var suffix: String = " deg/s" if slider == _rotation_rate_slider else "x"
		var number_format: String = "%.0f" if slider == _rotation_rate_slider else "%.2f"
		value_label.text = number_format % value + suffix

func _update_diagnostics() -> void:
	if not visible or not is_instance_valid(_diagnostics_label) or not is_instance_valid(_stabilizer):
		return
	var state: Dictionary = _stabilizer.call("get_debug_state")
	var actual_deg: float = rad_to_deg(float(state.get("actual_heading_rad", 0.0)))
	var desired_deg: float = rad_to_deg(float(state.get("desired_heading_rad", 0.0)))
	var error_deg: float = rad_to_deg(float(state.get("heading_error_rad", 0.0)))
	var left_foot_state: String = "BRACED" if bool(state.get("left_foot_braced", false)) else "FREE"
	var right_foot_state: String = "BRACED" if bool(state.get("right_foot_braced", false)) else "FREE"
	_diagnostics_label.text = "ACTUAL %.1f deg   DESIRED %.1f deg\nHEADING ERROR %+.1f deg   OMEGA %+.2f rad/s\nTORQUE raw %+.1f   request %+.1f   applied %+.1f N*m\nLIMIT %.1f N*m   SUPPORT %d   STRENGTH %.2f x\nGRIPS %d   FEET L:%s (%.2f s) R:%s (%.2f s)" % [
		actual_deg,
		desired_deg,
		error_deg,
		float(state.get("angular_velocity_rad_s", 0.0)),
		float(state.get("raw_pd_torque_nm", 0.0)),
		float(state.get("scaled_torque_request_nm", 0.0)),
		float(state.get("applied_torque_nm", 0.0)),
		float(state.get("effective_maximum_torque_nm", 0.0)),
		int(state.get("support_points", 0)),
		float(state.get("support_strength", 0.0)),
		int(state.get("active_grips", 0)),
		left_foot_state,
		float(state.get("left_foot_contact_elapsed", 0.0)),
		right_foot_state,
		float(state.get("right_foot_contact_elapsed", 0.0))
	]
