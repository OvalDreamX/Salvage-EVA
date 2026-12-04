# SALVAGE-EVA v0.1.4 — Test Instructions

Run from the project root in PowerShell. Replace only `$Godot` with the path to your Godot 4.7.2 console executable.

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd",
    "res://versions/v0.1.3/tests/test_runner.gd",
    "res://versions/v0.1.4/tests/test_runner.gd"
)

foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript

    if ($LASTEXITCODE -ne 0) {
        throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE"
    }
}

Write-Host "All SALVAGE-EVA v0.1.1-v0.1.4 tests passed."
```

## v0.1.4 automated test coverage

- SI spring/damper force calculation.
- Independent spring and damping vector contributions.
- Grip force cap at the 390 N reference, with no amplification below the cap.
- Overload grace timer accumulation and reset when demand returns below the limit.
- Captured mouse delta conversion through viewport stretch and canvas transforms.
- Actual hand contact collection through `PhysicsDirectBodyState2D` against a test `StaticBody2D`; the test samples each physics frame and retains the first observed contact because the recorder intentionally exposes only the latest physics-step snapshot.
- End-to-end grip acquisition from a recorded real contact with a grabbable surface, correct target identity, arm target notification, zeroed contact reference, post-contact displacement accumulation, desired distal-point movement and normal release.
- Rig construction and controller counts.
- Starter handle presence, 100% grabbability, maximum reach and 200-degree aiming-sector inclusion.
- Both hand contact monitors and proximity sensors.
- Cargo, fixed handhold and starter handle grabbability settings.
- Hand state transitions, forced-release block and no acquisition from input alone.
- Relative mouse sensitivity initialization and runtime setter.

## Manual physics acceptance

Automated tests cannot prove the complete interaction behaves well under the engine's joint solver. Perform these in the main test scene:

1. **Starter handle:** hold LMB, reach the green/cyan handle near the astronaut's upper-left side, and confirm `GRIPPED` appears only after real contact.
2. **Relative reference:** after contact, make no mouse movement and confirm the accumulated displacement remains zero. Then move the mouse 100 px; at sensitivity 0.10 the desired hand target should move approximately 10 world pixels, subject to viewport transform.
3. **Force transfer:** pull against the fixed handhold. The astronaut should move opposite the desired hand displacement. Release and confirm the generated momentum persists.
4. **Cargo reciprocity:** grip a movable cargo object and pull. The cargo and astronaut should both react. The 10 kg object should accelerate more than the 150 kg object under comparable net force.
5. **Grip limit:** at 100% grabbability, force demand should cap at 390 N. A sustained demand above 390 N should release at approximately 0.08 seconds. A shorter force spike should not release.
6. **Forced release:** Shift-click while gripping. The grip should release immediately and that hand should not reacquire until the mouse button is released and pressed again.
7. **Independent hands:** grip with one hand, then use the other. Both hands should retain independent targets, anchors, forces and state machines.
8. **Cursor lifecycle:** OS cursor hidden during any grip; virtual cursor visible; after the final grip releases, OS cursor visible and restored near the virtual cursor. Releasing one of two grips must not restore it early.
9. **Input scale:** repeat relative movement at the default 1280×720 window and after resizing. The sensitivity should remain consistent because `screen_relative` is transformed into world coordinates.
10. **Debug view:** inspect candidate/contact counts, anchors, desired hand target, required/applied force, grip limit, overload timer, cursor capture and mouse sensitivity.

## Execution status for this build

The v0.1.1–v0.1.4 GDScript test runners are included. They were **not executed in this environment**, because no Godot 4.7.2 executable is available. Do not treat the successful source/path/archive checks as engine test results. Run the PowerShell block above locally and report any errors before the next release.


## Test-harness correction (2026-12-04)

The first local run reported one failure: `Hand contact recorder receives a real rigid-body contact`. The same run passed end-to-end physical grip acquisition, target identity and all subsequent grip checks. Inspection showed that the test waited eight physics frames and inspected only the final contact snapshot. `HandContactBody` intentionally replaces its contact array on each `_integrate_forces()` call, so a brief collision can be correctly consumed for grip acquisition and then disappear from the latest snapshot after the solver separates the bodies.

The test now samples each physics frame, latches the first observed non-empty contact record, and waits for grip acquisition. Runtime contact collection and grip behavior are unchanged. This corrects the test's temporal assumption rather than masking a runtime failure.
