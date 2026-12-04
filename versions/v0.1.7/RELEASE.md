# SALVAGE-EVA v0.1.7 — Whole-Body Movement Integration and Leg Joint Limits

Date: 2026-12-04  
Engine target: Godot 4.7.2 stable  
Base release: v0.1.6a  
Source branch: `OvalDreamX-patch-1`

## Purpose

Formalize bounded articulation for the existing leg chain and make joint-limit saturation observable during leg aiming. Preserve the already working physical push-off and coordinate the existing leg, grip and torso-stabilization systems without introducing a second physics-control mechanism.

## Leg joint soft ranges

All values are **angular offsets from each joint's captured neutral pose**, not absolute anatomical angles or world-space angles.

| Joint | Left leg | Right leg | Rationale |
|---|---:|---:|---|
| Hip | -165° to +165° | -165° to +165° | Retains the existing broad envelope; forward/diagonal IK poses can approach 160° |
| Knee | -70° to +125° | -125° to +70° | Mirrored ranges; permits the current ~111° forward-extension request while restricting the reverse direction |
| Ankle | -135° to +45° | -45° to +135° | Mirrored to the foot geometry; allows the current ~126° forward-alignment request |

The neutral/rest target (0° offset) lies inside all ranges. The left/right knee and ankle ranges are mirrored to reflect the rig's mirrored geometry.

Soft-limit behavior:

- IK may request any valid target, but the joint servo clamps the commanded reference to its configured range.
- The servo retains the original requested target for diagnostics and exposes the accepted target, current offset, clipping state and physical limit overrun.
- The leg servos use range-aware PD error: inside the interval they take the permitted path; if external force pushes a joint out of range, they first drive toward the nearest boundary instead of wrapping through the opposite side. Arm servos keep their existing wrapped-angle behavior.
- When the physical joint is pushed beyond a limit by an external load, the same bounded PD servo drives back toward its commanded reference. This remains a **soft** limit: it resists and corrects overrun but is not an infinite-force hard stop.
- No second controller or native joint-limit motor is added. The existing `JointServoController` remains the only torque authority for each joint.

## Limit-aware aiming feedback

- The leg controller configures each hip, knee and ankle range when it is initialized. The hip retains its existing ±165° range; the knee and ankle ranges are narrowed directionally and mirrored between sides.
- The ranges were checked against the current rig's forward-target IK outputs: approximately 131° hip, 111° knee and 126° ankle offset at a representative 250 px target. These are rig-relative offsets, not anatomical angle measurements.
- IK diagnostics distinguish the geometric request from the target accepted by the servos.
- A clipped target or a physical joint already outside its range is reported as `LIMITED REACH` while aligning/probing.
- The leg preview changes to the existing warning color for limited reach, distinct from searching and kick-ready states.
- The push-off state machine, contact-validation rule, commanded surface penetration, servo gains and reaction-force mechanism are unchanged.

## Whole-body integration guardrails

The existing control ownership remains:

- Hand controllers own reach/grip/release and force-limited attachments.
- Each leg controller owns only its leg's IK references and movement state.
- Each joint servo remains the sole torque authority for its joint.
- The torso stabilizer applies torque only to the torso rigid body and reads hand/foot support state.
- No direct body transform/velocity assignment or scripted push-off impulse is introduced.

The focused suite exercises both leg controllers, all six leg-joint ranges, ordinary forward reach, near-target saturation, unchanged arm behavior and concurrent arm/leg activation. Manual testing must still confirm combined hand-grip, leg push-off and torso stabilization behavior.

## Files

### Modified

- `scripts/astronaut/leg_controller.gd`
- `scripts/astronaut/torso_heading_input_controller.gd`
- `scripts/physics/joint_servo_controller.gd`
- `docs/PROJECT_HANDOFF.md`

### Added

- `versions/v0.1.7/RELEASE.md`
- `versions/v0.1.7/TESTING.md`
- `versions/v0.1.7/tests/test_runner.gd`

## Validation status

The patch author did not have a Godot 4.7.2 executable available. GDScript parsing, engine tests and runtime physics were therefore **not executed here**. Source-level checks, expected path review and ZIP integrity checks are not substitutes for Godot testing. The user must run the v0.1.7 suite and the prior regression suites and complete the manual acceptance checklist before the phase is accepted.

## Known tuning risk

The ranges are deliberately broad but finite. A target outside the ranges will be clipped, so the foot may not reach the exact cursor target. The hip remains broad because the current IK requests large hip offsets for ordinary diagonals; the ankle is asymmetric because the modeled foot's neutral orientation is strongly canted relative to the lower leg. If the player encounters frequent `LIMITED REACH` feedback during ordinary useful aiming, tune the relevant range from measured IK output rather than widening every joint indiscriminately. External forces can still push a joint past a soft boundary if they exceed available servo torque.
