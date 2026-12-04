# SALVAGE-EVA v0.1.6 — Physical Leg Probing and Push-Off

Date: 2026-12-04  
Engine target: Godot 4.7.2 stable  
Base release: v0.1.5  
Source branch: `OvalDreamX-patch-1`  
Source commit inspected: `4b4eadb8863c7faafea64cf5270baaced01839be`

## Purpose

Add CTRL-driven articulated leg targeting, physical contact validation, and a servo-driven push-off. Consolidate runtime tuning into one slider-only F3 panel and separate active limb motor strength from passive rest resistance.

## Controls

- **CTRL (hold):** aim and probe with the best-positioned leg. The cursor targets the foot; the leg aims through its existing hip/knee/ankle chain.
- **CTRL released before a valid contact:** abort probing and retract to the neutral resting pose.
- **Valid physical contact:** a short readiness confirmation begins the push-off automatically. CTRL no longer needs to remain held.
- **Aim within ±15° of the head-forward axis:** both legs participate, with a small lateral target separation to avoid converging on one identical IK point.
- **LMB/RMB:** existing independent arm input remains unchanged. CTRL is routed separately.
- **F3:** show/hide one consolidated panel. Its interactive controls are all sliders.

The leg aim uses the same world-space cursor owned by the hand input controller. When the OS mouse is captured by a hand grip, the leg input reads the existing virtual cursor instead of sampling the hidden OS cursor.

## Leg state machine

`REST → ALIGN → PROBE → KICK_READY → PUSH_OFF → RETRACT → REST`

- ALIGN: acquire the target and settle the IK reference.
- PROBE: move the commanded foot target toward the cursor over 0.42 seconds while continuing to accept aim changes.
- KICK_READY: requires a real solver-reported external foot contact whose contact normal is within a permissive 65° tolerance of the hip-to-contact axis. The ready state is confirmed for 0.05 seconds.
- PUSH_OFF: the controller commands the foot 24 px into the contacted surface for 0.28 seconds. The collision solver prevents penetration and supplies the physical reaction through the articulated leg.
- RETRACT: return the joint targets to the captured neutral pose over 0.32 seconds, then switch the leg motors back to REST.

A contact with poor alignment does not trigger a kick; it remains in PROBE so the player can adjust the aim while holding CTRL. A foot that merely overlaps a proximity area is not a contact. The recorder reads `PhysicsDirectBodyState2D` contacts during `RigidBody2D._integrate_forces()` and stores the collider, point, normal, relative point velocities and impulse. Astronaut self-contact is excluded.

## Physical implementation

- Reuses the existing 14 rigid bodies, 13 PinJoint2D joints and one PD servo per joint. No extra rigid bodies or joints are introduced.
- Reuses `TwoBoneIK` for the thigh/lower-leg target and derives ankle orientation from the remaining foot direction.
- The leg controller only changes servo references. It does not assign body transforms, positions or velocities, and it does not call `apply_impulse` or `apply_central_impulse`.
- During push-off, the distal target is commanded through the surface. The physical contact constraint creates the reaction; there is no scripted kick impulse.
- Active arm and leg servos use the global **Muscle force** multiplier. Neutral/rest servos use **Rest joint resistance**. Each multiplier scales both PD gains and the corresponding maximum torque. The same joint servo remains the sole torque authority.
- Arms become ACTIVE while reaching or gripping and return to REST after release. Legs are ACTIVE while aligning, probing, pushing and retracting; they return to REST once retracted. The neck remains in REST mode.
- Free-floating torso stabilization now starts at **0.02×**. Braced strength, overall strength, torque gains and heading rate retain their prior defaults.

## F3 calibration panel

One consolidated panel contains nine sliders:

1. Muscle force (0–2×)
2. Rest joint resistance (0–2×)
3. Overall stabilization strength (0–2×; zero produces no stabilizer torque)
4. Free-floating stabilization (0–1×; default 0.02×)
5. Braced stabilization (0–1×)
6. Heading rotation (10–360 degrees/second)
7. Hand mouse sensitivity (0.01–0.50)
8. Suit mass (off/on)
9. Rig debug overlay (off/on)

The old diagnostics, checkboxes and separate calibration panel are no longer active. The existing scene node is reused to avoid an unnecessary scene hierarchy rewrite.

## Files

### New

- `scripts/astronaut/two_bone_ik.gd` (included as an explicit dependency because the recipient project did not contain this resource)
- `scripts/astronaut/foot_contact_body.gd`
- `scripts/astronaut/leg_controller.gd`
- `versions/v0.1.6/tests/test_runner.gd`
- `versions/v0.1.6/RELEASE.md`
- `versions/v0.1.6/TESTING.md`

### Modified

- `scripts/astronaut/torso_heading_input_controller.gd`
- `scripts/astronaut/torso_stabilizer.gd`
- `scripts/physics/joint_servo_controller.gd`
- `scripts/ui/torso_stabilization_debug_panel.gd`
- `scripts/test_environment.gd`
- `scenes/astronaut/astronaut_rig.tscn` (input router changed to Node2D for leg preview drawing)
- `versions/v0.1.5/tests/test_runner.gd` (updated runtime default assertion from 0.25 to 0.02; historical 0.25 interpolation math checks remain)

No hand-grip solver, hand contact recorder, cargo definition, mass profile, or environment geometry is intentionally changed.

## Validation status

**Not engine-validated by the patch author.** This environment does not contain the Godot 4.7.2 executable. The GDScript and physics behavior have not been run here. ZIP/path checks and source review are not substitutes for parsing or live physics. Run all six test suites locally and complete the manual acceptance checks in `TESTING.md` before treating v0.1.6 as accepted.

## Known tuning risks

- The 65° contact tolerance intentionally favors forgiving kicks. Test sloped surfaces and corners; adjust only from observed false-positive/false-negative contact geometry, not by relaxing the contact requirement itself.
- The 24 px commanded penetration is a servo target offset, not actual surface penetration. Too small a value may unload the contact before useful force develops; too large a value may drive the motors against the torque limit for too long.
- Leg servo gains reuse the existing hip/knee/ankle values. Live physics may show that ankle/foot tracking or the active torque cap needs tuning.
- The contact snapshot reflects the latest completed physics integration. The readiness confirmation filters single-frame contacts but does not require a long dwell.
- The first implementation's preview is an aim/status indicator, not a predictive contact solver. It does not forecast whether a nearby surface will be reached before collision.


## v0.1.6a hotfix

- Added the missing `scripts/astronaut/two_bone_ik.gd` dependency to the patch archive. The leg controller preloads this shared analytic solver; without the resource, the entire leg controller failed to parse, which cascaded into missing static helper methods and controller-instantiation errors.
- Changed `choose_leg_sides()` to construct and return a concretely typed `Array[String]` on every branch, avoiding a conditional-expression return that Godot inferred as an untyped `Array`.
- The reported static helper and runtime-instantiation failures were downstream symptoms of the missing preload, not missing implementations.
- Engine execution is still pending; rerun the six suites and the runtime acceptance checks after applying this hotfix.
