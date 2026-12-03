extends Node2D

@onready var astronaut: Node2D = $Astronaut

var _status_label: Label
var _status_elapsed: float = 0.0
var _debug_panel: PanelContainer
var _arm_strength_value: Label
var _arm_response_value: Label
var _joint_stiffness_value: Label

func _ready() -> void:
	_build_hud()
	if astronaut.has_signal("debug_toggled"):
		astronaut.connect("debug_toggled", _on_debug_toggled)
	else:
		_status_label.text = "ERROR: astronaut rig script did not load. Check the first script error."
		push_error("Astronaut node is missing debug_toggled; astronaut_rig.gd may not have loaded.")

func _process(delta: float) -> void:
	if not is_instance_valid(_status_label) or not astronaut.has_method("get_status_text"):
		return
	_status_elapsed += delta
	if _status_elapsed >= 0.1:
		_status_elapsed = 0.0
		_status_label.text = str(astronaut.call("get_status_text"))

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(440.0, 160.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	panel.add_child(layout)

	var title := Label.new()
	title.text = "SALVAGE TEST BAY  /  0.1.4b"
	title.add_theme_font_size_override("font_size", 18)
	layout.add_child(title)

	var controls := Label.new()
	controls.text = "LMB: left hand     RMB: right hand\nHold, touch a surface, then drag to push or pull.\nCTRL: charge a braced-foot kick. F3: physics calibration."
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(controls)

	_status_label = Label.new()
	_status_label.text = "L: REST    R: REST    SPEED: 0.00 m/s    MASS: 75.0 kg"
	layout.add_child(_status_label)

	var debug_button := Button.new()
	debug_button.text = "Physics calibration (F3)"
	debug_button.pressed.connect(_on_debug_button_pressed)
	layout.add_child(debug_button)

	var note := Label.new()
	note.text = "SI scale: 100 px = 1 m | mass: kg | force: N | torque: N*m"
	note.add_theme_font_size_override("font_size", 11)
	layout.add_child(note)

	_debug_panel = PanelContainer.new()
	_debug_panel.name = "PhysicsCalibrationPanel"
	_debug_panel.position = Vector2(900.0, 18.0)
	_debug_panel.custom_minimum_size = Vector2(350.0, 390.0)
	_debug_panel.visible = false
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(_debug_panel)
	_build_calibration_controls()

func _build_calibration_controls() -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	_debug_panel.add_child(layout)

	var title := Label.new()
	title.text = "F3 / PHYSICS CALIBRATION"
	title.add_theme_font_size_override("font_size", 17)
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Live controls; values are multipliers, not physical unit replacements."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(subtitle)

	var arm_group := Label.new()
	arm_group.text = "ARM ACTUATION"
	arm_group.add_theme_font_size_override("font_size", 14)
	layout.add_child(arm_group)
	_arm_strength_value = _add_slider(layout, "Motor force", 0.25, 3.0, 1.0, "x", func(value: float):
		astronaut.call("set_arm_motor_strength", value)
	)
	_arm_response_value = _add_slider(layout, "Arm tracking response", 3.0, 12.0, 8.0, " Hz", func(value: float):
		astronaut.call("set_arm_response_hz", value)
	)
	var posture_group := Label.new()
	posture_group.text = "JOINT / SUIT RESISTANCE"
	posture_group.add_theme_font_size_override("font_size", 14)
	layout.add_child(posture_group)
	_joint_stiffness_value = _add_slider(layout, "Joint stiffness", 0.25, 2.5, 1.0, "x", func(value: float):
		astronaut.call("set_joint_stiffness_multiplier", value)
	)

	var separator := HSeparator.new()
	layout.add_child(separator)
	var equipment_title := Label.new()
	equipment_title.text = "EVA EQUIPMENT"
	equipment_title.add_theme_font_size_override("font_size", 14)
	layout.add_child(equipment_title)

	var suit_toggle := CheckBox.new()
	suit_toggle.text = "Equip EVA suit + life-support backpack"
	suit_toggle.button_pressed = false
	suit_toggle.toggled.connect(func(enabled: bool):
		astronaut.call("set_suit_equipped", enabled)
	)
	layout.add_child(suit_toggle)

	var mass_note := Label.new()
	mass_note.text = "Human: 75 kg | EVA system: 113.6 kg | Equipped total: 188.6 kg"
	mass_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mass_note.add_theme_font_size_override("font_size", 11)
	layout.add_child(mass_note)

	var close_button := Button.new()
	close_button.text = "Close (F3)"
	close_button.pressed.connect(_on_debug_button_pressed)
	layout.add_child(close_button)

func _add_slider(parent: VBoxContainer, caption: String, minimum: float, maximum: float, initial: float, suffix: String, callback: Callable) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var value_label := Label.new()
	value_label.text = "%.2f%s" % [initial, suffix]
	value_label.custom_minimum_size.x = 58.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = initial
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value: float):
		value_label.text = "%.2f%s" % [value, suffix]
		callback.call(value)
	)
	parent.add_child(slider)
	return value_label

func _on_debug_button_pressed() -> void:
	astronaut.call("toggle_debug")

func _on_debug_toggled(visible: bool) -> void:
	_debug_panel.visible = visible
