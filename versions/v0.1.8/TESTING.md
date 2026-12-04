# SALVAGE-EVA v0.1.8 — Testing Instructions

Run from the project root using Godot 4.7.2 stable. Replace `$Godot` with the path to your console executable.

## Focused test

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path
& $Godot --headless --path $Project --script "res://versions/v0.1.8/tests/test_runner.gd"
if ($LASTEXITCODE -ne 0) { throw "v0.1.8 tests failed: $LASTEXITCODE" }
Write-Host "v0.1.8 tests passed."
```

## Full regression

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
    "res://versions/v0.1.7/tests/test_runner.gd",
    "res://versions/v0.1.8/tests/test_runner.gd"
)
foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript
    if ($LASTEXITCODE -ne 0) { throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE" }
}
Write-Host "All SALVAGE-EVA v0.1.1-v0.1.8 test suites passed."
```

## Automated coverage

- Opposite-direction target reflection about each hip pivot.
- Deterministic fallback when mouse and hip coincide.
- Narrowed mirrored neutral thigh angles.
- Hip, knee and ankle soft-range configuration and neutral-reference rebasing.
- Target clamping and bounded-angle restoring behavior from v0.1.7.
- Forward mouse aim produces a foot target behind the hip and a valid IK solve.
- Deliberately near/over-constrained targets remain reported as limited.
- Arm target-filter response at 60 Hz and 120 Hz, including disabled-filter behavior.
- Existing arm range and concurrent arm/leg controller regression.

## Manual acceptance checklist

1. Launch gameplay and confirm both legs settle into a narrower rest pose, approximately 17° outward per thigh, without a violent snap or joint chatter.
2. Hold CTRL with the mouse in front of the astronaut. Confirm the feet point away from the cursor, with the hip between the foot target and mouse.
3. Move the mouse around all four cardinal directions and diagonals. Verify the foot target remains on the opposite ray through the relevant hip.
4. Aim forward so both legs activate. Confirm each leg's target line uses its own hip and that the feet do not diverge due to an artificial lateral offset.
5. Aim sideways and toward the head. Confirm the legs cannot splay close to 90° or fold toward the head; note any useful reach that is now clipped.
6. Test contact, push-off and retraction on a fixed surface. Confirm physical push-off still works without a scripted impulse.
7. Test push-off while one hand grips a fixed handhold. Confirm grip retention, torso response and leg retraction.
8. Reach slowly and rapidly with suit mass enabled. Observe hand jitter and whether the raw/filtered target diagnostic remains bounded.
9. Repeat the same reach and grip sequence with suit mass disabled. Compare hand jitter, joint motion and grip stability. Do not change servo gains during this comparison.
10. If jitter persists, capture the arm controller debug state plus shoulder/elbow/wrist servo debug states and grip controller debug state while stationary and while moving the cursor. Identify whether the oscillation is in the cursor target, IK target, joint servos or grip spring-damper before changing gains.
11. Run the full regression suite and report exact output plus any manual deviations.

## Validation status

The patch author did not have a Godot executable available. No engine tests or gameplay checks were run here.
