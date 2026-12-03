extends "res://scripts/astronaut/astronaut_rig_014c.gd"

## 0.1.4d: earlier hand capture, deterministic latch transitions, and a stronger
## articulated leg extension. No direct impulse is applied to the astronaut.
const HAND_BODY_014D: Script = preload("res://scripts/astronaut/hand_body_014d.gd")

const KICK_014D_MIN_TORQUE_NM: float = 80.0
const KICK_014D_MAX_TORQUE_NM: float = 220.0
const KICK_014D_MIN_DURATION_S: float = 0.28
const KICK_014D_MAX_DURATION_S: float = 0.50
const KICK_014D_HIP_LIMIT_DEGREES: float = 68.0
const KICK_014D_ALIGNMENT_DOT: float = 0.55
const KICK_014D_FEEDBACK_SECONDS: float = 1.15

var _kick_feedback_text_014d: String = ""
var _kick_feedback_time_014d: float = 0.0

func _create_hand(hand_name: String, local_position: Vector2, rest_offset: Vector2) -> RigidBody2D:
	var hand: RigidBody2D = HAND_BODY_014D.new() as RigidBody2D
	hand.name = hand_name
	hand.add_to_group("astronaut")
	hand.collision_layer = ASTRONAUT_LAYER
	hand.collision_mask = WORLD_LAYER
	hand.call("configure", self, torso, rest_offset)
	add_child(hand)
	hand.global_position = torso.to_global(local_position)
	hand.global_rotation = torso.global_rotation
	_body_parts.append(hand)
	return hand

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _kick_feedback_time_014d > 0.0:
		_kick_feedback_time_014d = maxf(0.0, _kick_feedback_time_014d - delta)
		if _kick_feedback_time_014d <= 0.0:
			_kick_feedback_text_014d = ""
		queue_redraw()

func _update_kick_preview(cursor_world: Vector2) -> void:
	_kick_preview.clear()
	var best_score: float = INF
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state

	for foot_data in _feet:
		var foot: RigidBody2D = foot_data["body"]
		var contacting_surface: PhysicsBody2D
		for candidate in foot.get_colliding_bodies():
			if candidate is PhysicsBody2D and not candidate.is_in_group("astronaut"):
				contacting_surface = candidate as PhysicsBody2D
				break

		var is_braced: bool = is_instance_valid(contacting_surface)
		var push_into_surface: Vector2 = Vector2.ZERO
		if is_braced:
			var toward_surface: Vector2 = (contacting_surface.global_position - foot.global_position).normalized()
			if toward_surface.length_squared() > 0.0001:
				var ray_start: Vector2 = foot.global_position - toward_surface * PHYSICS_UNITS.meters_to_pixels(0.30)
				var ray_end: Vector2 = foot.global_position + toward_surface * PHYSICS_UNITS.meters_to_pixels(0.30)
				var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(ray_start, ray_end)
				query.collision_mask = WORLD_LAYER
				query.exclude = [foot.get_rid()]
				var hit: Dictionary = space_state.intersect_ray(query)
				if not hit.is_empty():
					var outward_normal: Vector2 = hit.get("normal", Vector2.ZERO)
					push_into_surface = kick_push_direction_from_surface_normal_014c(outward_normal)
				else:
					# The candidate centre is a usable fallback for simple convex props.
					push_into_surface = toward_surface

		var score: float = foot.global_position.distance_squared_to(cursor_world)
		if is_braced:
			score -= 1.0e9
		if score < best_score:
			best_score = score
			var hip_world: Vector2 = torso.to_global(foot_data["hip"])
			var hip_to_cursor: Vector2 = cursor_world - hip_world
			var aim_direction: Vector2 = hip_to_cursor.normalized()
			var max_reach_px: float = PHYSICS_UNITS.meters_to_pixels(KICK_MAX_REACH_M)
			var clamped_cursor: Vector2 = hip_world + aim_direction * minf(hip_to_cursor.length(), max_reach_px)
			var aligned: bool = is_kick_aim_aligned_014d(aim_direction, push_into_surface)
			var side_name: String = "Left" if float(foot_data["side"]) < 0.0 else "Right"
			var hip_joint: PinJoint2D = get_node_or_null(side_name + "HipJoint") as PinJoint2D
			_kick_preview = {
				"foot": foot,
				"hip_world": hip_world,
				"foot_world": foot.global_position,
				"aim_world": clamped_cursor,
				"upper": foot_data["upper"],
				"lower": foot_data["lower"],
				"hip_joint": hip_joint,
				"surface_direction": push_into_surface,
				"is_braced": is_braced,
				"is_aim_valid": is_braced and aligned
			}

