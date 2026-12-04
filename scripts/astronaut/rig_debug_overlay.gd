extends Node2D
## Draws physical rig and arm IK diagnostics above all body visuals.

var _rig: Node2D

func configure(rig: Node2D) -> void:
	_rig = rig

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	if not visible or not is_instance_valid(_rig):
		return
	var data: Dictionary = _rig.call("get_debug_draw_data")
	var joint_records: Array = data["joints"]
	for record in joint_records:
		draw_line(record["body_a"], record["anchor"], Color(0.25, 0.9, 0.95, 0.85), 1.5)
		draw_line(record["anchor"], record["body_b"], Color(0.95, 0.72, 0.25, 0.85), 1.5)
		draw_circle(record["anchor"], 3.5, Color(1.0, 0.85, 0.25, 1.0))
		var servo_state: Dictionary = record["servo_state"]
		draw_string(
			ThemeDB.fallback_font,
			record["anchor"] + Vector2(5.0, 8.0),
			"%s %.1f/%.1fNm cur%.0f cmd%.0f v%.1f [%.0f..%.0f]" % [
				String(record["id"]),
				float(servo_state["last_torque_nm"]),
				float(servo_state["maximum_torque_nm"]),
				rad_to_deg(float(servo_state["current_angle_offset_rad"])),
				rad_to_deg(float(servo_state["commanded_target_angle_offset_rad"])),
				float(servo_state["maximum_target_angular_velocity_rad_s"]),
				rad_to_deg(float(servo_state["minimum_angle_offset_rad"])),
				rad_to_deg(float(servo_state["maximum_angle_offset_rad"]))
			],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			9,
			Color(1.0, 0.8, 0.45, 0.95)
		)
		draw_string(
			ThemeDB.fallback_font,
			record["anchor"] + Vector2(5.0, -5.0),
			String(record["id"]),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			9,
			Color.WHITE
		)
	for record in data["bodies"]:
		draw_circle(record["center_of_mass"], 2.5, Color(0.95, 0.35, 0.35, 1.0))
		draw_string(
			ThemeDB.fallback_font,
			record["position"] + Vector2(7.0, 12.0),
			"%s %.1fkg v%.1f w%.2f" % [
				String(record["id"]),
				float(record["mass_kg"]),
				float(record["linear_speed_px_s"]),
				float(record["angular_velocity_rad_s"])
			],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			9,
			Color(0.8, 0.95, 1.0, 0.95)
		)
	_draw_arm_diagnostics()
	_draw_grip_diagnostics()

