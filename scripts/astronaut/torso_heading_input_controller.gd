extends Node
## Routes unhandled Q/E key states to the torso heading controller.

var _stabilizer: Node
var _q_held: bool = false
var _e_held: bool = false

func _ready() -> void:
	set_process_unhandled_key_input(true)
	call_deferred("_configure_from_parent")

func _configure_from_parent() -> void:
	var parent: Node = get_parent()
	if is_instance_valid(parent):
		_stabilizer = parent.get_node_or_null("TorsoStabilizer")
	if not is_instance_valid(_stabilizer):
		push_error("TorsoHeadingInputController could not find TorsoStabilizer sibling.")

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event.echo:
		return
	var handled: bool = false
	if key_event.keycode == KEY_Q:
		_q_held = key_event.pressed
		handled = true
	elif key_event.keycode == KEY_E:
		_e_held = key_event.pressed
		handled = true
	if handled:
		_sync_stabilizer()
		get_viewport().set_input_as_handled()

func set_turn_keys(q_held: bool, e_held: bool) -> void:
	_q_held = q_held
	_e_held = e_held
	_sync_stabilizer()

func _sync_stabilizer() -> void:
	if is_instance_valid(_stabilizer):
		_stabilizer.call("set_turn_keys", _q_held, _e_held)

func get_debug_state() -> Dictionary:
	return {"q_held": _q_held, "e_held": _e_held}

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_q_held = false
		_e_held = false
		_sync_stabilizer()
