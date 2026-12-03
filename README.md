# Salvage-EVA — 0.1.4e

Godot 4.7.2 prototype for a physics-driven EVA astronaut, zero-gravity movement, and mouse-controlled hand interaction.

## Run

Open `project.godot` in Godot 4.7.2 and run the main scene.

## Controls

- Hold **Left Mouse** to control the left hand.
- Hold **Right Mouse** to control the right hand.
- Hold both buttons to control both hands with a small separation offset.
- Move the cursor to drive active hand IK targets.
- Slowly approach an object or handhold; the 13 cm proximity sensor captures before the hand's 6.5 cm collision radius reaches physical contact. A direct physics-space query supplements Area2D overlap events. Fast approaches remain rejected until the hand exits proximity and the pointer moves away at least 24 screen pixels.
- Ordinary physics surfaces are grabbable by default. Add the `ungrabbable` group to exclude an object, or set `grip_strength` metadata from 0.0 to 1.0 to override its default strength.
- After grip, mouse movement becomes relative: move the mouse to pull the hand away from its grip point. This loads the damped spring and transfers force to the grabbed object.
- Settle the mouse for 0.45 seconds to latch the hand in place. A free-space latch can finish its approach after mouse release and becomes a surface latch on contact. Releasing the button preserves the latch; clicking that same button again unlocks it.
- A non-latched temporary grip releases when its mouse button is released. A latched grip can slip if its spring load exceeds the surface's grip threshold.
- **Shift + click** forcibly releases the selected hand and clears its latch.
- **CTRL** charges a kick. Release CTRL only when the preview reads `READY - RELEASE CTRL`; the cursor indicates astronaut travel direction, away from the contacted surface.
- **F3** opens/closes the physics calibration panel and debug overlays; its EVA equipment checkbox toggles the suit and backpack.

## Physics units

The project uses an explicit SI adapter:

- 100 Godot 2D pixels = 1 metre.
- `RigidBody2D.mass` values are kilograms.
- Forces are configured in newtons and converted at the physics API boundary.
- Torques are configured in newton-metres and converted at the physics API boundary.
- Linear velocity is displayed in metres per second.
- Moment of inertia is cached and exposed internally in kg*m^2.

## 0.1.4e changes

- Replaced cursor-height-dependent elbow bend selection with a continuity-based solver that follows the nearest previous elbow solution; shifted the neutral arm chain slightly outward/down while preserving segment lengths to improve helmet clearance on overhead reaches.
- Removed both physical elbow angular stops. Each elbow hinge can rotate through a full 360 degrees; the IK solver uses only a 1–179 degree numerical margin around the straight/folded kinematic singularities.
- Fixed both forearm visuals; they now participate in the arm draw pass before the torso/helmet, preserving natural occlusion while hand markers remain on top.
- Repositioned the resting legs while preserving thigh/shank lengths and keeping both hip and ankle angles inside their limits.
- Replaced overlap-cache-only hand polling with a direct physics-space shape query fallback for held and free-space-latched hands.
- Preserved the 14-body articulated skeleton, 13 joints, and 75 kg human mass model. The 0.1.4d grip/latch state machine, torso control, and kick behaviour remain otherwise unchanged.

## F3 calibration

- Arm motor force, response, and joint stiffness.
- Mouse-to-hand movement ratio (0.02×–0.75×; default 0.10×).
- EVA suit + life-support backpack toggle.

The calibration sliders change runtime tuning only; they do not rewrite source configuration files.

## Tests (PowerShell)

Run both the existing regression suite and the new anatomy-specific suite from the project root:

```powershell
$godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --path . --script "res://tests/test.gd"
if ($LASTEXITCODE -ne 0) {
    throw "Existing regression suite failed. Exit code: $LASTEXITCODE"
}
& $godot --headless --path . --script "res://tests/test_014e.gd"
if ($LASTEXITCODE -ne 0) {
    throw "0.1.4e anatomy tests failed. Exit code: $LASTEXITCODE"
}
Write-Host "All tests passed."
```

See `docs/versions/0.1.1.md`, `docs/versions/0.1.2.md`, `docs/versions/0.1.3.md`, `docs/versions/0.1.4.md`, `docs/versions/0.1.4b.md`, `docs/versions/0.1.4c.md`, `docs/versions/0.1.4d.md`, and `docs/versions/0.1.4e.md` for release history and implementation notes.
