# SALVAGE-EVA — Project Handoff / Source-of-Truth Context

**Updated:** 2026-12-04  
**Current implementation:** v0.1.8 patch prepared; user validation pending  
**Last user-accepted release:** v0.1.7 (user confirmed tests and gameplay work)  
**Engine:** Godot 4.7.2 stable  
**Repository:** https://github.com/OvalDreamX/Salvage-EVA/tree/OvalDreamX-patch-1  
**Branch:** `OvalDreamX-patch-1` (current files fetched and inspected for this phase)

This file is the current project handoff. Treat the latest user-supplied project files and inspected GitHub branch as authoritative if they differ from this document.

---

## 1. Mandatory development workflow

Act as the senior Godot gameplay/physics engineer, technical architect and development advisor. The user understands game design and systems thinking better than programming; explain consequential technical decisions clearly without basic programming lectures.

For each meaningful feature:

1. **Planning mode first.** Inspect the actual current project and relevant code; inspect the supplied/current GitHub branch when available; trace dependencies and root causes; propose scope, architecture and risks; ask only material unresolved questions. Do not code during planning.
2. Wait for the user's decisions/approval.
3. **Implementation mode.** Implement the agreed scope incrementally; avoid unrelated rewrites; run available static and engine tests; investigate failures rather than applying speculative fixes.
4. Deliver a root-relative ZIP patch that extracts directly over the project root. Exclude `.godot`, caches, temporary files and unrelated project content. Verify archive integrity and paths.
5. Maintain `versions/vX.Y.Z/RELEASE.md`, `TESTING.md` and meaningful runnable GDScript tests. Provide exact copy-paste PowerShell commands with replaceable Godot executable path and exit-code handling.
6. Clearly distinguish tests executed by the developer from tests the user must execute locally. Never claim unexecuted engine tests passed.
7. Never commit or push to GitHub unless explicitly requested. The user manually applies patches and maintains the repository.

For a genuinely trivial fix, keep planning brief but still inspect the exact code and identify the root cause.

## 2. Gameplay objective

The astronaut is controlled through physical limb interaction, not conventional directional movement. Do not add WASD movement, direct character positioning or arbitrary torso forces that bypass the limb/environment interaction model.

Primary loop: **Reach → Grip → Pull → Release → Drift → Reach again.**

Leg loop: **Aim → Align legs → Probe → Contact → Push off → Retract.**

Hands provide leverage; articulated arms transfer forces; the torso actively tracks a desired heading while remaining responsive to physical disturbances; legs probe and push against actual surfaces; momentum persists after release.

Game-assisted stabilization is explicitly allowed. Do not reject it on strict angular-momentum-conservation grounds. Use limited corrective torque and damping as an intentional gameplay aid while allowing strong external forces to overcome it.

## 3. Confirmed physical/design parameters

- Godot 4.7.2 stable; do not silently upgrade.
- 100 px = 1 metre; world gravity is zero.
- Preserve the centralized SI conversion layer in `scripts/physics/physics_units.gd`.
- Human mass 75 kg; fictional EVA suit mass 108.75 kg (75% of approximately 145 kg real EMU mass); equipped mass 183.75 kg.
- Suit mass is weighted across body segments and toggleable from F3. The suit segment split is a fictional engineering estimate, not a NASA component-mass claim.
- Human segment masses and proportions use anthropometric references where practical.
- Initial rig has 14 rigid bodies and 13 physical joints, with one torque-limited PD controller per joint.
- Neutral resting pose.
- Per-hand grip reference 390 N; grip is limited by the astronaut, not boosted by the surface. Test objects use 100% grabbability.
- Grip spring stiffness 1,800 N/m, damping 90 N·s/m, overload grace 0.08 s.
- Relative mouse sensitivity starts at 0.10.
- Hand reach arc is approximately 200 degrees per arm; cursor targets the distal grip point.

## 4. Accepted implementation history

### v0.1.1 — Physics foundation

- Greenfield project, zero-gravity test environment and centralized SI conversion layer.
- Initial mass model and baseline tests.
- User confirmed local tests passed.

### v0.1.2 — Articulated physics rig

- 14 independent rigid bodies and 13 PinJoint2D physical connections.
- Weighted human/suit mass distribution, neutral pose and torque-limited PD joint servos.
- Astronaut self-collision disabled; environment/cargo collision retained.
- F3 rig diagnostics and suit-mass toggle.
- User confirmed v0.1.1 and v0.1.2 tests passed.