func _perform_kick() -> void:
	if not _kick_active_data.is_empty():
		_set_kick_feedback_014d("KICK IN PROGRESS")
		return
	if _kick_preview.is_empty() or not bool(_kick_preview.get("is_braced", false)):
		_set_kick_feedback_014d("NO FOOT CONTACT")
		return
	if not bool(_kick_preview.get("is_aim_valid", false)):
		_set_kick_feedback_014d("AIM AWAY FROM WALL")
		return
	if muscle_tone <= 0.0:
		_set_kick_feedback_014d("NO MUSCLE RESPONSE")
		return

	var hip_world: Vector2 = _kick_preview["hip_world"]
	var aim_world: Vector2 = _kick_preview["aim_world"]
	var cursor_direction: Vector2 = (aim_world - hip_world).normalized()
	if cursor_direction.length_squared() < 0.5:
		_set_kick_feedback_014d("AIM AWAY FROM WALL")
		return

	# The cursor indicates astronaut travel direction. The foot pushes the
	# opposite way, into the wall; the wall reaction moves the astronaut toward
	# the cursor. This is produced by joint torque and actual foot contact.
	var push_into_surface: Vector2 = -cursor_direction
	var hip_target: float = kick_hip_relative_target_014d(push_into_surface, torso.global_rotation)
	var charge: float = clampf(_kick_elapsed, KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS)
	var charge_ratio: float = inverse_lerp(KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS, charge)
	var hip_joint: PinJoint2D = _kick_preview.get("hip_joint") as PinJoint2D
	_kick_active_data = {
		"upper": _kick_preview["upper"],
		"lower": _kick_preview["lower"],
		"hip_joint": hip_joint,
		"hip_relative_target": hip_target,
		"knee_relative_target": 0.0,
		"torque_nm": kick_torque_for_charge_014d(charge),
		"remaining": lerpf(KICK_014D_MIN_DURATION_S, KICK_014D_MAX_DURATION_S, charge_ratio),
		"original_hip_limit_lower": hip_joint.angular_limit_lower if is_instance_valid(hip_joint) else 0.0,
		"original_hip_limit_upper": hip_joint.angular_limit_upper if is_instance_valid(hip_joint) else 0.0,
		"hip_limit_expanded": false
	}
	_kick_visual_time = float(_kick_active_data["remaining"])
	_kick_visual_duration = _kick_visual_time
	_kick_visual_scale = 1.0
	_set_kick_feedback_014d("KICK FIRED")

func _drive_kick_extension(delta: float) -> void:
	if _kick_active_data.is_empty():
		return
	if muscle_tone <= 0.0:
		_finish_kick_014d()
		return

	var upper: RigidBody2D = _kick_active_data["upper"]
	var lower: RigidBody2D = _kick_active_data["lower"]
	var hip_joint: PinJoint2D = _kick_active_data.get("hip_joint") as PinJoint2D
	if is_instance_valid(hip_joint) and not bool(_kick_active_data["hip_limit_expanded"]):
		# Widen the joint only during the push. The normal posture limit is
		# restored as soon as the extension window ends.
		hip_joint.angular_limit_enabled = true
		hip_joint.angular_limit_lower = deg_to_rad(-KICK_014D_HIP_LIMIT_DEGREES)
		hip_joint.angular_limit_upper = deg_to_rad(KICK_014D_HIP_LIMIT_DEGREES)
		_kick_active_data["hip_limit_expanded"] = true

	var hip_target: float = float(_kick_active_data["hip_relative_target"])
	var knee_target: float = float(_kick_active_data["knee_relative_target"])
	var torque_nm: float = float(_kick_active_data["torque_nm"]) / maxf(joint_stiffness_multiplier, 0.25)
	_apply_relative_motor(
		torso, upper, hip_target,
		10.0, 0.84, 22.0, torque_nm * muscle_tone
	)
	_apply_relative_motor(
		upper, lower, knee_target,
		10.5, 0.84, 24.0, torque_nm * 0.90 * muscle_tone
	)
	_kick_active_data["remaining"] = float(_kick_active_data["remaining"]) - delta
	if float(_kick_active_data["remaining"]) <= 0.0:
		_finish_kick_014d()

