# v0.1.1 Test Instructions

Run from the project root in PowerShell:

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

& $Godot --headless --path $Project --script "res://versions/v0.1.1/tests/test_runner.gd"

if ($LASTEXITCODE -ne 0) {
    throw "SALVAGE-EVA v0.1.1 tests failed. Exit code: $LASTEXITCODE"
}

Write-Host "All SALVAGE-EVA v0.1.1 tests passed."
```

Replace only the `$Godot` path with the location of your Godot 4.7.2 console executable.
