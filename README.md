# Salvage-EVA — 0.1.4b

Godot 4.7.2 prototype for a physics-driven EVA astronaut, zero-gravity movement, and mouse-controlled hand interaction.

## Run

Open `project.godot` in Godot 4.7.2 and run the main scene.

## Controls

- Hold **Left Mouse** to control the left hand.
- Hold **Right Mouse** to control the right hand.
- Hold both buttons to control both hands with a small separation offset.
- Move the cursor to drive active hand IK targets.
- Touch a tagged surface while holding a hand button to establish a grip.
- Release the mouse button to release the grip.
- **Shift + click** releases the selected hand immediately.
- **CTRL** charges a kick. Release CTRL to kick only if a foot is braced against a surface and the cursor direction is aligned with that contact.
- **F3** opens/closes the physics calibration panel and debug overlays; its EVA equipment checkbox toggles the suit and backpack.

## Physics units

The project uses an explicit SI adapter:

- 100 Godot 2D pixels = 1 metre.
- `RigidBody2D.mass` values are kilograms.
- Forces are configured in newtons and converted at the physics API boundary.
- Torques are configured in newton-metres and converted at the physics API boundary.
- Linear velocity is displayed in metres per second.
- Moment of inertia is cached and exposed internally in kg*m^2.

## 0.1.4b changes

- Corrected the per-limb de Leva masses. Each listed limb fraction is applied in full to each side; the bilateral total now sums to 75 kg.
- Removed astronaut self-collision from every anatomical body while retaining collision with the environment.
- Replaced the separate suit/backpack rigid bodies and PinJoint2D links with two collision shapes attached to the torso body.
- Added suit/backpack mass to the torso and calculated a combined centre of mass and moment of inertia using the parallel-axis theorem.
- Placed the backpack toward the neck/upper-torso end of the body-local view, matching the stated chest-down camera orientation.
- Folded the neutral arm pose closer to the torso and crossed the ankles slightly.
- Changed leg rendering to draw the complete left leg first and the complete right leg second, including feet.
- Changed kicks to use a charge-dependent 45–135 N*m motor, a longer extension window, a hip target clamped to the hip's angular limits, and a straight-knee target. Physical segment lengths are no longer visually stretched.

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

See `docs/versions/0.1.1.md`, `docs/versions/0.1.2.md`, `docs/versions/0.1.3.md`, `docs/versions/0.1.4.md`, and `docs/versions/0.1.4b.md` for release history and implementation notes.
