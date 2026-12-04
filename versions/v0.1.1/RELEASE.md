# SALVAGE-EVA v0.1.1

Date: 2026-12-03  
Engine target: Godot 4.7.2 stable  
Release type: Greenfield physics foundation

## Purpose

Create the initial project structure and establish the physical scale, zero-gravity world settings, baseline astronaut mass configuration, debug toggle, and representative cargo test objects.

## Design baseline

- Human baseline: 75 kg, 1.75 m.
- Reference real EMU mass: 145 kg.
- Fictional suit mass: 75% of real EMU = 108.75 kg (displayed to one decimal place as 108.8 kg).
- Astronaut aggregate mass with suit enabled: 183.75 kg.
- Astronaut aggregate mass with suit disabled: 75 kg.
- Peak handgrip reference: 390 N. This is a gameplay baseline, not a sustained glove/handhold rating.
- World gravity: zero.
- Scale: 100 px = 1 m.

## What changed

- Created a clean Godot project targeting 4.7.2.
- Added centralized SI conversion helpers.
- Added a configurable anthropometry resource and aggregate mass model.
- Added a test environment with a placeholder astronaut rigid body, fixed handhold, and four movable cargo bodies (10, 30, 75, 150 kg).
- Added F3 debug panel and an EVA suit mass checkbox.

## Files

### New
- `project.godot`
- `README.md`
- `scripts/physics/physics_units.gd`
- `scripts/physics/anthropometry_profile.gd`
- `scripts/physics/astronaut_mass_model.gd`
- `scripts/test_environment.gd`
- `resources/default_anthropometry.tres`
- `scenes/test_environment.tscn`
- `versions/v0.1.1/RELEASE.md`
- `versions/v0.1.1/tests/test_runner.gd`

### Modified
- None.

### Removed
- None.

## Architecture decisions

- The initial astronaut is represented by one aggregate `RigidBody2D`. This is deliberately temporary; segment-level mass distribution, inertias, and joints belong to v0.1.2.
- The suit mass toggle is a debug-only configuration control. Toggling it changes aggregate astronaut mass immediately.
- The project uses zero world gravity. No movement forces or conventional movement input are implemented in this release.
- Physics conversion helpers are centralized to prevent scattered scale constants.
- All test cargo has gravity disabled to match the zero-g test environment.

## Compatibility and dependencies

- Godot 4.7.2 stable, standard GDScript build.
- No third-party plugins or addons.
- Project settings identify Godot 4.7 compatibility.

## Tests

`versions/v0.1.1/tests/test_runner.gd` verifies:
- metres/pixels conversion round trips,
- velocity conversion,
- force and impulse scaling,
- torque and inertia scaling,
- 75% suit mass calculation,
- total astronaut mass with suit enabled and disabled,
- cargo test mass set, scene node presence, and zero-gravity configuration.

Expected result: all assertions pass and process exits with code 0.

The test script was authored but **not executed in this environment** because a Godot 4.7.2 executable was not available. It must be run locally.

## Known limitations

- No articulated limbs, joints, IK, hand reaching, grip constraints, torso controller, or leg mechanics yet.
- Astronaut is a single rigid body placeholder.
- Segment mass distribution and inertia tensor approximation are deferred to v0.1.2.
- The force/torque conversion helpers express dimensional scaling assumptions; torque and inertia must be validated against actual Godot 4.7.2 2D rigid-body behavior before being used by joint motors.
- No visual art assets; geometry is placeholder-only.

## Research references

- Godot 4.7.2 maintenance release: https://godotengine.org/article/maintenance-release-godot-4-7-2/
- Godot 2D physics documentation: https://docs.godotengine.org/en/4.7/tutorials/physics/physics_introduction.html
- Godot `RigidBody2D` class reference: https://docs.godotengine.org/en/4.7/classes/class_rigidbody2d.html
- NASA EMU reference mass: https://www.nasa.gov/reference/extravehicular-mobility-unit/
- de Leva, P. (1996), Adjustments to Zatsiorsky-Seluyanov's segment inertia parameters: https://doi.org/10.1007/BF02344327

## Manual setup

1. Extract the ZIP directly into a new, empty project directory.
2. Open `project.godot` with Godot 4.7.2 stable.
3. Run the project.
4. Press F3 to hide/show the debug panel.
5. Toggle the suit mass checkbox and verify the displayed mass changes between 183.75 kg and 75 kg.
6. Run the test script using the PowerShell commands below.

## Next milestone

v0.1.2: build the articulated physical astronaut rig, assign segment masses using anthropometric reference proportions, define segment collision geometry and inertias, and validate joint stability before adding movement controllers.
