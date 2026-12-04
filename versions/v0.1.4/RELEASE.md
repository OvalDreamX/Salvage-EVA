# SALVAGE-EVA v0.1.4 — Grip Acquisition and Relative Mouse Control

Date: 2026-12-03  
Engine target: Godot 4.7.2 stable  
Base release: v0.1.3  
Release type: Physical hand grip, compliant force transfer and relative cursor mode

## Purpose

Implement the first complete interaction in the core EVA movement loop: the astronaut reaches with a hand, physically contacts a configured surface, grips it, and uses post-contact mouse movement to create arm tension. The grip applies forces to the hand and equal-and-opposite reaction forces to movable cargo. Releasing or overloading the grip removes the attachment without cancelling the momentum already generated.

A dedicated starter handle is present within the left arm's reachable sector in the opening test scene.

## Confirmed design

- LMB independently controls the left hand; RMB independently controls the right.
- Holding a button starts absolute cursor reaching. Releasing it releases the corresponding grip and returns that arm toward its resting pose.
- Holding both buttons operates both hands independently.
- Shift + click force-releases the corresponding hand and blocks reacquisition until that button is released.
- There is no free-space latching. Grip acquisition requires a recorded physical hand-body contact with a `PhysicsBody2D` carrying a direct child named `GrabbableSurface`.
- Each hand has a proximity `Area2D` with a sensor radius 1.35 times its physical hand collision radius. Proximity is diagnostic/candidate detection only; it never attaches a grip.
- Contact points on the hand and collider are captured separately through `RigidBody2D._integrate_forces()` and `PhysicsDirectBodyState2D`.
- On acquisition, the contact points are stored independently in each body's local coordinates. This keeps anchors attached to their respective physical surfaces as either body moves.
- The hand's distal grip-point offset from the actual collision contact point is also captured in the target body's local coordinates. The IK target therefore starts at the hand's existing distal-point world position instead of snapping to the target's surface contact point. This offset follows target rotation; subsequent mouse displacement is added in world coordinates.
- The grip uses a custom compliant spring-damper point attachment, not a visual-only spring and not an infinitely rigid joint.
- The initial attachment coefficients are 1,800 N/m stiffness and 90 N·s/m damping. These are gameplay tuning values and remain configurable through the grip controller API.
- The applied force is capped to the hand's effective grip limit. The baseline is 390 N per hand. A surface has a multiplier in [0, 1], with 100% representing the full human reference, not strength beyond the astronaut's own limit.
- Sustained force demand greater than the grip limit accumulates an overload timer. The grip releases after 0.08 seconds. Demand falling back to or below the limit resets the timer.
- The target receives the equal-and-opposite force at its own contact anchor when it is a movable, unfrozen `RigidBody2D`. Static targets provide external reaction without receiving a scripted force.
- While one or more hands are gripped, the OS pointer is captured and hidden; a virtual cursor remains visible in-game. On the first grip, the virtual cursor is synchronized to that hand's actual distal grip-point reference so the mouse-relative origin matches the contact event. Acquiring a second grip does not recenter the shared cursor. The last grip release restores the OS cursor at the virtual cursor location.
- Captured mouse motion uses `screen_relative`, transformed through viewport stretch and canvas transforms before applying the 0.10 sensitivity ratio. The relative displacement is accumulated from motion events after contact; absolute cursor position is not reused as the grip displacement.
- If one hand is gripping and the other is still reaching, the reaching hand continues to follow the virtual cursor.
- Mouse input is consumed while captured so clicks at the OS cursor's locked center are not accidentally sent to debug UI controls.
- Losing application focus releases held hands and restores a visible cursor without trying to warp the pointer while the application is unfocused.

## What changed

