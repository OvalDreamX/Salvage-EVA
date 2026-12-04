# SALVAGE-EVA — Project Handoff / Source-of-Truth Context

**Prepared:** 2026-12-04  
**Current project release:** v0.1.4 (test-harness correction pending local confirmation)  
**Engine target:** Godot 4.7.2 stable  
**Project type:** Greenfield 2D top-down zero-gravity EVA salvage game  
**Scale:** 100 pixels = 1 metre  
**World gravity:** zero  
**Repository:** User is preparing a GitHub branch; repository URL/branch has not yet been supplied in this handoff.

This document is intended to be supplied to the next ChatGPT conversation together with the current project ZIP and the GitHub branch URL. Treat the actual uploaded project files and repository branch as authoritative over any recollection in a chat summary.

---

## 1. Developer workflow — mandatory

Act as senior Godot gameplay/physics engineer, technical architect and advisor. User understands game design and systems thinking better than programming; explain consequential technical decisions clearly, without basic programming lectures.

For every meaningful feature:

1. **Planning mode first.** Inspect the actual current project and relevant code; inspect the supplied GitHub branch when available; trace dependencies and root causes; propose scope, architecture and risks; ask only decisions that materially affect implementation. Do not code during planning.
2. User approves/corrects the plan.
3. **Implementation mode.** Implement the agreed scope incrementally; avoid unrelated rewrites; run available static and engine tests; investigate failures rather than applying speculative fixes.
4. Deliver a root-relative ZIP patch that extracts directly over the project root. Do not include `.godot`, caches, unrelated files or an unnecessary enclosing directory. Verify ZIP integrity and paths.
5. Maintain release notes and runnable tests in `versions/vX.Y.Z/`. Provide exact PowerShell commands with a replaceable Godot executable path and exit-code handling.
6. Distinguish tests actually run by the developer from tests the user must run locally. Never claim Godot tests passed unless they were executed.
7. Never commit/push to GitHub unless explicitly requested. User manually applies patches and maintains the repository.

For trivial fixes, keep planning brief, but still inspect the exact code and explain the root cause.

## 2. Core gameplay objective

The astronaut is not moved by conventional directional controls. No WASD movement, direct character positioning, or artificial torso movement forces that bypass the limbs/environment.

Primary loop:

**Reach → Grip → Pull → Release → Drift → Reach again.**

Secondary leg loop:

**Aim → Align legs → Probe → Contact → Push off → Retract.**

Hands provide leverage; articulated arms transfer forces; torso actively stabilizes its desired orientation but remains subject to physics; legs probe and push against real surfaces; momentum persists after release.

The game is allowed to use game-assisted stabilization. Do not insist on strict biomechanical realism when it conflicts with the user's explicit gameplay direction. The user's explicit instruction is that the torso stabilization should use damping and internal torque to mimic unconscious human stabilization in zero-g and apply offset torque without excessive rotation. External contacts still produce real reaction forces, but do not use that fact to reject the requested stabilization behavior.

## 3. Confirmed physical and design parameters

- Godot 4.7.2 stable. Do not upgrade silently.
- 100 px = 1 m; SI mass/force/torque conventions must be preserved through the existing conversion layer.
- Astronaut mass baseline: 75 kg human + 108.75 kg fictional EVA suit = 183.75 kg with suit enabled. The suit is 75% of a real EVA suit mass of approximately 145 kg.
- Suit mass distribution: weighted across body segments; toggleable from F3 debug window.
- Human mass distribution: anthropometric segment model, not a single torso mass.
- Initial rig pose: neutral.
- Joint control: torque-limited servo/PD controllers.
- Suit segment allocation is a fictional design estimate, not a claimed NASA component-level mass breakdown.
- Human limb/body mass and segment geometry should use credible anthropometric references where possible.
- Test-scene grabbable objects all have 100% surface compatibility. This does not exceed the astronaut's own configured grip capacity.
- Optional cargo objects have varied realistic masses.
- Per-hand grip reference currently 390 N; two hands 780 N only when both independently apply their own capacity.
- Initial grip spring stiffness 1,800 N/m; damping 90 N·s/m; overload grace 0.08 s.
- Relative mouse sensitivity initial value 0.10.
- Hand aiming sector: approximately 200 degrees per arm around the head-facing reference, adjustable if a better anatomical/gameplay envelope is justified. Cursor denotes the distal grip point.

