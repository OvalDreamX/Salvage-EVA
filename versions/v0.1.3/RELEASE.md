# SALVAGE-EVA v0.1.3 — Independent Arm Reaching

Date: 2026-12-03  
Engine target: Godot 4.7.2 stable  
Base release: v0.1.2  
Release type: Arm IK and physical reaching

## Purpose

Add independently controllable left and right arms. The cursor defines each hand's distal grip/contact point. An analytical two-bone solver calculates shoulder, elbow and wrist targets, while the existing physical joint servos remain the only components that apply joint torque.

This release does **not** implement grips, contact attachment, relative mouse mode, torso heading input or leg probing. Those remain separate milestones.

## Confirmed design

- Hold LMB to reach with the left hand.
- Hold RMB to reach with the right hand.
- Both hands may reach simultaneously and independently.
- Releasing a button returns that arm toward its captured neutral pose; commanded target changes are slew-limited.
- No free-space latching or grip attachment is implemented.
- Each arm has a 200-degree total aiming sector centered on its outward lateral direction relative to the head-forward vector. It covers overhead, lateral and lower-side aiming.
- The cursor target is the distal grip point of the hand, not the hand body's center.
- Targets beyond the link-length envelope or outside the angular sector are constrained to the nearest valid aiming envelope.
- When the requested chain would visually intersect the helmet, the solver tests bounded wrist-orientation offsets (up to 60 degrees) to route the forearm/hand around it. If the cursor is inside the helmet envelope, the target is projected to the nearest safe exterior point. At extreme reach combined with clearance correction, a small grip-point error is possible and is exposed in the debug display.
- Elbow branch selection follows the valid solution closest to the previous desired elbow position, stored in torso-local coordinates. The reference is seeded from the physical elbow when reaching begins.
- IK computes targets only. The existing PD servos remain the sole joint torque authority.

## What changed

- Corrected arm anchor geometry to approximately 0.30 m upper arm, 0.275 m forearm and 0.18 m wrist-to-grip length at 1.75 m stature.
- Added a stateless analytical two-bone IK solver with reach and 200-degree arc clamping, branch continuity and helmet-envelope clearance evaluation.
- Added bounded wrist-orientation adjustment to preserve a clear visible chain around the helmet without arbitrarily shrinking the aiming sector.
- Added nearest-safe-point projection when the requested grip point falls inside the helmet visual envelope.
- Added independent left/right arm controllers that convert IK geometry into desired joint-relative angles.
- Added mouse input mapping: LMB controls the left hand and RMB controls the right; release returns only the corresponding arm to neutral.
- Extended `JointServoController` with relative-angle target conversion and optional target-reference slew limiting.
- Added per-arm target slew rates: shoulder 4.0 rad/s, elbow 5.5 rad/s and wrist 7.0 rad/s. These limit the commanded reference rate, not physical joint speed under impacts.
- Extended the rig debug overlay with actual and desired chains, cursor/grip targets, reach envelope, elbow branch, wrist correction and head clearance.
- Added/updated regression coverage for both 200-degree sweeps, head-target projection, independent controls, release behavior, servo target rates and scene integration.
- Removed a redundant unreachable `return` in the rig's suit-mass toggle function while updating that script.

## New files

- `scripts/astronaut/arm_ik_solver.gd`
- `scripts/astronaut/arm_controller.gd`
- `scripts/astronaut/hand_input_controller.gd`
- `versions/v0.1.3/RELEASE.md`
- `versions/v0.1.3/TESTING.md`
- `versions/v0.1.3/tests/test_runner.gd`

## Modified files

- `README.md`
- `scripts/astronaut/astronaut_rig.gd`
- `scripts/astronaut/rig_debug_overlay.gd`
- `scripts/physics/joint_servo_controller.gd`
- `scripts/test_environment.gd`

## Removed files

- None.

## Architecture decisions

### Analytical IK, physical articulation

The solver uses the law of cosines to calculate elbow and wrist positions. It does not move rigid bodies or call transform/velocity setters. The arm controller converts desired segment directions into joint-relative angle references. `JointServoController` remains the sole torque authority and applies equal-and-opposite torque to the bodies joined by each physical hinge.

### Grip point as end effector

The end effector is the distal end of the hand. The desired wrist is calculated from the requested grip point, hand length and hand direction. This keeps the conceptual player target at the contact point, not the hand center. Near the maximum reach boundary, the head-clearance correction can make the exact endpoint geometrically unreachable; the solver reports the resulting grip error instead of stretching the arm.

### 200-degree reach envelope

Each envelope is centered on the corresponding outward direction. A 200-degree sector includes above-head and below-side aiming while excluding the far side of the torso. This is a gameplay aiming envelope, not a claim about clinical shoulder range of motion.

### Elbow continuity

A fixed elbow pole alone can choose a discontinuous branch as the hand crosses the side axis. The solver therefore compares both mathematical elbow candidates against the previous desired elbow position. That previous reference is retained in torso-local coordinates, so it follows torso rotation without losing branch history. The current release tests a 201-sample sweep for each arm at two reach radii.

### Helmet clearance

The solver treats the visible head and limb geometry as 2D circles/capsules and computes signed clearance. It samples hand orientation in five-degree increments, bounded to ±60 degrees, and selects a safe candidate that balances orientation change, continuity and grip-point error. This is a local geometric clearance correction, not a general obstacle path planner.

### No competing joint controller

IK only supplies targets. Existing PD servos are the only joint torque actuators. Arm controllers run at an earlier physics-process priority so desired references are available before servo updates in the same physics tick.

## Compatibility and dependencies