- Added `HandContactBody`, attached to both physical hand rigid bodies, to snapshot actual contact bodies and their two contact points from the physics integration callback.
- Added `GrabbableSurface`, a reusable child component for defining whether a body is grabbable and its grip-strength multiplier.
- Added `GripForceModel`, a pure SI-space helper for spring-damper force, force caps, overload timing and N-to-engine-force conversion.
- Added `HandGripController`, one per hand, with REST, REACHING, GRIPPED, FORCE_RELEASED and OVERLOAD_RELEASED states.
- Added per-hand `Area2D` proximity sensors that detect grabbable candidates but do not create attachment.
- Added a deterministic contact selection rule: when multiple valid contacts exist, choose the contact nearest the distal hand grip point.
- Added compliant anchor forces applied every physics tick to the hand and, where applicable, the reciprocal force applied to movable cargo.
- Added per-point velocity calculation about each `RigidBody2D` center of mass so rotational motion contributes correctly to relative anchor velocity.
- Added captured mouse control, a shared virtual cursor, first-grip cursor synchronization, per-hand relative displacement accumulation and cursor restoration after the final grip is released.
- Added F3 debug status for each hand, including grip state, candidate/contact counts, force demand, applied force, grip limit, overload timer and relative displacement. The rig diagnostics overlay draws both anchors and the desired post-contact hand target.
- Added a mouse-sensitivity slider to the debug panel, initially 0.10 and clamped from 0.01 to 0.50.
- Updated the test scene: cargo collision rectangles are slightly smaller than visible geometry; cargo, existing fixed handhold and new `StarterHandle` have 100% grabbability.
- Placed `StarterHandle` at world position (740, 392), within the left arm's 200-degree aiming sector and maximum reach from its neutral shoulder position.
- Added v0.1.4 regression coverage for SI force math, force caps, overload timing, transformed captured-mouse deltas, actual hand contact reporting, the 14-body rig, both grip controllers, proximity sensors, object grabbability, starter handle reach/sector, release states and sensitivity configuration.

## New files

- `scripts/grip/hand_contact_body.gd`
- `scripts/grip/grabbable_surface.gd`
- `scripts/grip/grip_force_model.gd`
- `scripts/grip/hand_grip_controller.gd`
- `versions/v0.1.4/RELEASE.md`
- `versions/v0.1.4/TESTING.md`
- `versions/v0.1.4/tests/test_runner.gd`
- `versions/v0.1.4/tests/mock_arm_controller.gd`

## Modified files

- `README.md`
- `project.godot` (release metadata comment)
- `scenes/astronaut/astronaut_rig.tscn` (release metadata comment)
- `scenes/test_environment.tscn`
- `scripts/astronaut/astronaut_rig.gd`
- `scripts/astronaut/hand_input_controller.gd`
- `scripts/astronaut/rig_debug_overlay.gd`
- `scripts/test_environment.gd`

## Removed files

- None.

## Architecture decisions

### Physical contact is authoritative

The hand's proximity `Area2D` is deliberately non-authoritative. It supplies a list of nearby grabbable candidates and a useful debug count. Actual acquisition uses contact records from the hand's `RigidBody2D._integrate_forces()` callback. This avoids treating an aim line or sensor overlap as a successful grip.

The collector uses `get_contact_local_position()` for the hand-side contact and `get_contact_collider_position()` for the collider-side contact. Godot 4.7 documents both positions as global coordinates. Contact monitoring and a nonzero `max_contacts_reported` are enabled on the hands. See the official API references below.

### Separate contact anchors

The hand and target use their respective recorded contact points. Each is converted into that body's local coordinates at acquisition time. This avoids attaching both local anchors to a midpoint that may lie between two penetrating collision surfaces. During grip, those local anchors move with their own physical bodies. The solver's distal grip point is not necessarily identical to the hand collision contact point, so the initial vector from target contact to distal grip point is also saved in target-local coordinates. The IK target begins at its pre-grip world position (avoiding an acquisition snap), follows target rotation, and receives later mouse displacement in world coordinates.

### Compliant attachment and force transfer

The force demand is calculated in SI units:

`F_required = k * (x_target - x_hand) + c * (v_target_at_anchor - v_hand_at_anchor)`

Anchor position error is converted from pixels to metres and point velocity from pixels/second to metres/second. The result is capped to the effective grip strength, then converted from newtons to Godot force units using the project's 100 px/m scale.

The applied force is applied to the hand at its anchor offset. An equal-and-opposite force is applied to a movable target body at the target anchor offset. Applying force at an offset allows rotation as well as translation. Point velocity is computed around each body's world-space center of mass, not the body node origin.

The attachment is intentionally compliant rather than infinitely rigid. Some anchor separation is expected under load. The initial stiffness and damping values are starting tuneable values; actual dynamic response and solver stability require local runtime testing.