### v0.1.3 — Arms and IK

- Independent LMB/RMB arm control.
- Analytical two-bone IK; elbow-branch continuity and soft constraints; no rigid elbow lock.
- IK computes targets; existing joint servos remain the sole joint-torque authorities.
- Approximately 200-degree reach sector and distal grip-point targeting.
- User confirmed v0.1.1–v0.1.3 tests passed.

### v0.1.4 — Grip and relative mouse control

- Per-hand contact recorder, proximity sensor and grip state machine.
- Proximity is advisory; grip requires recorded physical contact with a grabbable `PhysicsBody2D`.
- Compliant spring-damper point attachment applies force to hand and equal/opposite force to movable cargo.
- Grip force cap and 0.08 s overload grace.
- Captured mouse, virtual cursor, independent post-contact relative displacement and cursor restoration.
- Shift-click forced release.
- Starter handle within left-arm reach; cargo masses 10, 30, 75 and 150 kg; all test objects 100% grabbable.
- Initial test issue was a timing defect: the test examined only the last contact snapshot after the solver had already separated the bodies. The test now samples each physics tick and latches the first real contact record. Runtime grip code was not changed for that correction.
- User confirmed the corrected v0.1.4 suite passes; user also reports all v0.1.1–v0.1.4 suites pass.

### v0.1.5 — Torso heading and active stabilization (baseline)

- Adds `TorsoStabilizer`, `TorsoHeadingInputController`, `TorsoHeadingIndicator` and an F3 companion calibration panel.
- Q rotates the desired heading counterclockwise, E clockwise, both cancel; default target rate 120 degrees/second.
- Dotted ring follows torso position but does not rotate with the torso. Notch indicates a desired world-space direction initialized from the torso-local vector toward the head.
- Torque-limited PD controller applies converted torque to the central torso `RigidBody2D`; no transform or angular-velocity assignment. Existing arm/neck/leg servos remain untouched.
- Default gains: 75 N·m/rad stiffness, 30 N·m·s/rad damping, 45 N·m maximum torque. These are gameplay tuning values, not measured human muscle constants.
- Original free-floating strength 25%, fully braced 100%, overall multiplier 1.0. One support point interpolates to 62.5%; two or more reach 100%. v0.1.6 changes the free-floating default to 2%.
- Support points are active hand grips plus feet with actual external rigid-body contact sustained for at least 0.05 seconds.
- Feet already have contact monitoring enabled and environment/cargo collision masks. Contacts with bodies in `astronaut_body` group are excluded.
- F3 exposes enable/disable, rotation rate, overall strength, free-floating strength, braced strength and live diagnostics.
- No existing arm IK, grip-force or hand-input scripts are modified by v0.1.5.
- **Validation status:** the patch author did not have a Godot binary. The user subsequently confirmed v0.1.5 and later regression/gameplay validation in follow-up testing.

## 5. Architecture rules

Keep the following responsibilities separated:

- Input controller: mouse, Q/E, CTRL, modifiers and cursor mode.
- Hand controller: reaching, grip/release state and relative displacement.
- Arm solver: IK and elbow configuration only.
- Grip system: contact records, anchors, compliant forces, grip strength and overload.
- Torso stabilizer: desired heading, support-dependent stabilization torque and diagnostics.
- Leg controller: owns each leg's rest/alignment/probe/contact/push-off states and changes only its three servo references.
- Physics rig: rigid bodies, masses, joints and integration.
- Visual rig: limb rendering, draw order, heading indicator and debug overlays.

One authoritative controller per joint. IK, stabilization and passive controllers must not fight over the same joint. Preserve typed GDScript, explicit SI units and physics updates in appropriate callbacks.

## 6. v0.1.6 — Articulated legs, physical push-off and global motor tuning

**v0.1.6a hotfix accepted by the user.** The user reports that gameplay and `test.gd` both work after the hotfix added the missing `two_bone_ik.gd` dependency and corrected the typed-array return. The patch author did not execute Godot locally.

