extends Node2D

@onready var astronaut_rig: Node2D = $AstronautRig
@onready var suit_toggle: CheckBox = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/SuitMassToggle
@onready var rig_debug_toggle: CheckBox = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/RigDebugToggle
@onready var mass_total_label: Label = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/MassTotalLabel
@onready var mass_breakdown_label: Label = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/MassBreakdownLabel
@onready var rig_status_label: Label = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/RigStatusLabel
@onready var grip_status_label: Label = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/GripStatusLabel
@onready var mouse_sensitivity_slider: HSlider = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/MouseSensitivitySlider
@onready var mouse_sensitivity_value_label: Label = $CanvasLayer/DebugPanel/PanelContainer/Margin/VBox/MouseSensitivityValueLabel

var _debug_refresh_elapsed: float = 0.0

func _ready() -> void:
	var profile: AnthropometryProfile = astronaut_rig.get("anthropometry_profile") as AnthropometryProfile
	if profile == null:
		push_error("Test environment could not access the astronaut anthropometry profile.")
		return
	suit_toggle.button_pressed = profile.suit_mass_enabled
	suit_toggle.toggled.connect(_on_suit_mass_toggled)
	rig_debug_toggle.button_pressed = bool(astronaut_rig.call("get_rig_debug_visible"))
	rig_debug_toggle.toggled.connect(_on_rig_debug_toggled)
	mouse_sensitivity_slider.value = float(astronaut_rig.call("get_mouse_sensitivity"))
	mouse_sensitivity_slider.value_changed.connect(_on_mouse_sensitivity_changed)
	_update_debug_text()

func _process(delta: float) -> void:
	_debug_refresh_elapsed += delta
	if _debug_refresh_elapsed >= 0.10:
		_debug_refresh_elapsed = 0.0
		if is_instance_valid(grip_status_label):
			grip_status_label.text = _format_grip_status()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		$CanvasLayer/DebugPanel.visible = not $CanvasLayer/DebugPanel.visible

func _on_suit_mass_toggled(enabled: bool) -> void:
	astronaut_rig.call("set_suit_mass_enabled", enabled)
	_update_debug_text()

func _on_rig_debug_toggled(enabled: bool) -> void:
	astronaut_rig.call("set_rig_debug_visible", enabled)

func _on_mouse_sensitivity_changed(value: float) -> void:
	astronaut_rig.call("set_mouse_sensitivity", value)
	mouse_sensitivity_value_label.text = "%.2f" % value

func _update_debug_text() -> void:
	var profile: AnthropometryProfile = astronaut_rig.get("anthropometry_profile") as AnthropometryProfile
	var summary: Dictionary = profile.get_profile_summary()
	var source_data: Dictionary = astronaut_rig.call("get_mass_breakdown_by_source")
	mass_total_label.text = "HUMAN: %.2f kg    SUIT: %.2f kg\nTOTAL ASTRONAUT: %.2f kg\nPEAK HANDGRIP REFERENCE: %.0f N" % [
		float(summary["human_mass_kg"]),
		float(summary["suit_mass_kg"]),
		float(astronaut_rig.call("get_total_mass_kg")),
		float(summary["peak_handgrip_n"])
	]
	var mass_lines: Array[String] = [
		"MASS DISTRIBUTION (HUMAN + SUIT)",
		_format_mass_category(source_data, "head_neck", "HEAD / NECK", false),
		_format_mass_category(source_data, "torso", "TORSO", false),
		_format_mass_category(source_data, "left_upper_arm", "UPPER ARMS (each)", false),
		_format_mass_category(source_data, "left_forearm", "FOREARMS (each)", false),
		_format_mass_category(source_data, "left_hand", "HANDS (each)", false),
		_format_mass_category(source_data, "left_thigh", "THIGHS (each)", false),
		_format_mass_category(source_data, "left_lower_leg", "LOWER LEGS (each)", false),
		_format_mass_category(source_data, "left_foot", "FEET (each)", false)
	]
	mass_breakdown_label.text = "\n".join(mass_lines)
	rig_status_label.text = "%d PHYSICAL SEGMENTS  |  %d PIN JOINTS\n%d TORQUE-LIMITED PD SERVOS\nZERO GRAVITY  |  SELF-COLLISION DISABLED\nF3: SHOW / HIDE DEBUG PANEL" % [
		int(astronaut_rig.call("get_body_count")),
		int(astronaut_rig.call("get_joint_count")),
		int(astronaut_rig.call("get_servo_count"))
	] + "\nLMB: LEFT ARM  |  RMB: RIGHT ARM  |  HOLD TO REACH\nSHIFT + CLICK: FORCE RELEASE"
	grip_status_label.text = _format_grip_status()
	mouse_sensitivity_value_label.text = "%.2f" % float(astronaut_rig.call("get_mouse_sensitivity"))

func _format_grip_status() -> String:
	var grip_records: Array = astronaut_rig.call("get_hand_grip_debug_data")
	var input_state: Dictionary = astronaut_rig.call("get_input_debug_state")
	var cursor_status: String = "CAPTURED" if bool(input_state.get("mouse_captured", false)) else "VISIBLE"
	var lines: Array[String] = ["HAND GRIP STATUS  |  CURSOR %s  |  SENS %.2f" % [cursor_status, float(input_state.get("mouse_sensitivity", 0.10))]]
	for record in grip_records:
		var relative_displacement: Vector2 = Vector2(record.get("relative_mouse_displacement_world", Vector2.ZERO))
		lines.append("%s: %s | candidates %d | contacts %d\nforce %.1f / %.1f N | overload %.3f / %.2f s\nrelative displacement: %.1f, %.1f px" % [
			String(record.get("side", "")).to_upper(),
			String(record.get("state", "UNKNOWN")),
			int(record.get("candidate_count", 0)),
			int(record.get("contact_count", 0)),
			float(record.get("required_force_magnitude_n", 0.0)),
			float(record.get("maximum_grip_force_n", 0.0)),
			float(record.get("overload_elapsed_seconds", 0.0)),
			float(record.get("overload_grace_seconds", 0.08)),
			relative_displacement.x,
			relative_displacement.y
		])
	return "\n".join(lines)

func _format_mass_category(source_data: Dictionary, segment_id: String, label_text: String, double_for_pair: bool) -> String:
	var entry: Dictionary = source_data[segment_id]
	var multiplier: float = 2.0 if double_for_pair else 1.0
	return "%s: %.2f + %.2f = %.2f kg" % [
		label_text,
		float(entry["human_kg"]) * multiplier,
		float(entry["suit_kg"]) * multiplier,
		float(entry["total_kg"]) * multiplier
	]
