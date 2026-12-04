# SALVAGE-EVA v0.1.2

Date: 2026-12-03  
Engine target: Godot 4.7.2 stable  
Release type: Articulated physics-rig foundation

## Purpose

Replace the v0.1.1 single-body placeholder with an articulated, zero-gravity astronaut skeleton. This milestone establishes segment-level mass allocation, physical limb connections, neutral-pose torque servos, a weighted fictional EVA suit, and rig diagnostics. It does not yet add player movement.

## Confirmed design settings

- Human reference mass: 75.0 kg.
- Human reference height: 1.75 m.
- Reference real EMU mass: 145.0 kg.
- Fictional suit ratio: 75% of reference EMU mass = 108.75 kg.
- Equipped astronaut mass: 183.75 kg.
- Reference peak grip strength: 390 N (the previously user-approved game baseline).
- Initial pose: neutral floating posture, with bent elbows and knees.
- Suit mass allocation: torso-heavy design estimate.
- Physics scale: 100 px = 1 m.
- World gravity: zero.

## What changed

- Added a 14-body articulated astronaut rig: head/neck, torso, two upper arms, two forearms, two hands, two thighs, two lower legs and two feet.
- Added 13 physical `PinJoint2D` connections: neck, shoulders, elbows, wrists, hips, knees and ankles.
- Added one custom torque-limited PD controller per joint. Each controller applies equal-and-opposite torque to the two connected bodies.
- Added soft angular ranges to the PD controllers. Target angles are clamped to the configured range and the same controller supplies the corrective torque.
- Deliberately disabled native `PinJoint2D` angular limits. A Godot 2D physics issue concerning ignored or unstable pin-joint angular limits remains open and was moved to engine physics triage in 2025, with another report in February 2026. The rig therefore does not rely on this engine feature for its angular range.
- Added per-segment human mass allocation using male/female composite proportions from de Leva (1996).
- Added per-segment center-of-mass fractions. The torso/pelvis proxy uses the mean trunk reference fraction; head/neck uses a centered approximation because the two anatomical segments are combined.
- Added a torso-heavy fictional suit mass allocation. The values are explicit game-design estimates, not measured EMU component weights.
- Replaced the aggregate astronaut in the test environment with the articulated rig.
- Updated collision layers so astronaut segments do not collide with one another but still collide with environment and cargo.
- Expanded F3 debugging with mass breakdown, physical body/joint counts, joint anchors, segment labels, center-of-mass markers, velocity readouts, current joint torque and configured torque cap.
- Added v0.1.2 automated tests.

## New files

- `scripts/astronaut/astronaut_rig.gd`
- `scripts/astronaut/rig_debug_overlay.gd`
- `scripts/physics/joint_servo_controller.gd`
- `scenes/astronaut/astronaut_rig.tscn`
- `versions/v0.1.2/RELEASE.md`
- `versions/v0.1.2/TESTING.md`
- `versions/v0.1.2/tests/test_runner.gd`

## Modified files

- `scripts/physics/anthropometry_profile.gd`
- `scripts/physics/astronaut_mass_model.gd`
- `scripts/test_environment.gd`
- `scenes/test_environment.tscn`
- `README.md`
- `project.godot` (release comment only)
- `versions/v0.1.1/tests/test_runner.gd` (kept the previous regression test compatible with the articulated main scene)

## Removed files

- None.

## Architecture and physics decisions

### Physical topology

The rig contains 14 independent `RigidBody2D` nodes and 13 `PinJoint2D` nodes. The central torso is a single body in this milestone; it is not split into chest and pelvis. Each limb segment has an independent mass and collision shape.

Bodies are children of a stationary `PhysicsBodies` `Node2D`. Joint nodes live under a sibling `Joints` container, and servo nodes live under `JointControllers`. The root rig transform is for spawn placement and must remain stationary after physics begins. Rigid bodies are not parented under other rigid bodies.

### Collision filtering

- Layer 1: astronaut segments.
- Layer 2: environment/handholds.
- Layer 3: movable cargo.
- Astronaut mask: environment + cargo only; no astronaut layer.
- Environment mask: astronaut + cargo.
- Cargo mask: astronaut + environment + cargo.
- `PinJoint2D.disable_collision` is also enabled for each connected pair, but global self-collision exclusion is provided by collision masks.

### Human mass allocation

