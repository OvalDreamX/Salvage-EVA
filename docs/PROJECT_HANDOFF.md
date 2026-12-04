# SALVAGE-EVA — Project Handoff / Source-of-Truth Context

**Updated:** 2026-12-04  
**Current implementation:** v0.1.5 package prepared; local Godot validation pending  
**Last locally accepted release:** v0.1.4 (user confirmed all four release test suites pass after the contact-test harness correction)  
**Engine:** Godot 4.7.2 stable  
**Repository:** https://github.com/OvalDreamX/Salvage-EVA/tree/OvalDreamX-patch-1  
**Branch head inspected:** `20ebcea93eff70d2d43fb70730eb93b4b05ba9c1`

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

### v0.1.5 — Torso heading and active stabilization (package awaiting local validation)

- Adds `TorsoStabilizer`, `TorsoHeadingInputController`, `TorsoHeadingIndicator` and an F3 companion calibration panel.
- Q rotates the desired heading counterclockwise, E clockwise, both cancel; default target rate 120 degrees/second.
- Dotted ring follows torso position but does not rotate with the torso. Notch indicates a desired world-space direction initialized from the torso-local vector toward the head.
- Torque-limited PD controller applies converted torque to the central torso `RigidBody2D`; no transform or angular-velocity assignment. Existing arm/neck/leg servos remain untouched.
- Default gains: 75 N·m/rad stiffness, 30 N·m·s/rad damping, 45 N·m maximum torque. These are gameplay tuning values, not measured human muscle constants.
- Free-floating strength 25%, fully braced 100%, overall multiplier 1.0. One support point interpolates to 62.5%; two or more reach 100%.
- Support points are active hand grips plus feet with actual external rigid-body contact sustained for at least 0.05 seconds.
- Feet already have contact monitoring enabled and environment/cargo collision masks. Contacts with bodies in `astronaut_body` group are excluded.
- F3 exposes enable/disable, rotation rate, overall strength, free-floating strength, braced strength and live diagnostics.
- No existing arm IK, grip-force or hand-input scripts are modified by v0.1.5.
- **Validation status:** no Godot binary was available to the patch author. The v0.1.5 tests and live physics have not been executed by the patch author. User must run all five suites locally and perform the manual tests before v0.1.5 is accepted.

## 5. Architecture rules

Keep the following responsibilities separated:

- Input controller: mouse, Q/E, CTRL, modifiers and cursor mode.
- Hand controller: reaching, grip/release state and relative displacement.
- Arm solver: IK and elbow configuration only.
- Grip system: contact records, anchors, compliant forces, grip strength and overload.
- Torso stabilizer: desired heading, support-dependent stabilization torque and diagnostics.
- Leg controller (future): rest/alignment/probe/contact/push-off states.
- Physics rig: rigid bodies, masses, joints and integration.
- Visual rig: limb rendering, draw order, heading indicator and debug overlays.

One authoritative controller per joint. IK, stabilization and passive controllers must not fight over the same joint. Preserve typed GDScript, explicit SI units and physics updates in appropriate callbacks.

## 6. Next milestone — v0.1.6 planning only

After the user confirms v0.1.5 automated tests and manual behavior, begin a fresh planning cycle for the legs. Do not implement before inspecting the latest project/branch.

Confirmed leg design:

- Natural retracted resting posture with bent knees.
- CTRL activates probing; cursor sets aim direction/target.
- Select the best-positioned leg; both may participate for a target directly above the head.
- Align → slow probe → actual physical foot contact → faster push-off → retract.
- Releasing CTRL before contact cancels.
- An aim line alone never means a kick is ready.
- Initially rely on articulated leg physics for push-off; no separate reaction impulse unless testing proves it necessary.
- Preview differentiates no support, contact with invalid alignment and valid kick readiness.

No leg probing/push-off system is part of v0.1.5.

## 7. GitHub and source-of-truth handling

- Inspected repository: `OvalDreamX/Salvage-EVA`, branch `OvalDreamX-patch-1`.
- Last inspected branch head: `20ebcea93eff70d2d43fb70730eb93b4b05ba9c1`.
- The branch was inspected only; no commits or pushes were made by the assistant.
- On the next task, inspect the current branch head again and compare with any user-supplied ZIP. Report discrepancies before making changes.
- Never assume the inspected commit remains current if the branch has moved.

## 8. Communication expectations

Be direct, concise and technically rigorous. Identify weak design choices and explain the practical risk. Investigate root causes before fixes; do not use random changes or speculative patches. Do not repeat already confirmed decisions or claim work/testing that was not performed.
