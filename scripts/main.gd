extends Node2D

@onready var astronaut: Node2D = $Astronaut

var _status_label: Label
var _status_elapsed: float = 0.0

func _ready() -> void:
	_build_hud()

func _process(delta: float) -> void:
	_status_elapsed += delta
	if _status_elapsed >= 0.1 and is_instance_valid(_status_label):
		_status_elapsed = 0.0
		_status_label.text = str(astronaut.call("get_status_text"))

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(430.0, 174.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	panel.add_child(layout)

	var title := Label.new()
	title.text = "SALVAGE TEST BAY  /  0.1.2"
	title.add_theme_font_size_override("font_size", 18)
	layout.add_child(title)

	var controls := Label.new()
	controls.text = "LMB: left hand     RMB: right hand\nHold, touch a surface, then drag to push or pull.\nRelease to let go. SHIFT + click releases the selected hand."
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(controls)

	_status_label = Label.new()
	_status_label.text = "L: REST    R: REST    BODY SPEED: 0.0"
	layout.add_child(_status_label)

	var debug_button := Button.new()
	debug_button.text = "Toggle physics debug (F3)"
	debug_button.pressed.connect(_on_debug_button_pressed)
	layout.add_child(debug_button)

	var note := Label.new()
	note.text = "Prototype: physical limbs, zero gravity, cargo mass and grip strength."
	note.add_theme_font_size_override("font_size", 11)
	layout.add_child(note)

func _on_debug_button_pressed() -> void:
	astronaut.call("toggle_debug")