### One controller per hand

Each hand controller owns its own acquisition, anchor, relative displacement, force calculation, overload timer and release state. The shared `HandInputController` owns only OS mouse mode, virtual cursor state and input dispatch. The arm IK controller remains responsible for calculating joint targets; existing PD servos remain the only joint torque authorities.

### Relative cursor reference

Relative displacement starts at zero at the exact grip acquisition event. Only subsequent captured motion deltas are accumulated. On first capture, the shared virtual cursor is synchronized to the newly gripping hand's initial distal grip-point target. Each hand's relative displacement starts at zero at its own acquisition event. The cursor sensitivity ratio scales subsequent deltas before they are added to that hand's initial distal grip-point position relative to the target's contact anchor. The offset is stored in target-local coordinates so it follows target rotation, while subsequent mouse displacement remains world-relative. Acquiring a second grip does not recenter the shared cursor, preserving the first hand's relative-control continuity. A reaching hand (if the other hand is already gripping) continues to use the shared virtual cursor as an absolute target.

### Grip-strength semantics

The `GrabbableSurface.grip_strength_multiplier` range is restricted to 0–1.0. At 1.0 the surface does not weaken the astronaut's baseline hand grip; it does not grant superhuman strength. The test objects all use 1.0. A multiplier of 0 disables gripping.

## Compatibility and dependencies

- Godot 4.7.2 stable.
- No third-party addons or plugins.
- Uses built-in `RigidBody2D`, `PhysicsDirectBodyState2D`, `Area2D`, input and viewport transform APIs.
- Retains previous release folders and tests for v0.1.1, v0.1.2 and v0.1.3.

## Tests

`versions/v0.1.4/tests/test_runner.gd` covers:

- Spring/damper SI unit conversion.
- Correct independent spring and damping contributions.
- Force clamping and no artificial force amplification below the grip limit.
- Overload timer accumulation and reset below the limit.
- Captured mouse screen-delta conversion through viewport stretch and canvas transforms.
- First-grip cursor-reference selection and safe fallback when no active grip record is available.
- Actual `PhysicsDirectBodyState2D` contact capture and end-to-end grip acquisition against a static grabbable body, including release.
- Preservation of the distal grip-point offset at acquisition, world-relative mouse displacement, and offset rotation with movable targets.
- A grip-controller integration test proving that a real recorded contact with a grabbable body enters `GRIPPED`, post-contact displacement starts at zero, mouse deltas accumulate on the distal grip target, and normal input release detaches it.
- Articulated rig counts and the creation of two independent grip controllers.
- Initial sensitivity value and debug sensitivity updates.
- Starter handle existence, 100% grabbability, left-arm maximum reach and 200-degree reach-sector inclusion.
- Hand contact monitoring, hand proximity sensors and sensor collision masks.
- 100% grabbability for all four cargo masses, existing fixed handhold and starter handle.
- REST/REACHING/forced-release state behavior and prevention of grip without contact.

The prior v0.1.1, v0.1.2 and v0.1.3 suites remain in the project and are included in the combined PowerShell command.

**Execution status for this package:** Godot 4.7.2 is not installed in this build environment, so the GDScript suites, scene parsing and runtime physics behavior were not executed here. The ZIP archive and paths were checked, source references were audited, and pure SI relationships/coordinate conversions were checked during implementation. These checks do not substitute for running the four engine test suites and manually testing the grip loop in Godot.

## Known issues and limitations

