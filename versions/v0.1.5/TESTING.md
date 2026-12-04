# SALVAGE-EVA v0.1.5 — Test Instructions

Run from the project root in PowerShell. Replace only `$Godot` with the path to your Godot 4.7.2 console executable.

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd",
    "res://versions/v0.1.3/tests/test_runner.gd",
    "res://versions/v0.1.4/tests/test_runner.gd",
    "res://versions/v0.1.5/tests/test_runner.gd"
)

foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript

    if ($LASTEXITCODE -ne 0) {
        throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE"
    }
}

Write-Host "All SALVAGE-EVA v0.1.1-v0.1.5 tests passed."
```

## v0.1.5 automated coverage

- Q/E heading direction, simultaneous cancellation, rotation rate and angle wrapping.
- PD torque sign, angular damping, maximum torque clamp, strength scaling and disabled-strength behavior.
- Support-strength interpolation for free-floating, one-point and two-or-more-point support.
- Foot contact dwell accumulation, exact 0.05-second qualification, and immediate timer reset after contact loss.
- External-contact filtering so astronaut segments do not brace one another.
- Actual external rigid-body collision reporting through `get_colliding_bodies()` with contact monitoring enabled.
- Support-point composition for hand grips and braced feet.
- Newton-metre to engine torque conversion through the existing `PhysicsUnits` layer.
- Runtime rig assembly, initial head-facing heading capture, indicator/input/debug-panel presence, Q/E target movement, applied torso torque and stabilization disable behavior.

## Manual acceptance

1. Confirm the heading notch is initially aligned from torso center toward the head.
2. Hold Q and confirm counterclockwise notch motion at 120 degrees per second. Hold E and confirm clockwise motion.
3. Hold Q and E together; the desired notch should stop moving.
4. Allow the astronaut to rotate away from the notch. The torso should turn back toward the desired heading through physical torque, not snap or direct rotation assignment.
5. Verify free-floating stabilization is weak but present.
6. Grip with one hand. Stabilization should become stronger. Grip with both hands; it should become stronger again.
7. Maintain one foot against an external object. After 0.05 seconds the F3 diagnostics should report it braced. A brief collision should not qualify.
8. Verify a foot touching another astronaut segment never counts as external support.
9. Disable stabilization while the astronaut has angular velocity. Applied corrective torque must become zero; angular velocity must not be reset.
10. Re-enable stabilization and tune the sliders. Overall, free-floating and braced strength should change independently.
11. Apply strong external torque through a hand interaction. The torso must remain physically responsive and must not become orientation-locked.
12. Confirm existing arm reaching, gripping, relative mouse movement, release, cursor lifecycle and cargo reaction remain functional.

## Execution status

The release author did not have a Godot 4.7.2 executable available. These tests are included but were not run in the build environment. Do not interpret archive/source checks as engine validation. Report the exact output of all test runners and any manual behavior that differs from the acceptance criteria.
