# SALVAGE-EVA v0.1.2 Test Instructions

Run from the project root in PowerShell. The first script is the previous-milestone regression suite, adapted to the articulated scene; the second tests the v0.1.2 rig.

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd"
)

foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript

    if ($LASTEXITCODE -ne 0) {
        throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE"
    }
}

Write-Host "All SALVAGE-EVA v0.1.1 and v0.1.2 tests passed."
```

Replace only `$Godot` with the path to your Godot 4.7.2 stable console executable. Run the commands with the project root as the current PowerShell directory.

The test runners validate unit conversions, mass allocation, suit toggle behavior, rig topology, collision filtering, angular-servo configuration, neutral-pose stability over 120 physics frames, and the test environment's cargo/handhold configuration. They do not test player movement, hand contact, grip mechanics, IK, or leg push-off; those systems are not part of v0.1.2.