func _draw_arm_diagnostics() -> void:
	var arm_records: Array = _rig.call("get_arm_debug_data")
	for record in arm_records:
		if not bool(record.get("reaching", false)):
			continue
		if not record.has("shoulder_world") or not record.has("elbow_position") or not record.has("wrist_position"):
			continue

		var shoulder: Vector2 = record["shoulder_world"]
		var elbow_actual: Vector2 = record["actual_elbow_world"]
		var wrist_actual: Vector2 = record["actual_wrist_world"]
		var grip_actual: Vector2 = record["actual_grip_world"]
		var elbow_desired: Vector2 = record["elbow_position"]
		var wrist_desired: Vector2 = record["wrist_position"]
		var grip_desired: Vector2 = record["desired_grip_world"]
		var raw_target: Vector2 = record["raw_cursor_target"]
		var requested_grip: Vector2 = record["requested_grip_world"]
		var effective_requested_grip: Vector2 = record.get("effective_requested_grip_world", requested_grip)
		var head_center: Vector2 = record.get("head_center_world", shoulder)
		var head_radius: float = float(record.get("head_visual_radius_px", 0.0))

		# The outline shows the head's visible envelope used by the IK safety check.
		if head_radius > 0.0:
			draw_circle(head_center, head_radius, Color(1.0, 0.45, 0.95, 0.45), false, 1.0)

		# Actual physical chain and solver chain are drawn separately.
		draw_line(shoulder, elbow_actual, Color(0.95, 0.35, 0.35, 0.75), 2.0)
		draw_line(elbow_actual, wrist_actual, Color(0.95, 0.35, 0.35, 0.75), 2.0)
		draw_line(wrist_actual, grip_actual, Color(0.95, 0.35, 0.35, 0.75), 2.0)
		draw_line(shoulder, elbow_desired, Color(0.3, 1.0, 0.55, 0.95), 1.5)
		draw_line(elbow_desired, wrist_desired, Color(0.3, 0.8, 1.0, 0.95), 1.5)
		draw_line(wrist_desired, grip_desired, Color(0.9, 0.9, 0.35, 0.95), 1.5)

		draw_circle(shoulder, 4.0, Color(1.0, 1.0, 1.0, 1.0))
		draw_circle(elbow_actual, 3.0, Color(1.0, 0.25, 0.25, 1.0))
		draw_circle(elbow_desired, 3.5, Color(0.2, 1.0, 0.45, 1.0))
		draw_circle(wrist_desired, 3.0, Color(0.2, 0.8, 1.0, 1.0))
		draw_circle(grip_actual, 3.0, Color(1.0, 0.4, 0.35, 1.0))
		draw_circle(grip_desired, 4.0, Color(1.0, 1.0, 0.2, 1.0), false, 1.5)
		draw_circle(raw_target, 5.0, Color.WHITE, false, 1.5)
		draw_line(raw_target, requested_grip, Color(1.0, 1.0, 1.0, 0.35), 1.0)
		if not effective_requested_grip.is_equal_approx(requested_grip):
			draw_line(requested_grip, effective_requested_grip, Color(1.0, 0.45, 0.95, 0.95), 2.0)
		draw_circle(effective_requested_grip, 3.0, Color(0.95, 0.4, 1.0, 0.95), false, 1.2)

		var arc_center: float = float(record.get("arc_center_angle_rad", 0.0))
		var arc_half: float = deg_to_rad(float(record.get("reach_arc_degrees", 200.0)) * 0.5)
		var arc_radius: float = float(record.get("maximum_grip_reach_px", 0.0))
		var previous_point: Vector2 = shoulder + Vector2.RIGHT.rotated(arc_center - arc_half) * arc_radius
		for step in range(1, 25):
			var angle: float = arc_center - arc_half + (arc_half * 2.0) * float(step) / 24.0
			var next_point: Vector2 = shoulder + Vector2.RIGHT.rotated(angle) * arc_radius
			draw_line(previous_point, next_point, Color(0.55, 0.65, 1.0, 0.35), 1.0)
			previous_point = next_point

		var side_label: String = String(record.get("side", "arm")).to_upper()
		var reach_error: float = float(record.get("requested_grip_error_px", 0.0))
		var branch: String = String(record.get("elbow_branch", "?"))
		var wrist_offset: float = float(record.get("hand_orientation_offset_degrees", 0.0))
		var head_clearance: float = float(record.get("head_clearance_px", -1.0))
		var projected_label: String = " TARGET PROJECTED" if bool(record.get("head_target_projected", false)) else ""
		draw_string(
			ThemeDB.fallback_font,
			shoulder + Vector2(8.0, -15.0),
			"%s | err %.1fpx | %s | wrist %+.0fdeg | head %.1fpx%s" % [side_label, reach_error, branch, wrist_offset, head_clearance, projected_label],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			10,
			Color(0.85, 0.95, 1.0, 1.0)
		)

func _draw_grip_diagnostics() -> void:
	var grip_records: Array = _rig.call("get_hand_grip_debug_data")
	for record in grip_records:
		var side: String = String(record.get("side", "HAND")).to_upper()
		var state_name: String = String(record.get("state", "REST"))
		if bool(record.get("is_gripped", false)):
			var hand_anchor: Vector2 = record["hand_anchor_world"]
			var target_anchor: Vector2 = record["target_anchor_world"]
			var desired_target: Vector2 = record["desired_hand_target_world"]
			draw_line(hand_anchor, target_anchor, Color(1.0, 0.35, 0.25, 0.95), 2.0)
			draw_circle(hand_anchor, 4.0, Color(1.0, 0.3, 0.25, 1.0), false, 1.5)
			draw_circle(target_anchor, 4.0, Color(0.25, 1.0, 0.55, 1.0), false, 1.5)
			draw_circle(desired_target, 5.0, Color(1.0, 0.9, 0.25, 0.95), false, 1.5)
			var force_text: String = "need %.1fN / applied %.1fN / cap %.1fN" % [
				float(record.get("required_force_magnitude_n", 0.0)),
				float(record.get("applied_force_magnitude_n", 0.0)),
				float(record.get("maximum_grip_force_n", 0.0))
			]
			draw_string(ThemeDB.fallback_font, target_anchor + Vector2(8.0, 18.0), "%s GRIPPED %s" % [side, force_text], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(1.0, 0.85, 0.65, 1.0))
		else:
			var hand: RigidBody2D = _rig.call("get_body", side.to_lower() + "_hand") as RigidBody2D
			if is_instance_valid(hand):
				draw_circle(to_local(hand.global_position), 7.5, Color(0.35, 0.95, 1.0, 0.25), false, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(14.0, 88.0 if side == "LEFT" else 102.0), "%s %s | candidates %d | contacts %d" % [
			side,
			state_name,
			int(record.get("candidate_count", 0)),
			int(record.get("contact_count", 0))
		], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.75, 0.9, 1.0, 0.95))
