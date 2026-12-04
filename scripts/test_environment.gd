extends Node2D

@onready var debug_panel: Control = $CanvasLayer/DebugPanel
@onready var consolidated_panel: Control = $CanvasLayer/TorsoStabilizationPanel

func _ready() -> void:
	set_process_unhandled_key_input(true)
	# The original mass/diagnostic panel is superseded by one slider-only panel.
	debug_panel.queue_free()
	consolidated_panel.visible = false

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		consolidated_panel.visible = not consolidated_panel.visible
		get_viewport().set_input_as_handled()