func _finish_kick_014d() -> void:
	if not _kick_active_data.is_empty():
		var hip_joint: PinJoint2D = _kick_active_data.get("hip_joint") as PinJoint2D
		if is_instance_valid(hip_joint) and bool(_kick_active_data.get("hip_limit_expanded", false)):
			hip_joint.angular_limit_lower = float(_kick_active_data["original_hip_limit_lower"])
			hip_joint.angular_limit_upper = float(_kick_active_data["original_hip_limit_upper"])
	_kick_active_data.clear()

func _set_kick_feedback_014d(message: String) -> void:
	_kick_feedback_text_014d = message
	_kick_feedback_time_014d = KICK_014D_FEEDBACK_SECONDS
	queue_redraw()

func _draw() -> void:
	super._draw()
	if _kick_charging and not _kick_preview.is_empty():
		var hip_world: Vector2 = _kick_preview["hip_world"]
		var aim_world: Vector2 = _kick_preview["aim_world"]
		var is_braced: bool = bool(_kick_preview.get("is_braced", false))
		var is_aim_valid: bool = bool(_kick_preview.get("is_aim_valid", false))
		var feedback_color: Color = Color("59d58a") if is_aim_valid else (Color("e5b65c") if is_braced else Color("ef7777"))
		draw_line(to_local(hip_world), to_local(aim_world), feedback_color, 3.0, true)
		var preview_text: String = "READY - RELEASE CTRL" if is_aim_valid else ("AIM AWAY FROM WALL" if is_braced else "NO FOOT CONTACT")
		draw_string(
			ThemeDB.fallback_font,
			to_local(hip_world) + Vector2(0.0, -26.0),
			preview_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			13,
			feedback_color
		)
	elif _kick_feedback_time_014d > 0.0 and is_instance_valid(torso):
		var feedback_color: Color = Color("59d58a") if _kick_feedback_text_014d == "KICK FIRED" else Color("e5b65c")
		draw_string(
			ThemeDB.fallback_font,
			to_local(torso.global_position) + Vector2(0.0, -46.0),
			_kick_feedback_text_014d,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			14,
			feedback_color
		)

static func is_kick_aim_aligned_014d(cursor_direction: Vector2, push_into_surface: Vector2) -> bool:
	if cursor_direction.length_squared() < 0.0001 or push_into_surface.length_squared() < 0.0001:
		return false
	return (-cursor_direction.normalized()).dot(push_into_surface.normalized()) >= KICK_014D_ALIGNMENT_DOT

static func kick_hip_relative_target_014d(push_direction: Vector2, torso_rotation: float) -> float:
	if push_direction.length_squared() < 0.0001:
		return 0.0
	var desired_world_angle: float = push_direction.angle() - PI * 0.5
	var desired_relative_angle: float = wrapf(desired_world_angle - torso_rotation, -PI, PI)
	var hip_limit: float = deg_to_rad(KICK_014D_HIP_LIMIT_DEGREES)
	return clampf(desired_relative_angle, -hip_limit, hip_limit)

static func kick_torque_for_charge_014d(charge_seconds: float) -> float:
	var charge: float = clampf(charge_seconds, KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS)
	var ratio: float = inverse_lerp(KICK_MIN_CHARGE_SECONDS, KICK_MAX_CHARGE_SECONDS, charge)
	return lerpf(KICK_014D_MIN_TORQUE_NM, KICK_014D_MAX_TORQUE_NM, ratio)