Human segment fractions are the simple mean of the male and female de Leva values, with bilateral categories allocated to each side. They sum to 100% across the 14-body rig:

| Segment category | Human mass fraction | 75 kg reference mass |
|---|---:|---:|
| Head/neck proxy | 6.81% | 5.1075 kg |
| Torso/trunk + pelvis proxy | 43.02% | 32.2650 kg |
| Each upper arm | 2.63% | 1.9725 kg |
| Each forearm | 1.50% | 1.1250 kg |
| Each hand | 0.585% | 0.43875 kg |
| Each thigh | 14.47% | 10.8525 kg |
| Each lower leg/shank | 4.57% | 3.4275 kg |
| Each foot | 1.33% | 0.9975 kg |

The human mass fractions use de Leva (1996). The simplified head/neck and torso body definitions do not exactly match every segment boundary in the original data.

### Center of mass fractions

Fractions are measured from the segment's proximal endpoint toward its distal endpoint:

| Segment category | COM fraction |
|---|---:|
| Head/neck proxy | 0.5000 (centered approximation) |
| Torso/trunk + pelvis proxy | 0.5051 |
| Upper arm | 0.5763 |
| Forearm | 0.45665 |
| Hand | 0.7687 |
| Thigh | 0.38535 |
| Lower leg/shank | 0.44375 |
| Foot | 0.42145 |

The torso COM was corrected to the mean de Leva trunk value (male 0.5138, female 0.4964). The rig combines trunk and pelvis into one body, and the source gives the same COM fraction for both of those parts. The head value is an explicit approximation for the combined head/neck proxy.

### Suit mass allocation

The 108.75 kg fictional suit mass is allocated by design estimate:

- Torso: 58% (63.075 kg)
- Head/neck: 5% (5.4375 kg)
- Each upper arm: 3.5%
- Each forearm: 3.0%
- Each hand: 1.5%
- Each thigh: 5.5%
- Each lower leg: 3.5%
- Each foot: 1.5%

These allocations sum to 100%. The torso-heavy allocation is a gameplay distribution intended to represent the pressure garment, life-support hardware and backpack. It is not a measured NASA EMU component mass breakdown.

### Inertia

Collision shapes are created before physics starts. `RigidBody2D.inertia` remains at its default automatic setting (0), allowing Godot to derive planar inertia from each shape and segment mass. Manual inertia overrides are deferred until the shape-derived values can be compared against a defensible 2D projection of anthropometric inertial data. Do not apply 3D radii-of-gyration directly to this 2D rig without documenting the projection method.

### Joint connections and angular range

Each `PinJoint2D` supplies a physical connection at a shared anchor and has built-in collision disabling enabled. Its native angular limit is deliberately disabled. The custom PD controller is the only angular motor authority and also owns the soft range:

- stores each joint's initial relative angle as its neutral reference;
- expresses its limits as offsets from that neutral angle;
- clamps requested target offsets to the configured range;
- applies equal-and-opposite torque, clamped to its configured N·m cap;
- damps relative angular velocity.

This approach avoids depending on the reported `PinJoint2D` angular-limit issue and avoids having both an engine limit and a script motor compete to control the same joint. These are soft, torque-limited ranges, not unbreakable mechanical stops: a sufficiently strong external load can push a joint beyond its nominal range.

### Muscle strength versus posture-servo tuning

The `maximum_torque_nm` values currently configured for neutral-pose servos are **initial gameplay/controller tuning values**, not claims about measured human maximum voluntary joint torque. The research shows that joint strength differs by joint, movement direction, angular velocity, age, body size and sex; a single generic adult torque number would be misleading. The 390 N handgrip baseline remains the user-approved reference. Direction-specific limb strength limits should be mapped from human reference data and converted into suit/gameplay actuator limits as the limb movement controllers are implemented in v0.1.3 and later. This distinction is intentionally visible in the debug display as the current servo torque and configured servo cap.

### Geometry

Segment mass fractions and COM references are sourced from anthropometric literature. The 2D segment centerlines, visual radii and collision radii are still initial gameplay approximations scaled to the configured 1.75 m reference height. The silhouette thickness therefore does not claim survey-grade anthropometric fidelity.

## Tests included

`versions/v0.1.2/tests/test_runner.gd` verifies:

