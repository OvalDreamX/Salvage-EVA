# Salvage-EVA — 0.1.4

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
- **F3** opens/closes the physics calibration panel and debug overlays.

## Physics units

The project uses an explicit SI adapter:

- 100 Godot 2D pixels = 1 metre.
- `RigidBody2D.mass` values are kilograms.
- Forces are configured in newtons and converted at the physics API boundary.
- Torques are configured in newton-metres and converted at the physics API boundary.
- Linear velocity is displayed in metres per second.
- Moment of inertia is cached and exposed internally in kg*m^2.

The Godot engine still stores 2D positions in pixels and its calculated rigid-body inertia in pixel-based units. New astronaut, room, handhold, and cargo dimensions/positions are authored in metres and converted through `scripts/physics/physics_units.gd`. Use the adapter rather than applying SI values directly to physics APIs.

## F3 calibration

- Arm motor force multiplier.
- Arm tracking response frequency.
- Joint stiffness multiplier.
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

See `docs/versions/0.1.1.md`, `docs/versions/0.1.2.md`, `docs/versions/0.1.3.md`, and `docs/versions/0.1.4.md` for release history and implementation notes.
