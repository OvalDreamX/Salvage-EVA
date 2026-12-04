# SALVAGE-EVA v0.1.7 — Testing Instructions

Run from the project root with Godot 4.7.2 stable. Replace only `$Godot` with the path to your console executable.

## Focused v0.1.7 suite

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path
& $Godot --headless --path $Project --script "res://versions/v0.1.7/tests/test_runner.gd"
if ($LASTEXITCODE -ne 0) { throw "v0.1.7 tests failed: $LASTEXITCODE" }
Write-Host "v0.1.7 tests passed."
```

## Full regression suite

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path
$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd",
    "res://versions/v0.1.3/tests/test_runner.gd",
    "res://versions/v0.1.4/tests/test_runner.gd",
    "res://versions/v0.1.5/tests/test_runner.gd",
    "res://versions/v0.1.6/tests/test_runner.gd",
    "res://versions/v0.1.7/tests/test_runner.gd"
)
foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript
    if ($LASTEXITCODE -ne 0) { throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE" }
}
Write-Host "All SALVAGE-EVA v0.1.1-v0.1.7 test suites passed."
```

## Automated coverage

The v0.1.7 suite checks:

- upper/lower target clamping and inverted-bound normalization;
- clipped-target diagnostics;
- signed restoring error when an actual joint angle is outside either limit;
- PD torque direction points back inward from either side, including when the commanded target is at the opposite boundary;
- bounded-angle error does not wrap across the forbidden side of the interval;
- preserved hip envelope plus mirrored left/right knee and ankle ranges; neutral pose remains inside every range;
- normal 250 px forward IK targets remain unsaturated; a near target that cannot fit the joint envelope is explicitly flagged;
- runtime creation of both leg controllers;
- all six leg joints receive the expected soft ranges;
- over-limit requests are clamped while the unmodified request remains visible in diagnostics;
- the arm joint range remains unchanged by leg configuration.

## Manual acceptance checklist

1. Launch the game and verify the neutral resting pose is unchanged and no leg joint immediately drives against a limit.
2. Hold CTRL and aim forward, backward, left, right and diagonally. Confirm ordinary useful targets remain reachable and that a clipped target is identified as `LIMITED REACH` rather than silently presented as achieved.
3. Aim directly forward at a normal working distance (around 250 px). Confirm neither leg reports `LIMITED REACH`. Then move the aim target very close to the torso; a clipped joint target should be clearly reported as `LIMITED REACH` instead of silently showing the requested cursor position as achieved.
4. Aim toward the edges of the useful reach envelope. Confirm the mirrored knee and ankle ranges are respected and that the hip range remains broad enough for ordinary diagonals.
5. Contact a flat surface and confirm the already-working physical push-off still produces astronaut movement through the articulated leg and collision reaction. Do not treat preview contact as sufficient.
6. Repeat push-off while one hand is gripping a fixed handhold. Confirm no controller conflict, unexpected torso snap or loss of grip.
7. Repeat with the aim inside the head-forward cone so both legs activate. Observe both knees and ankles; check for visible joint flipping or unnatural over-rotation.
8. Release CTRL before contact and confirm the legs retract to neutral/rest without kicking.
9. After push-off, release all supports and confirm momentum persists. Reaching and gripping again should remain functional.
10. Observe torso stabilization with no support, one hand/foot support and multiple support points. It must remain torso-only and must not fight the limb servos.
11. Check F3 muscle force and rest joint resistance at their default values and at low settings. Confirm leg limit behavior remains stable when servo authority is reduced.
12. Run the full regression suite. Report exact output and describe any manual behavior that differs from this list.

## Validation status

The patch author did not have a Godot executable available. None of these engine tests or manual physics checks were run by the patch author. Do not interpret source review or ZIP integrity checks as engine validation.