- The physical contact-to-grip path, arm tracking under grip load, cursor capture/restore behavior and cargo reciprocity require live Godot playtesting. No engine-level success is claimed here.
- The compliant anchor is force-based, not a hard constraint. Some stretch is expected; the stiffness and damping values may need tuning after runtime testing.
- The applied force is capped at 390 N at 100% grabbability. Actual required force above the limit continues to be measured during the 0.08-second grace window, while applied force remains capped.
- Grip strength uses the selected 390 N peak-grip reference as a gameplay limit. It is not a validated sustained-load rating for a suited astronaut hand.
- The current overload model uses the magnitude of the spring-damper force demand. It does not yet model fatigue, glove friction variation, grip directionality or multiple contact patches.
- If an object is not a direct `PhysicsBody2D` with a direct child named `GrabbableSurface`, it is not grabbable in this release. StaticBody2D and RigidBody2D objects are supported; arbitrary TileMap surfaces need a future adapter.
- If a gripped target becomes invalid or its grabbable component is disabled, the controller releases safely and blocks re-acquisition until the held mouse button is released.
- Dynamic cargo receives the equal-and-opposite grip force. Static bodies do not receive force calls because they are immovable.
- The force model does not yet include rotational compliance across a finite palm patch; it models a single point attachment per hand.
- The hand proximity sensor candidate list is diagnostic and may update one physics frame after an overlap change. Contact records are the authoritative attachment trigger.
- Mouse capture and warp behavior is platform/window dependent. The project is configured for desktop use; Linux/macOS/Windows should be checked locally.
- No torso heading controller or leg probing/push-off system is implemented yet.

## Research references

- Godot 4.7 `PhysicsDirectBodyState2D`: https://docs.godotengine.org/en/4.7/classes/class_physicsdirectbodystate2d.html
- Godot 4.7 `RigidBody2D`: https://docs.godotengine.org/en/4.7/classes/class_rigidbody2d.html
- Godot 4.7 `Area2D`: https://docs.godotengine.org/en/4.7/classes/class_area2d.html
- Godot 4.7 `InputEventMouseMotion`: https://docs.godotengine.org/en/4.7/classes/class_inputeventmousemotion.html
- Godot `Input` mouse mode and `warp_mouse()`: https://docs.godotengine.org/en/latest/classes/class_input.html
- Godot 4.7 `Viewport` transforms and GUI input: https://docs.godotengine.org/en/4.7/classes/class_viewport.html

## Manual setup and controls

1. Extract the ZIP directly over the existing SALVAGE-EVA v0.1.3 project root.
2. Open `project.godot` with Godot 4.7.2 stable.
3. Run the main test environment. The cyan/green `STARTER HANDLE // LEFT ARM` is placed within left-arm reach before any movement input.
4. Hold LMB and move the visible cursor onto the starter handle. The left hand must physically touch it before `GRIPPED` appears.
5. On contact, the OS cursor should disappear, a virtual crosshair should appear, and the relative grip displacement should start at zero.
6. Move the mouse. The desired hand target should move by 10% of the captured mouse delta. The hand remains physically attached while arm tension moves the astronaut.
7. Release LMB. The grip should release, the arm should return toward rest, and the OS cursor should reappear at the virtual cursor position.
8. Repeat with RMB on a cargo object. Verify that astronaut and movable cargo receive reciprocal movement.
9. Increase the load until the required grip force exceeds the hand's limit continuously for 0.08 seconds. The grip should release. Brief overload spikes shorter than the grace period should not release it.
10. Hold Shift and click a gripped hand to force immediate release.
11. Test both hands gripping simultaneously. Releasing one must not restore the OS cursor while the other remains gripped.
12. Press F3 to inspect per-hand candidates, physical contacts, anchors, relative displacement, required/applied grip force, grip limit and overload timer. The sensitivity slider starts at 0.10.
13. Run all four test suites with the PowerShell commands in `TESTING.md`.

## Next milestone

v0.1.5: torso heading and active stabilization. Implement the Q/E heading notch and torque-based, game-assisted posture stabilization while keeping the accepted grip and arm systems intact. Do not begin leg probing until the grip loop is stable under hands-only playtesting.


## Post-release test-harness correction — 2026-12-04

A local Godot 4.7.2 run reported 63 passing checks and one failure in the contact-recorder test. The same run passed the end-to-end checks proving that a real physical contact enters `GRIPPED`, identifies the contacted body, and initializes the grip target correctly.

Root cause: `HandContactBody` publishes a per-physics-step snapshot. The test waited eight physics frames and checked only the final snapshot. The solver can resolve the initial overlap after contact has already been consumed by the grip controller, leaving the final snapshot empty. This was a test timing defect, not evidence of failed grip acquisition.

Correction: the test now samples every physics frame, retains the first observed contact record, and waits for the grip state to become active. Runtime scripts and physics behavior are not changed by this correction. The user must rerun the v0.1.4 suite to confirm the corrected harness locally.