## 4. Current implemented architecture and milestones

### v0.1.1 — initial physical foundation

- Greenfield starting project.
- Physics-unit conversion layer and initial mass model.
- Test environment and baseline tests.
- User reports v0.1.1 tests passed locally.

### v0.1.2 — articulated physics rig

- 14 rigid-body segments and 13 physical joints.
- Weighted human and fictional suit mass distribution.
- Neutral initial pose.
- Torque-limited PD/servo joint controllers.
- Soft angular ranges handled by the authoritative servo controller rather than depending on unreliable native PinJoint2D angular-limit behavior.
- Self-collision disabled; environment/cargo collision retained.
- F3 diagnostics and suit mass toggle.
- User reports v0.1.1 and v0.1.2 tests passed locally.

### v0.1.3 — arm articulation and IK

- Independent left/right hand reaching: LMB and RMB.
- Analytical two-bone IK for shoulder/elbow/hand target.
- Elbow continuity tracking to prevent branch flips.
- Soft constraints; no hard elbow lock.
- Existing PD servos remain sole joint torque authorities; IK computes targets only.
- Approximately 200-degree per-arm aiming sector.
- Cursor target is the distal grip point.
- Helmet clearance handled through wrist orientation correction and target projection only when needed.
- User reports v0.1.1, v0.1.2 and v0.1.3 tests all passed locally.

### v0.1.4 — grip acquisition and relative mouse control

- Each hand has its own contact recorder, proximity Area2D and grip controller.
- Proximity is advisory only; grip requires actual rigid-body contact with a `PhysicsBody2D` carrying a direct child `GrabbableSurface`.
- Actual contacts are collected in `HandContactBody._integrate_forces()` using `PhysicsDirectBodyState2D`.
- Each hand independently reaches, grips, releases and tracks relative displacement.
- Custom compliant spring-damper point attachment applies force to hand and equal/opposite force to movable cargo at separate local-space anchors.
- Force is capped at effective hand grip capacity. Overload must persist for 0.08 s before release.
- Cursor is captured/hidden while at least one grip is active; a virtual cursor remains visible. Restore OS cursor after final grip release.
- Relative displacement starts at zero on contact and accumulates from post-contact mouse deltas. No absolute cursor position reconstruction.
- Shift+click force releases and blocks reacquisition until button release.
- Starter handle included within left arm reach and 200-degree sector in starting test scene.
- Cargo masses: 10, 30, 75 and 150 kg. Starter handle, fixed handhold and all cargo are 100% grabbable.
- F3 grip diagnostics include state, candidates, contacts, anchors, mouse displacement, force demand/applied force, limit and overload timer.

## 5. Current v0.1.4 test failure and exact diagnosis

User ran the v0.1.4 suite in Godot 4.7.2. Result: **64 checks, 1 failure**. All force-model, mouse, grip acquisition, target identity, relative displacement, release, rig structure, starter handle, sensors, grabbability and input state checks passed except:

`FAIL: Hand contact recorder receives a real rigid-body contact`

Crucially, these same-run checks passed:

- `Physical contact with a grabbable surface enters GRIPPED`
- `Acquired grip references the actual contacted physics body`
- `Grip acquisition sends the preserved distal target to the arm controller`
- `Relative displacement starts at zero on physical contact`

Root cause: `HandContactBody` replaces `_contact_records` with a snapshot of contacts from the latest `_integrate_forces()` call. The original test waited eight physics frames and only then checked the latest snapshot. The physics solver can resolve the initial overlap and separate the bodies after a valid contact was already recorded and consumed by the grip controller. Thus, the final-frame snapshot may be empty even though contact and grip acquisition occurred correctly.

**Correction prepared in this handoff patch:** the test now samples every physics frame, latches the first observed non-empty contact record, and waits for `GRIPPED`. Runtime grip scripts are unchanged. This fixes the test's temporal assumption; it does not weaken the test to accept sensor overlap or fake contact.

