# SALVAGE-EVA v0.1.5 — Torso Heading and Active Stabilization

Date: 2026-12-04  
Engine target: Godot 4.7.2 stable  
Base release: v0.1.4  
Source branch: `OvalDreamX-patch-1`  
Source commit inspected: `20ebcea93eff70d2d43fb70730eb93b4b05ba9c1`

## Purpose

Implement independent torso heading selection and game-assisted rotational stabilization. The player rotates a world-space desired-heading notch with Q/E. A torque-limited controller applies corrective torque to the torso rigid body. Stabilization is deliberately weak while free-floating and increases as the astronaut establishes hand or foot support.

The milestone does not implement leg probing or kicking.

## Confirmed behavior

- Q rotates the desired heading counterclockwise at 120 degrees per second.
- E rotates the desired heading clockwise at 120 degrees per second.
- Holding Q and E simultaneously cancels the heading input.
- The desired heading is stored in world-space radians and wraps across the ±PI boundary.
- The dotted heading ring follows the torso's position but does not rotate with the torso. Its notch represents the desired world-space direction from torso center toward the astronaut's head.
- Initial desired heading is captured from the torso-local vector toward the head at rig initialization.
- The stabilizer applies torque to the central torso `RigidBody2D` only. It does not set transforms or angular velocities and does not take ownership of the neck, arm, or leg joint servos.
- The torque controller uses a PD relationship: `tau = Kp * heading_error - Kd * torso_angular_velocity`, followed by strength scaling and a torque cap.
- Default controller tuning: 75 N*m/rad stiffness, 30 N*m*s/rad damping and 45 N*m maximum torque at 100% strength. These are gameplay tuning values, not measured human muscle constants.
- Default free-floating strength is 25%; default fully braced strength is 100%; overall multiplier starts at 1.0.
- Support points are active hand grips plus feet whose actual external physics contact has persisted for at least 0.05 seconds.
- Zero support interpolates to free-floating strength. One support point interpolates halfway between free and braced strength (62.5% at defaults). Two or more points reach the braced endpoint.
- Foot contacts with bodies in the `astronaut_body` group are ignored. Proximity areas and visual overlap are not treated as physical bracing.
- Stabilization can be disabled independently. Disabling it removes corrective torque without clearing existing angular velocity.
- Q/E, stabilization enable, overall strength, free-floating strength, braced strength and heading rotation rate are exposed through the F3 debug interface.
- The heading indicator remains visible when the F3 panel is hidden.

## Architecture

### New scripts

- `scripts/astronaut/torso_stabilizer.gd` — reads the torso, hand grip count and foot contact lists; owns desired heading, support interpolation, torque calculation, and stabilization diagnostics.
- `scripts/astronaut/torso_heading_input_controller.gd` — routes unhandled Q/E key states to the stabilizer and clears held keys on application focus loss.
- `scripts/astronaut/torso_heading_indicator.gd` — draws the dotted world-space ring and desired-heading notch. It is visual-only and never modifies physics.
- `scripts/ui/torso_stabilization_debug_panel.gd` — creates the F3 companion calibration panel and live diagnostic display.

### Modified scenes

- `scenes/astronaut/astronaut_rig.tscn` — adds the stabilizer, heading input router and heading indicator as sibling components. They defer rig lookup until the parent `AstronautRig` has built its 14-body physical structure.
- `scenes/test_environment.tscn` — adds the torso-stabilization calibration panel beside the existing F3 debug panel. Its visibility follows the original F3 panel. Existing object placement, grabbability, collision layers and starter handle are unchanged.

No existing grip, arm IK, joint-servo or physics-unit scripts are modified.

## Physics and contact details

- Stabilization torque is converted through `PhysicsUnits.newton_meters_to_engine_torque()`; the existing 100 px/m conversion layer remains the sole authority for SI-to-engine torque conversion.
- The torque is applied with `RigidBody2D.apply_torque()` during `_physics_process`, once per physics tick while enabled.
- Foot support uses `RigidBody2D.get_colliding_bodies()`. Both foot bodies already have `contact_monitor = true` and `max_contacts_reported = 8` in the rig builder. The contact list can represent the previous physics update rather than an immediate query; the 0.05-second dwell filters brief contacts.
- The stabilizer counts only non-astronaut colliders. The astronaut's self-collision filtering and external collision masks are unchanged.
- Hand support reads the existing `AstronautRig.get_active_grip_count()` interface. Grip controllers continue to own their own attachment and release behavior.

## Files

### New

- `scripts/astronaut/torso_stabilizer.gd`
- `scripts/astronaut/torso_heading_input_controller.gd`
- `scripts/astronaut/torso_heading_indicator.gd`
- `scripts/ui/torso_stabilization_debug_panel.gd`
- `versions/v0.1.5/RELEASE.md`
- `versions/v0.1.5/TESTING.md`
- `versions/v0.1.5/tests/test_runner.gd`
- `docs/PROJECT_HANDOFF.md` (updated canonical project handoff)