1. SI conversion regression checks.
2. Human segment mass fractions sum to 100%.
3. Suit segment mass fractions sum to 100%.
4. Human segment masses sum to 75 kg.
5. Suit segment masses sum to 108.75 kg.
6. Combined mass sums to 183.75 kg.
7. The torso-heavy suit allocation produces the expected torso mass.
8. Corrected torso and other segment COM fractions are loaded.
9. The suit toggle changes the entire rig to 75 kg and restores 183.75 kg.
10. Rig construction produces 14 bodies, 13 pin joints and 13 servo controllers.
11. Every body has a shape, positive mass, zero gravity, custom COM mode and the intended collision filtering.
12. Every pin joint resolves two rigid-body paths and excludes collision between its connected bodies.
13. Native PinJoint2D angular limits remain disabled; soft angle ranges are exposed through each servo.
14. Servo target requests outside the allowed range are clamped.
15. Both forearms exist as separate physical bodies.
16. Neutral-pose translation, rotation and velocities remain bounded over 120 physics frames.
17. Main environment, fixed handhold and four zero-gravity cargo masses instantiate correctly.

The v0.1.2 test runner is included but was **not executed in this environment** because a Godot 4.7.2 executable was unavailable. Archive integrity, project-relative file paths, mass arithmetic and source-data consistency were checked. Godot parsing, scene instantiation and runtime physics still require your local run. The v0.1.1 regression runner was updated only where its old test-scene node expectation became obsolete; its unit, aggregate-mass, gravity and cargo checks remain in place and it now checks the articulated rig.

## Compatibility and dependencies

- Target: Godot 4.7.2 stable.
- No third-party addons or plugins.
- Standard 2D physics and GDScript only.

## Known limitations

- No player input, arm reaching, IK, grip acquisition, relative mouse movement, cargo pulling, torso heading input or leg probing yet.
- The torso is one rigid body; chest/pelvis articulation is not part of this milestone.
- Segment centerlines, lengths and visual/collision outlines remain approximate 2D geometry.
- Suit segment masses are a tunable design assumption.
- Neutral servo torque limits are tuning values, not measured human strength caps.
- Soft angular ranges can be exceeded by strong external loads; they are not hard mechanical limits.
- Joint convergence and the 120-frame stability thresholds still require Godot 4.7.2 runtime verification.
- Shape-derived 2D inertias are automatic and not yet benchmarked against a chosen 2D projection of human anthropometric inertia data.

## Research references

- Godot 4.7.2 maintenance release: https://godotengine.org/article/maintenance-release-godot-4-7-2/
- Godot 4.7 `PinJoint2D`: https://docs.godotengine.org/en/4.7/classes/class_pinjoint2d.html
- Godot 4.7 `RigidBody2D`: https://docs.godotengine.org/en/4.7/classes/class_rigidbody2d.html
- Godot issue #91691, 2D `PinJoint2D` angular limits do nothing (opened 2024; still open/under assessment in the retrieved issue state): https://github.com/godotengine/godot/issues/91691
- de Leva, P. (1996), “Adjustments to Zatsiorsky-Seluyanov's segment inertia parameters,” *Journal of Biomechanics*, 29(9), 1223–1230. https://doi.org/10.1016/0021-9290(95)00178-6
- Danneskiold-Samsøe, B. et al. (2009), “Isokinetic and isometric muscle strength in a healthy population with special reference to age and gender,” *Acta Physiologica*, 197 (Suppl. 673), 1–68. https://doi.org/10.1111/j.1748-1716.2009.02022.x
- NASA Extravehicular Mobility Unit reference: https://www.nasa.gov/reference/extravehicular-mobility-unit/

## Manual setup and testing

1. Extract the ZIP directly over the v0.1.1 project root.
2. Open `project.godot` with Godot 4.7.2 stable.
3. Run the project and confirm the articulated astronaut appears in the test environment.
4. Press F3 to hide/show the debug panel.
5. Toggle the suit checkbox and verify the total changes between 75 kg and 183.75 kg.
6. Enable the rig debug checkbox and inspect the joint anchors, center-of-mass markers, segment labels and servo readouts.
7. Run the v0.1.2 test command in `TESTING.md`.

## Next milestone

v0.1.3: arm articulation and IK, independent left/right hand reach control, elbow bend preference and reach-limit handling. Before enabling player-directed motion, establish direction-specific human joint-strength references and map them to configurable suit/gameplay motor capacities. Do not add grip constraints or relative-mouse force transfer until arm IK and the motor controller are independently stable.