- Godot 4.7.2 stable.
- No third-party addons or plugins.
- Built-in Godot 2D physics and GDScript only.
- Existing 14-body / 13-joint skeleton, suit-mass toggle, cargo test cases and v0.1.1/v0.1.2 release tests are preserved.

## Validation and tests

`versions/v0.1.3/tests/test_runner.gd` covers:

- Arc inclusion and out-of-sector clamping for both sides.
- Two-bone link-length preservation and bounded unreachable-target behavior.
- Rejection of degenerate bone lengths.
- Both arms across 201 samples of the full 200-degree sector at 60 px and 74.5 px reach radii.
- Elbow reference continuity (maximum adjacent desired-elbow movement below 3 px after the initial target), head clearance (at least 0.25 px), bounded wrist correction (at most 60 degrees), and grip error within the tested envelope.
- Cursor targets inside the helmet envelope being projected to a safe point.
- Independent arm controllers and correct anthropometric link lengths.
- LMB/RMB independent activation, simultaneous reaching and independent releases.
- Arm target controller execution priority relative to the joint servo.
- Servo target-reference slew rates.
- Forearm visual layering and main test-scene input hints.

### Numerical solver checks performed in this environment

A separate Python translation of the solver math was run against the same 201-point left/right sweeps. Results:

| Arm | Cursor radius | Max post-initial elbow step | Max wrist-offset step | Min head clearance | Max grip error |
|---|---:|---:|---:|---:|---:|
| Left | 60 px | 0.681 px | 5° | 0.276 px | 0.000 px |
| Right | 60 px | 0.681 px | 5° | 0.276 px | 0.000 px |
| Left | 74.5 px | 0.525 px | 10° | 0.252 px | 10.304 px |
| Right | 74.5 px | 0.525 px | 10° | 0.252 px | 10.304 px |

The elbow-step metric excludes the first sample, which represents the transition from the neutral pose to the first requested point; the physical servos slew-limit that initial target change. The 74.5 px case is near the maximum combined arm-plus-hand reach and the wrist correction can push the ideal wrist point beyond the two-bone link envelope. The nonzero endpoint error is therefore explicitly tolerated and reported, rather than hidden.

**Godot engine tests were not executed in this build environment.** No Godot 4.7.2 executable was available, and a GDScript parser could not be installed because package-network access was unavailable. The GDScript test suites are included and must be run locally. The numerical sweep above is not a substitute for Godot parsing, scene instantiation or live physics testing.

## Known issues and limitations

- Scene parsing, engine execution and physical motor response have not been verified in this environment. Local engine tests and visual playtesting are mandatory.
- Current servo stiffness, damping and torque limits are inherited from v0.1.2. The new reference slew rates are 4.0, 5.5 and 7.0 rad/s for shoulder, elbow and wrist. They may need tuning after live testing.
- The two-bone solver is not a global collision-aware planner. It addresses the helmet envelope only; other objects can block the arm physically and produce tracking error.
- The helmet-clearance wrist search is bounded to ±60 degrees. If no safe candidate exists within that range, debug data marks the clearance as unresolved.
- At near-maximum reach, helmet avoidance can produce up to approximately 10.3 px of endpoint error in the included worst-case numerical sweep. This is visible in the debug data. If local playtesting shows this is too large, the next correction should improve the geometric optimization rather than increase torque or bypass physical reach.
- There is no grip/contact acquisition or relative mouse mode in this release.
- There is no torso heading controller or leg movement system yet.
- Input events consumed by GUI controls do not start reaching; release events are also handled through `_input` so the arm does not remain stuck reaching if a GUI consumes the mouse-up event.

## Research references

- Godot 4.7 `InputEventMouseButton`: https://docs.godotengine.org/en/4.7/classes/class_inputeventmousebutton.html
- Godot 4.7 input event examples: https://docs.godotengine.org/en/4.7/tutorials/inputs/input_examples.html
- Godot 4.7 `Node.process_physics_priority`: https://docs.godotengine.org/en/4.7/classes/class_node.html
- Godot 4.7 `RigidBody2D` force/torque behavior: https://docs.godotengine.org/en/4.7/classes/class_rigidbody2d.html
- Godot 4.7 `Vector2`: https://docs.godotengine.org/en/4.7/classes/class_vector2.html
- de Leva, P. (1996), Adjustments to Zatsiorsky-Seluyanov's segment inertia parameters: https://doi.org/10.1007/BF02344327

## Manual setup and controls

1. Extract the ZIP directly over the existing SALVAGE-EVA v0.1.2 project root.
2. Open `project.godot` in Godot 4.7.2 stable.
3. Run the main test environment.
4. Hold LMB and move the cursor to control the left hand.
5. Hold RMB and move the cursor to control the right hand.
6. Hold both buttons to operate both arms independently.
7. Release one button to return only that arm to its neutral pose.
8. Press F3 and enable rig diagnostics to inspect actual/desired arm chains, grip endpoint, wrist correction and helmet clearance.
9. Run the v0.1.1, v0.1.2 and v0.1.3 test suites.
10. Manually sweep both hands around the full reach sector, including overhead boundaries, lower-side positions and near-maximum reach. Watch for oscillation, tracking error, elbow flipping, helmet intersections and joint torque saturation.

## Next milestone

v0.1.4: grip acquisition and physical attachment. Implement an oversized hand proximity sensor, actual-contact confirmation, static and dynamic surface anchors, compliant grip load transfer, overload/slip behavior, and relative mouse displacement accumulated from the exact instant of contact. Preserve independent hand state machines and test cargo reciprocity.