### Modified

- `scenes/astronaut/astronaut_rig.tscn`
- `scenes/test_environment.tscn`

### Removed

None.

## Tests

`versions/v0.1.5/tests/test_runner.gd` covers:

- Q/E direction and simultaneous-input cancellation.
- 120-degree/second target rotation and angle wrapping.
- PD torque direction, angular damping, torque clamping and zero-strength behavior.
- Strength interpolation for zero, one and two-or-more support points.
- Foot contact dwell accumulation, 0.05-second qualification and timer reset.
- Rejection of astronaut self-contact and acceptance of external contact.
- Actual external StaticBody2D/RigidBody2D contact reporting through a configured rigid-body contact monitor.
- Support-point composition for two grips, hand-plus-foot and two-foot combinations.
- Existing SI torque conversion.
- Runtime rig configuration, initial heading, heading indicator and F3 panel presence.
- Runtime Q/E target movement, applied torso torque and disabled-stabilizer behavior.

The existing v0.1.1-v0.1.4 test runners are retained and must be rerun as regression suites.

## Execution status

The GitHub source branch and referenced scripts/scenes were inspected at commit `20ebcea93eff70d2d43fb70730eb93b4b05ba9c1`. The patch was authored against that branch snapshot. Godot 4.7.2 is not installed in the available build environment, so GDScript parsing, headless tests and live physics behavior were **not executed here**. Static source checks and ZIP integrity checks are not substitutes for engine validation. The user must run the five test suites locally and perform the manual acceptance checks in `TESTING.md`.

## Known limitations

- The torque gains and support multipliers are starting gameplay values. Live playtesting is required to tune them against the actual articulated body's coupled inertia and servo response.
- The first implementation treats each active hand grip as one support point, regardless of grip force demand or attachment stiffness.
- A foot is classified as braced after continuous reported external contact for 0.05 seconds. It does not yet distinguish deliberate bracing from an accidental but sustained collision; the later leg controller can provide intentional bracing state.
- Support strength treats any combination of two support points equally. For example, two hands and one hand plus one foot both reach the braced endpoint.
- Stabilization torque is a deliberate gameplay aid and changes the astronaut's total angular momentum. It is not a strict zero-torque internal biomechanical simulation.
- Only the torso rigid body receives the corrective torque. Existing joints transmit the response through their physical connections; the stabilizer never overrides their servos.
- The desired heading is initialized from the torso-local head axis. It thereafter remains a world-space target and does not automatically follow external torso rotation.

## Research references

- Godot 4.7 `RigidBody2D`: https://docs.godotengine.org/en/4.7/classes/class_rigidbody2d.html
- Godot 4.7 `PhysicsDirectBodyState2D`: https://docs.godotengine.org/en/4.7/classes/class_physicsdirectbodystate2d.html
- Godot 4.7 `Node._unhandled_key_input`: https://docs.godotengine.org/en/4.7/classes/class_node.html
- Godot 4.7 `Transform2D`: https://docs.godotengine.org/en/4.7/classes/class_transform2d.html

## Controls and manual setup

1. Extract the patch directly over the current v0.1.4 project root.
2. Open the project with Godot 4.7.2 stable and run the existing test environment.
3. The dotted ring should be centered on the torso. Its yellow notch should initially point from the torso toward the head.
4. Hold Q. The notch should rotate counterclockwise at 120 degrees per second. Hold E for clockwise rotation. Releasing either key stops target rotation.
5. Rotate the notch away from the astronaut's current orientation. The torso should turn toward it through physical torque rather than a transform snap.
6. Let the astronaut free-float. Stabilization should be weak but perceptible.
7. Grip the starter handle with one hand, then two. The stabilizer's support strength should increase.
8. Place a foot against a fixed external surface and keep it there for at least 0.05 seconds. F3 should show that foot as braced; a brief tap should not qualify.
9. Press F3. The companion panel exposes enable, rotation-rate, overall strength, free-floating strength and braced strength controls, plus actual/desired heading, torque, support count and foot dwell diagnostics.
10. Disable stabilization while the astronaut is rotating. Corrective torque should become zero, but existing angular velocity should continue.
11. Apply a strong external interaction and verify it can still turn the astronaut away from the target. Stabilization must not behave like a hard orientation lock.
12. Rerun the v0.1.1-v0.1.5 test suites.

## Next milestone

v0.1.6 is not yet authorized for implementation. The next planning cycle should inspect the accepted v0.1.5 project and design the leg rest, alignment, probing, contact-confirmation, push-off and retract states. No leg system is added by this release.
