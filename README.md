# Salvage-EVA — 0.1.4d

Godot 4.7.2 prototype for a physics-driven EVA astronaut, zero-gravity movement, and mouse-controlled hand interaction.

## Run

Open `project.godot` in Godot 4.7.2 and run the main scene.

## Controls

- Hold **Left Mouse** to control the left hand.
- Hold **Right Mouse** to control the right hand.
- Hold both buttons to control both hands with a small separation offset.
- Move the cursor to drive active hand IK targets.
- Slowly approach an object or handhold; the 13 cm proximity sensor captures before the hand's 6.5 cm collision radius reaches physical contact. Fast approaches remain rejected until the hand exits proximity and the pointer moves away at least 24 screen pixels.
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

## 0.1.4d changes

- Restored early hand capture with a 13 cm sensor radius. In 0.1.4c, the sensor was only 7.5 cm, just 1 cm larger than the hand collision radius.
- Inset handhold and starting-panel collision shapes by 3 px per edge, and cargo-box collision shapes by 2.5 px per edge, inside their visible outlines. Room boundary colliders remain unchanged.
- Fixed same-button latch unlocking for both free-space and surface latches.
- Free-space latched hands continue polling for contact after mouse release. On contact, the latch is rebased to the object's grip anchor with zero inherited offset.
- Improved kick feedback to show contact and aim validity.
- Tuned the articulated leg motor to 80–220 N*m, a 0.28–0.50 s extension, and a temporary ±68° hip range. The original hip range is restored after each kick. No direct impulse is added.

## F3 calibration

- Arm motor force, response, and joint stiffness.
- Mouse-to-hand movement ratio (0.02×–0.75×; default 0.10×).
- EVA suit + life-support backpack toggle.

The calibration sliders change runtime tuning only; they do not rewrite source configuration files.

## Tests (PowerShell)

Run from the project root:

```powershell
$godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
& $godot --headless --path . --script "res://tests/test.gd"
if ($LASTEXITCODE -ne 0) {
    throw "Tests failed. Exit code: $LASTEXITCODE"
}
Write-Host "All tests passed."
```

See `docs/versions/0.1.1.md`, `docs/versions/0.1.2.md`, `docs/versions/0.1.3.md`, `docs/versions/0.1.4.md`, `docs/versions/0.1.4b.md`, `docs/versions/0.1.4c.md`, and `docs/versions/0.1.4d.md` for release history and implementation notes.
