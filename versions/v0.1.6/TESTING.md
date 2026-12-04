# SALVAGE-EVA v0.1.6 — Test Instructions

Run from the project root in PowerShell with Godot 4.7.2 stable. Replace only `$Godot` with the path to your console executable.

```powershell
$Godot = "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
$Project = (Get-Location).Path

$TestScripts = @(
    "res://versions/v0.1.1/tests/test_runner.gd",
    "res://versions/v0.1.2/tests/test_runner.gd",
    "res://versions/v0.1.3/tests/test_runner.gd",
    "res://versions/v0.1.4/tests/test_runner.gd",
    "res://versions/v0.1.5/tests/test_runner.gd",
    "res://versions/v0.1.6/tests/test_runner.gd"
)

foreach ($TestScript in $TestScripts) {
    Write-Host "Running $TestScript"
    & $Godot --headless --path $Project --script $TestScript

    if ($LASTEXITCODE -ne 0) {
        throw "SALVAGE-EVA test failed: $TestScript. Exit code: $LASTEXITCODE"
    }
}

Write-Host "All SALVAGE-EVA v0.1.1-v0.1.6 test suites passed."
```

## Automated coverage in v0.1.6

- Active motor output and torque capacity scale with Muscle force.
- Rest motor output and capacity scale only with Rest joint resistance.
- Zero active muscle force and zero passive resistance each remove the appropriate torque.
- Head-forward targets and targets within ±15° activate both legs.
- Targets outside the cone choose one leg using the lower reach-cost estimate.
- Zero-length cursor aim resolves safely to both legs.
- Contact normals aligned up to the configured 65° tolerance are accepted; clearly sideways 70° contact is rejected.
- Zero normals cannot qualify as ready.
- Push target is placed through the contacted surface, opposite the reaction direction.
- Free-floating stabilization default is 0.02×.
- Foot `_integrate_forces` recorder observes an actual external rigid-body contact and records collider, world point, normal and impulse.
- Runtime creates two leg controllers without changing the 14-body / 13-joint rig.
- Both foot bodies expose physics contact snapshots.
- Arm reach toggles shoulder motor ACTIVE/REST mode.
- Leg activation enters ALIGN/PROBE, and releasing before readiness starts RETRACT and returns motors to REST.
- F3 panel has nine sliders, no CheckBox controls, and starts hidden.
- Existing v0.1.5 regression runner has one expected-default update: free-floating stabilization now starts at 0.02×. Its parameterized 0.25 interpolation calculations remain unchanged.

## Manual acceptance checklist

1. Open the test environment and press F3. Confirm there is one panel, containing only sliders and labels. Verify there are no checkboxes, diagnostics paragraphs or second sidecar panel.
2. Confirm Muscle force and Rest joint resistance both start at 1.00×. Set Muscle force to 0×: arms and legs should lose active articulation authority, while relaxed joints still hold their resting pose if Rest joint resistance is nonzero. Restore Muscle force to 1×.
3. Set Rest joint resistance to 0× while not reaching: passive joint pose holding should disappear. Start a hand reach: active muscle control should still operate. Restore Rest joint resistance to 1×.
4. Press CTRL while aiming away from the head-forward cone. Only one leg should align/probe; the selected leg should be the one with the more favorable current reach.
5. Aim within ±15° of the head-forward axis. Both legs should activate, with their targets slightly separated laterally and without crossing or visually swapping sides.
6. Move the cursor while CTRL remains held. Leg articulation should continue tracking; the hand LMB/RMB controls must remain independently usable.
7. Keep CTRL held without touching a surface. The leg should remain in ALIGN/PROBE, never report KICK_READY and never create movement by itself.
8. Touch a broad, roughly forward-facing fixed surface. The preview should show KICK_READY briefly, then PUSH_OFF. The leg should load the surface through its joints and the astronaut should receive the physical reaction.
9. Release CTRL before any valid contact. The leg should cancel and retract to the natural bent resting pose.
10. Make a deliberately awkward corner/edge contact. Slightly oblique contacts should remain usable; clearly sideways contacts should show CONTACT BUT POOR ALIGNMENT and should not push off. Continue moving the aim while holding CTRL until alignment becomes valid.
11. After a valid contact, release CTRL immediately. The push-off should still complete and the leg should retract automatically.
12. Verify no visible teleport, transform snap, velocity assignment or scripted impulse occurs during probing, push-off or retraction.
13. Grip with a hand (captured mouse), then hold CTRL. Leg aiming should follow the same visible virtual cursor even though the OS cursor is captured.
14. Verify self-collision remains disabled and leg visuals do not interpenetrate in a way that swaps apparent left/right limb order.
15. Rerun all six test scripts. Report the exact output and any manual behavior that differs from the checklist.

## v0.1.6a hotfix verification

The hotfix explicitly includes `scripts/astronaut/two_bone_ik.gd`, required by `leg_controller.gd`, and `choose_leg_sides()` now returns an explicitly typed `Array[String]` for every branch. Confirm that the startup preload parse error is gone, both leg controllers instantiate, and the outside-cone selection checks execute without a typed-array assignment error.

## Validation status

The patch author did not have a Godot executable available. None of these automated suites or live physics checks have been run by the patch author. Do not interpret source review or ZIP integrity checks as engine validation.