The user must rerun the v0.1.4 suite against the corrected patch. Do not claim the correction passed until the user supplies the output.

## 6. Current immediate task

Apply the accompanying v0.1.4 hotfix patch over the current v0.1.4 project. Run at minimum:

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path
& $Godot --headless --path $Project --script "res://versions/v0.1.4/tests/test_runner.gd"
if ($LASTEXITCODE -ne 0) { throw "v0.1.4 tests failed: $LASTEXITCODE" }
Write-Host "v0.1.4 tests passed."
```

Also rerun the previous three suites if convenient; the previous local confirmation was that v0.1.1, v0.1.2 and v0.1.3 all passed before this v0.1.4 test correction.

Manual v0.1.4 acceptance still matters: reach the starter handle with LMB, verify actual contact before grip, pull and observe astronaut reaction, release and preserve momentum, pull movable cargo and observe reciprocal movement, test overload, both hands, Shift-click and cursor capture/restoration.

## 7. Next planned milestone — v0.1.5

After the v0.1.4 suite and manual grip interaction are accepted, begin a new **planning cycle** for torso heading and active stabilization. Do not start implementation before inspecting the latest user project/branch and asking only material design questions.

Confirmed design:

- Dotted circular indicator centered on torso.
- A notch represents desired heading: direction from torso center toward head.
- Q/E rotate desired heading.
- Notch rotates independently of actual torso orientation.
- Torso tracks desired heading using torque, not direct rotation assignment.
- Stabilization is weaker while free-floating and stronger with one/both hands gripping or feet braced.
- Enable/disable and adjustable strength values in F3.
- Torque and damping are game-assisted, limited and must not erase momentum or act as an absolute lock.
- Preserve physical external forces and avoid directly setting body transform/velocity.

Leg probing/push-off is a later milestone, not part of v0.1.5 unless user explicitly changes scope.

## 8. Later intended milestones

### Legs

- Natural retracted bent-knee resting pose.
- CTRL activates probing; cursor is aim direction/target.
- Select best-positioned leg; both may participate for a target directly above the head.
- Align → slow probe → real foot contact → automatic faster push-off → retract.
- Releasing CTRL before contact cancels.
- No kick based solely on aiming line or preview.
- Initial kick relies on articulated leg physics; no artificial reaction impulse unless testing proves it insufficient.
- Preview distinguishes no support, contact but invalid alignment, and valid kick readiness.

### Further movement loop

- Improve whole-body interaction and stability.
- Refine collision geometry and cargo handling.
- Add further test scenarios only when they validate actual functionality.

## 9. Architectural rules

Keep responsibilities separate:

- Input controller: mouse, Q/E, CTRL, modifiers and cursor mode.
- Hand controller: reaching/gripping/relative displacement/release state.
- Arm solver: IK and elbow configuration only.
- Grip system: contact records, anchors, compliant forces, grip strength/overload.
- Torso controller: heading target and stabilization torque.
- Leg controller: rest/alignment/probe/contact/push-off state machine.
- Physics rig: body masses, joints and integration.
- Visual rig: limb rendering, draw order, indicators and debug overlays.

One authoritative controller per joint. IK, stabilizer and passive controller must never compete by applying torque to the same joint. Preserve typed GDScript, explicit units, reusable components, clear state machines and physics updates in appropriate callbacks.

## 10. GitHub handoff

The user intends to upload the complete current project to a GitHub branch. No repository URL or branch name was provided in this conversation.

When available, the next chat should:

1. Ask for or use the branch URL supplied by the user.
2. Inspect the branch and compare it with the uploaded project ZIP/local state.
3. Treat the user's actual current branch and project as the source of truth; report discrepancies before implementation.
4. Do not commit or push unless explicitly requested.
5. Use the project version in the files, not a guessed version from chat history.

## 11. Communication expectations

- Be direct, concise and technically rigorous.
- Rate confidence on claims as `[Certain]`, `[Likely]` or `[Guessing]` where useful.
- Say when a design is technically weak; do not agree merely to be agreeable.
- Investigate root causes before fixes; no random changes or speculative patching.
- No unsolicited greetings or filler.
- Do not re-ask already settled decisions listed in this document.
