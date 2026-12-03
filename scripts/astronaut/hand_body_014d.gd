extends "res://scripts/astronaut/hand_body_014c.gd"

## 0.1.4d restores early proximity capture and makes latch transitions explicit.
const CAPTURE_SENSOR_RADIUS_M_014D: float = 0.13
const UNLOCK_CAPTURE_COOLDOWN_SECONDS_014D: float = 0.20

func _ready() -> void:
	super._ready()
	if not is_instance_valid(_grab_sensor):
		return
	var sensor_collision: CollisionShape2D = _grab_sensor.get_child(0) as CollisionShape2D
	if is_instance_valid(sensor_collision) and sensor_collision.shape is CircleShape2D:
		var sensor_shape: CircleShape2D = sensor_collision.shape as CircleShape2D
		sensor_shape.radius = PHYSICS_UNITS.meters_to_pixels(CAPTURE_SENSOR_RADIUS_M_014D)

func unlock_latch() -> void:
	if is_gripping:
		# Prevent the just-released hand from immediately reconnecting to the same
		# object while the user's click is transitioning back to reach mode.
		if is_instance_valid(grip_target):
			_suppress_current_target_until_sensor_exit()
		else:
			_clear_latch_state_014d()
		release_grip()
		_capture_cooldown = UNLOCK_CAPTURE_COOLDOWN_SECONDS_014D
		return
	_clear_latch_state_014d()

func _clear_latch_state_014d() -> void:
	is_latched = false
	is_relative_mode = false
	mouse_stationary_elapsed = 0.0
	_stationary_window_elapsed = 0.0
	_stationary_window_motion_px = 0.0
	latest_mouse_speed_px_s = 0.0
	relative_target_offset_world = Vector2.ZERO
	latched_target_world = global_position
	control_target_world = global_position

func try_grab_body(target: PhysicsBody2D) -> bool:
	var was_free_space_latched: bool = is_latched and not is_gripping
	if not super.try_grab_body(target):
		return false
	if was_free_space_latched:
		# A free-space latch becomes a surface latch on contact. Rebase the lock
		# to the new object anchor instead of preserving the old world-space gap.
		relative_target_offset_world = Vector2.ZERO
		latched_target_world = grip_anchor_world
		control_target_world = grip_anchor_world
		is_relative_mode = false
	return true

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	# 0.1.4c only polled the sensor while the mouse button was down. A free-space
	# latch must continue its approach/capture after the button is released.
	if is_latched and not is_control_active and not is_gripping and _capture_cooldown <= 0.0:
		_try_capture_overlapping_bodies()
