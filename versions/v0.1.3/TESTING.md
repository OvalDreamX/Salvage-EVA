# SALVAGE-EVA v0.1.3 — Test Instructions

Run from the project root in PowerShell. Replace only `$Godot` with the path to your Godot 4.7.2 console executable.

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd",
    "res://versions/v0.1.3/tests/test_runner.gd"
)

foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript

    if ($LASTEXITCODE -ne 0) {
        throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE"
    }
}

Write-Host "All SALVAGE-EVA v0.1.1-v0.1.3 tests passed."
```

## Automated test coverage

- v0.1.1: SI/pixel unit conversions, mass baseline and cargo mass cases.
- v0.1.2: articulated rig construction, 14 segments, 13 joints, mass/inertia setup and neutral physical stability checks.
- v0.1.3: analytical two-bone IK, link lengths, reach limits, both 200-degree sweeps, elbow continuity, helmet clearance, head-target projection, independent LMB/RMB controls, simultaneous operation, release, servo references, visual layering and test-scene integration.

The v0.1.3 test suite uses 201 angular samples for each arm at both 60 px and 74.5 px radius. It requires a continuous elbow solution, at least 0.25 px visual head clearance, no wrist correction greater than 60 degrees and bounded grip error.

**Execution status for this package:** tests are included but were not executed through Godot here. A Godot 4.7.2 executable and GDScript parser were unavailable in the build environment. Numerical solver sweeps were independently checked in Python and documented in `RELEASE.md`; those checks do not validate the GDScript parser or Godot physics engine.

## Manual playtest

1. Run the main scene.
2. Hold LMB and sweep from above the helmet, around the left side, through lateral reach and down beside the torso.
3. Repeat with RMB on the right side.
4. Hold both buttons and move the cursor to independent positions.
5. Release one button while keeping the other held. Only the released arm should return to neutral.
6. Aim beyond the maximum reach and outside the arm's angular sector. The desired endpoint should remain bounded rather than stretching the limb.
7. Aim close to and directly over the helmet. The arm should take the wrist-adjusted route or visibly project the target outside the helmet envelope.
8. Test near-maximum reach and note any grip-point tracking error.
9. Enable rig diagnostics from F3. Inspect actual versus desired elbows, wrists and grip points, wrist adjustment, head clearance, joint angles, servo torque and angular velocity.
10. Test with arm paths passing near the torso and environmental obstacles. Note physical obstruction, unnatural folding, oscillation or sustained torque saturation.

Automated geometry tests do not replace visual/physics acceptance. In particular, they do not prove that the physical motors can track every desired pose under the full 183.75 kg astronaut mass.
