# SALVAGE-EVA v0.1.8 — Leg Aim Geometry, Rest Pose and Hand Target Stability

Date: 2026-12-04  
Engine target: Godot 4.7.2 stable  
Base: user-accepted v0.1.7  
Source branch inspected: `OvalDreamX-patch-1`

## Changes

### Leg aim geometry

- Mouse position now defines a ray through each hip. The commanded foot target is the mouse position reflected across that hip: `foot_target = 2 * hip - mouse`.
- This makes the intended line read **foot → hip → mouse**, rather than sending the feet toward the cursor.
- Each leg computes its own reflected target from its own hip pivot. The previous artificial lateral offset for simultaneous two-leg aiming was removed.
- Leg selection still uses the cursor direction relative to the head-forward axis; target-cost selection now evaluates the reflected foot targets.
- The zero-distance case uses a deterministic headward fallback.

### Narrower leg rest pose and limits

- The leg servo neutral references are rebased to a 17-degree outward thigh rest pose on each side, with mirrored slight shank and foot offsets.
- The change is made through the existing PD servo reference, not by assigning rigid-body transforms or velocities. The bodies remain connected by the same physical PinJoint2D joints.
- Soft limits are now measured from this new neutral pose:

| Joint | Left | Right |
|---|---:|---:|
| Hip | -45° to +45° | -45° to +45° |
| Knee | -15° to +110° | -110° to +15° |
| Ankle | -45° to +45° | -45° to +45° |

- The hip range is deliberately narrower to prevent extreme lateral splay and headward folding. Knee flexion is mirrored. All ranges include the zero-offset rest target.
- Soft limits remain torque-limited; external loads can exceed them if they overpower the servo.

### Hand target stability investigation

- Source inspection found that render-rate mouse/cursor updates replace the arm IK target directly; the arm solver then consumes the latest target on physics ticks. There was no target-level low-pass filter.
- Added a 25 ms exponential target filter inside `ArmController`, evaluated at physics rate. This addresses high-frequency cursor/reference jitter without changing the arm IK geometry or physical grip force model.
- Added raw-versus-filtered target diagnostics and a filter response helper for tests.
- This is a targeted mitigation, not proof that all physical hand oscillation is fixed. The arm IK servos and compliant grip spring-damper remain coupled while gripping. Suit-off jitter requires a manual A/B test; if it persists, measure joint angle error, angular velocity, servo torque and grip spring force before tuning gains.

## Preserved behavior

- Physical leg push-off through contact and articulated servo extension; no scripted impulse.
- Existing contact validation, probe/push-off/retract state machine and CTRL input.
- Existing grip acquisition, force cap, overload release and relative mouse displacement.
- Existing torso-only stabilization and Q/E heading controls.
- Existing arm IK solver and joint ownership; only the arm target reference is filtered.
- Existing v0.1.7 leg servo soft-limit architecture.

## Files

### Modified
- `scripts/astronaut/leg_controller.gd`
- `scripts/astronaut/torso_heading_input_controller.gd`
- `scripts/physics/joint_servo_controller.gd`
- `scripts/astronaut/arm_controller.gd`
- `docs/PROJECT_HANDOFF.md`

### Added
- `versions/v0.1.8/RELEASE.md`
- `versions/v0.1.8/TESTING.md`
- `versions/v0.1.8/tests/test_runner.gd`
- `docs/NEXT_CHAT_HANDOFF_PROMPT.md`

## Validation

The patch author has no available Godot 4.7.2 executable in this environment. GDScript parsing, the v0.1.8 test runner, regression tests and gameplay behavior have **not** been executed here. User testing is required before this release is accepted.
