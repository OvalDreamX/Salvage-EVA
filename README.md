# Zero-G Salvage Prototype — 0.1.2

A small Godot 4.7.2 prototype for testing an articulated soft-active astronaut, zero-gravity movement, and mouse-driven hand interaction. The articulated rig uses physics-computed inertia, angularly limited joints, and damped posture motors.

## Run

Open this folder as a Godot project and run `scenes/main.tscn` (or press F6 while the main scene is open).

## Controls

- Hold **Left Mouse** to control the left hand.
- Hold **Right Mouse** to control the right hand.
- Hold both buttons to control both hands with a small separation offset.
- Move the cursor to drive the active hand IK target.
- Touch a tagged surface while holding a hand button to establish a grip.
- Move the cursor to pull or push through the articulated arm.
- Release the mouse button to release the grip.
- **Shift + click** releases the selected hand immediately.
- **F3** or the HUD button toggles physics target visualization.

The HUD panel is a normal GUI control. Mouse events over it are handled by the UI and do not activate a hand.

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

Use forward slashes in Godot `res://` resource paths, including when invoking the script from PowerShell.

See `docs/versions/0.1.1.md` and `docs/versions/0.1.2.md` for release history, implementation notes, tests, and known limitations.