- CTRL activates leg aiming independently of LMB/RMB. Both use the hand system's shared world cursor, including the virtual cursor while the mouse is captured.
- Outside the ±15° head-forward cone, the controller selects the lower-cost leg. Within the cone, both legs activate with separated lateral targets.
- Each leg has REST → ALIGN → PROBE → KICK_READY → PUSH_OFF → RETRACT states. Releasing CTRL before valid physical contact cancels and retracts.
- A valid contact is sourced from `PhysicsDirectBodyState2D` contact data, not proximity. Astronaut self-contact is excluded. Broad but finite 65° normal/approach tolerance allows imperfect contacts while rejecting clearly sideways contacts.
- A valid contact triggers automatically after a short confirmation dwell. Push-off remains committed if CTRL is released, then the leg retracts. A continuous CTRL hold can trigger only one kick; release/repress rearms it.
- The kick is produced by active joint-servo extension into the physical surface. There is no direct body transform assignment or scripted impulse. The contact solver supplies the reaction.
- Global Muscle force and Rest joint resistance sliders scale the same per-joint PD controller in ACTIVE and REST modes respectively. Arms and legs select the appropriate mode; the neck remains passive.
- F3 is one consolidated slider-only panel with nine controls. Former diagnostic text and checkboxes are removed from the active UI.
- Free-floating stabilization default is now 0.02; overall and braced defaults remain 1.0.
- The v0.1.5 regression test is updated for the new 0.02 default; earlier historical support-interpolation calculations remain parameterized.
- **Validation status:** user confirmed the v0.1.6a gameplay and `test.gd` work. The patch author did not have a Godot 4.7.2 executable and did not run the engine tests locally.

## 7. GitHub and source-of-truth handling

- Inspected repository: `OvalDreamX/Salvage-EVA`, branch `OvalDreamX-patch-1`.
- Relevant source files were fetched from the named branch during v0.1.7 planning and implementation. No commit or push was made by the assistant.
- On the next task, inspect the current branch head again and compare it with the latest project files available in the conversation. Report discrepancies before making changes.
- Never assume the inspected commit remains current if the branch has moved.

## 8. Communication expectations

Be direct, concise and technically rigorous. Identify weak design choices and explain the practical risk. Investigate root causes before fixes; do not use random changes or speculative patches. Do not repeat already confirmed decisions or claim work/testing that was not performed.


## v0.1.6a hotfix note

The first v0.1.6 patch omitted `scripts/astronaut/two_bone_ik.gd`, although `leg_controller.gd` preloads it. This prevented the leg controller from parsing and caused downstream static-helper lookup and runtime controller-instantiation failures. The hotfix includes the dependency and makes `choose_leg_sides()` return an explicitly typed `Array[String]` for every selection branch. The user's reported engine log is the basis for this correction; local Godot execution remains pending.


## v0.1.7 — Whole-body movement integration and leg joint soft limits

**User-accepted release.** The user confirmed v0.1.6a works in gameplay and in `test.gd`, confirmed physical leg push-off through contact and articulated joint movement without a scripted impulse, then confirmed v0.1.7 gameplay and tests work.

- Configures leg joint angular-offset soft limits from each joint's captured neutral pose: hips ±165°; left knee -70°/+125°; right knee -125°/+70°; left ankle -135°/+45°; right ankle -45°/+135°.
- Knee and ankle ranges are mirrored because the rig's left/right joint rotation signs and foot geometry are opposite.
- The hip envelope was retained after sampling the current IK geometry: representative useful forward/diagonal targets approach 160°. A 120° hip limit would clip routine aiming.
- The modeled foot needs about 126° of ankle offset for the representative forward target. A symmetric ±65° limit would prevent the current foot alignment and risk compromising push-off, so the useful direction is permitted asymmetrically on each side.
- Existing `JointServoController` remains the sole torque authority. IK target requests are clamped; no second controller, hard joint stop or infinite-force constraint is introduced.
- Exposes requested and accepted joint targets, target clipping, current range overrun and signed correction error in servo diagnostics.
- Leg IK debug output reports per-joint limits and `LIMITED REACH`; the cursor preview uses the warning color for this status.
- Adds regression coverage for normal forward reach, explicit near-target clipping and concurrent arm/leg activation; combined physical grip + push-off + torso stabilization remains a manual runtime acceptance test.
- The existing leg probe/contact/push-off/retract state machine and physical reaction-force implementation are intentionally unchanged.
- Adds `versions/v0.1.7/tests/test_runner.gd` for soft-limit math, mirrored knee limits, runtime configuration of all six leg joints, target clipping, correction direction and arm-limit regression.
- Manual validation still required for combined grip + push-off + torso stabilization, both-leg activation, sustained momentum and full regression.

