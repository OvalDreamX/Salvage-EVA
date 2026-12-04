extends PanelContainer
## Consolidated F3 calibration panel. All runtime controls are sliders.

const SERVO_IDS: Array[String] = [
	"neck",
	"left_shoulder", "right_shoulder",
	"left_elbow", "right_elbow",
	"left_wrist", "right_wrist",
	"left_hip", "right_hip",
	"left_knee", "right_knee",
	"left_ankle", "right_ankle"
]

var _rig: Node
var _stabilizer: Node
var _sliders: Dictionary = {}

func _ready() -> void:
	position = Vector2(18.0, 18.0)
	size = Vector2(420.0, 650.0)
	custom_minimum_size = Vector2(420.0, 560.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rig = _find_rig()
	_stabilizer = _rig.get_node_or_null("TorsoStabilizer") if is_instance_valid(_rig) else null
	_build_interface()
	_refresh_values()

func _find_rig() -> Node:
	var ancestor: Node = get_parent()
	while is_instance_valid(ancestor):
		var rig: Node = ancestor.get_node_or_null("AstronautRig")
		if is_instance_valid(rig):
			return rig
		ancestor = ancestor.get_parent()
	return null

func _build_interface() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 5)
	scroll.add_child(layout)
	_add_group(layout, "BODY RESPONSE")
	_add_slider(layout, "Muscle force", 0.0, 2.0, 0.05, "x", 1.0, _on_muscle_force_changed)
	_add_slider(layout, "Rest joint resistance", 0.0, 2.0, 0.05, "x", 1.0, _on_rest_resistance_changed)
	_add_group(layout, "STABILIZATION")
	_add_slider(layout, "Overall strength", 0.0, 2.0, 0.05, "x", 1.0, _on_overall_strength_changed)
	_add_slider(layout, "Free-floating strength", 0.0, 1.0, 0.01, "x", 0.02, _on_free_strength_changed)
	_add_slider(layout, "Braced strength", 0.0, 1.0, 0.05, "x", 1.0, _on_braced_strength_changed)
	_add_slider(layout, "Heading rotation", 10.0, 360.0, 5.0, " deg/s", 120.0, _on_heading_rate_changed)
	_add_group(layout, "INPUT")
	_add_slider(layout, "Hand mouse sensitivity", 0.01, 0.50, 0.01, "", 0.10, _on_mouse_sensitivity_changed)
	_add_group(layout, "EQUIPMENT / VISUALS")
	var suit_default: float = 1.0
	var overlay_default: float = 0.0
	if is_instance_valid(_rig):
		var profile: Object = _rig.get("anthropometry_profile")
		if profile != null:
			suit_default = 1.0 if bool(profile.get("suit_mass_enabled")) else 0.0
		overlay_default = 1.0 if bool(_rig.call("get_rig_debug_visible")) else 0.0
	_add_slider(layout, "Suit mass", 0.0, 1.0, 1.0, "", suit_default, _on_suit_mass_changed)
	_add_slider(layout, "Rig debug overlay", 0.0, 1.0, 1.0, "", overlay_default, _on_rig_debug_changed)

func _add_group(parent: VBoxContainer, heading: String) -> void:
	var label := Label.new()
	label.text = heading
	label.add_theme_font_size_override("font_size", 13)
	parent.add_child(label)

func _add_slider(
	parent: VBoxContainer,
	caption: String,
	minimum: float,
	maximum: float,
	step: float,
	suffix: String,
	initial_value: float,
	callback: Callable
) -> void:
	var caption_label := Label.new()
	caption_label.text = caption
	parent.add_child(caption_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = clampf(initial_value, minimum, maximum)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 18.0
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 72.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	var format: String = "%.0f" if suffix == " deg/s" or step >= 1.0 else ("%.2f" if suffix == "x" else "%.2f")
	value_label.text = (format % slider.value) + suffix
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = (format % value) + suffix
		callback.call(value)
	)
	_sliders[caption] = slider

func _refresh_values() -> void:
	if not is_instance_valid(_rig):
		return
	var stabilizer_state: Dictionary = _stabilizer.call("get_debug_state") if is_instance_valid(_stabilizer) else {}
	_set_slider("Overall strength", float(stabilizer_state.get("overall_strength", 1.0)))
	_set_slider("Free-floating strength", float(stabilizer_state.get("free_floating_strength", 0.02)))
	_set_slider("Braced strength", float(stabilizer_state.get("braced_strength", 1.0)))
	_set_slider("Heading rotation", float(stabilizer_state.get("heading_rotation_rate_deg_s", 120.0)))
	_set_slider("Hand mouse sensitivity", float(_rig.call("get_mouse_sensitivity")))
	_on_muscle_force_changed(1.0)
	_on_rest_resistance_changed(1.0)

func _set_slider(caption: String, value: float) -> void:
	var slider: HSlider = _sliders.get(caption) as HSlider
	if is_instance_valid(slider):
		slider.set_value_no_signal(value)
		var row: HBoxContainer = slider.get_parent() as HBoxContainer
		var value_label: Label = row.get_child(1) as Label if row.get_child_count() > 1 else null
		if is_instance_valid(value_label):
			var suffix: String = " deg/s" if caption == "Heading rotation" else ("x" if caption in ["Overall strength", "Free-floating strength", "Braced strength"] else "")
			var format: String = "%.0f" if caption == "Heading rotation" else "%.2f"
			value_label.text = (format % value) + suffix

func _on_muscle_force_changed(value: float) -> void:
	_apply_servo_multipliers(value, _current_slider_value("Rest joint resistance", 1.0))

func _on_rest_resistance_changed(value: float) -> void:
	_apply_servo_multipliers(_current_slider_value("Muscle force", 1.0), value)

func _apply_servo_multipliers(muscle_force: float, rest_resistance: float) -> void:
	if not is_instance_valid(_rig):
		return
	for joint_id in SERVO_IDS:
		var servo: Node = _rig.call("get_servo", joint_id) as Node
		if is_instance_valid(servo):
			servo.call("set_strength_multipliers", muscle_force, rest_resistance)

func _current_slider_value(caption: String, fallback: float) -> float:
	var slider: HSlider = _sliders.get(caption) as HSlider
	return slider.value if is_instance_valid(slider) else fallback

func _on_overall_strength_changed(value: float) -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_overall_strength", value)

func _on_free_strength_changed(value: float) -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_free_floating_strength", value)

func _on_braced_strength_changed(value: float) -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_braced_strength", value)

func _on_heading_rate_changed(value: float) -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_heading_rotation_rate", value)

func _on_mouse_sensitivity_changed(value: float) -> void:
	if is_instance_valid(_rig):
		_rig.call("set_mouse_sensitivity", value)

func _on_suit_mass_changed(value: float) -> void:
	if is_instance_valid(_rig):
		_rig.call("set_suit_mass_enabled", value >= 0.5)

func _on_rig_debug_changed(value: float) -> void:
	if is_instance_valid(_rig):
		_rig.call("set_rig_debug_visible", value >= 0.5)