Source baseline: branch `OvalDreamX-patch-1`. Assistant inspected the relevant source files but did not commit or push.


## 9. v0.1.8 — Opposite leg aiming, narrow rest pose and hand target filtering

**Patch prepared; user validation pending.** The user reported three issues after accepting v0.1.7: legs aim toward the mouse instead of away from it; the legs can splay almost 90 degrees each side and fold toward the head; hands jitter during reaching and possibly gripping, including with suit mass disabled. The user explicitly approved narrowing the resting pose to approximately 15–20 degrees outward per leg and accepted soft joint limits.

### Leg aiming geometry

- The cursor now defines a line through each hip. The target for that foot is reflected across the hip: `foot_target = 2 * hip_world - mouse_world`.
- Geometric order is foot target → hip → mouse. Each leg calculates its own target using its own hip pivot.
- Removed the old artificial lateral offset when both legs are active; the two hip pivots already produce separate collinear targets.
- Side selection still uses cursor direction relative to head-forward; target-cost selection evaluates the reflected target.
- Mouse-at-hip uses a deterministic target 100 px opposite the headward fallback.

### Narrower leg rest pose and limits

- `JointServoController.set_neutral_relative_angle()` rebases a joint's reference pose without moving bodies or assigning velocity. The existing PD servo moves the physical joints toward the new rest configuration through torque.
- Left/right thigh neutral relative angles are -163°/+163°, equivalent to 17° outward from the downward torso axis. Shank and foot neutral relative angles are mirrored: left (-27°, +25°), right (+27°, -25°).
- Soft offsets from this new neutral pose: hip ±45°; left knee -15°/+110°, right knee -110°/+15°; both ankles ±45°.
- The ranges deliberately limit extreme splay/headward folding. They are tuning values for this planar rig, not a direct clinical joint-angle model. External loads can still exceed soft limits if they overpower the servo.

### Hand jitter investigation and mitigation

- Inspected `HandInputController`/`HandGripController`/`ArmController`/`JointServoController` responsibilities. The cursor target was overwritten directly by render-rate mouse input; the arm IK consumed the latest reference at physics rate with no target filter.
- `ArmController` now applies a 25 ms exponential low-pass to the target at physics rate and exposes raw/filtered target values plus filter error in debug state.
- The grip controller continues to feed the same arm IK target from its compliant anchor; the grip force model and gains were not changed.
- This reduces high-frequency target-reference noise but does **not** prove the physical hand oscillation is resolved. Suit-off jitter may involve servo/grip dynamics. Do not change gains speculatively. Compare suit-on/off and inspect arm servo angular error/velocity/torque plus grip required/applied force if jitter remains.

### Validation status and next steps

- Patch author could not run Godot 4.7.2 in this environment. No GDScript parse, engine test or gameplay result is claimed.
- User should run `versions/v0.1.8/tests/test_runner.gd`, then the full v0.1.1–v0.1.8 regression suite.
- Manually verify opposite-ray foot aiming, both-leg target geometry, the narrowed 17° outward rest pose, restricted splay/headward folding, physical push-off, grip-plus-push-off and hand jitter with suit mass both enabled and disabled.
- If hand jitter persists, obtain a reproducible sequence and telemetry before changing servo gains. Determine whether noise originates in cursor input, IK references, servo response or compliant grip forces.
- Next phase after v0.1.8 acceptance: use manual test results to decide whether to tune leg reach envelopes or isolate/fix any remaining hand/grip oscillation. Do not introduce new movement systems until the current interaction loop is stable.

### New source files and release files

- Modified: `scripts/astronaut/leg_controller.gd`, `scripts/astronaut/torso_heading_input_controller.gd`, `scripts/physics/joint_servo_controller.gd`, `scripts/astronaut/arm_controller.gd`.
- Added: `versions/v0.1.8/RELEASE.md`, `versions/v0.1.8/TESTING.md`, `versions/v0.1.8/tests/test_runner.gd`, `docs/NEXT_CHAT_HANDOFF_PROMPT.md`.
