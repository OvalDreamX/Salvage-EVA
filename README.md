# Salvage-EVA — 0.1.4c

Godot 4.7.2 prototype for a physics-driven EVA astronaut, zero-gravity movement, and mouse-controlled hand interaction.

## Run

Open `project.godot` in Godot 4.7.2 and run the main scene.

## Controls

- Hold **Left Mouse** to control the left hand.
- Hold **Right Mouse** to control the right hand.
- Hold both buttons to control both hands with a small separation offset.
- Move the cursor to drive active hand IK targets.
- Slowly approach a physical surface while holding a hand button; the hand's proximity sensor attempts an automatic grip before the collision capsule reaches the surface. A fast approach is rejected until the hand exits proximity and the pointer moves away at least 24 screen pixels.
- Ordinary physics surfaces are grabbable by default. Add the `ungrabbable` group to exclude an object, or set `grip_strength` metadata from 0.0 to 1.0 to override its default strength.
- After contact, mouse movement becomes relative: move the mouse to pull the hand away from its grip point. This loads the damped spring and transfers force to the grabbed object.
- Settle the mouse for 0.45 seconds to latch the hand in place. The hand can latch in free space or while gripping. A latched free-space hand can finish its approach and capture a surface after mouse release. Releasing the button leaves a latched hand holding its last target; clicking that same button again unlocks it.
- A non-latched temporary grip releases when its mouse button is released. A latched grip can slip if its spring load exceeds the surface's grip threshold.
- **Shift + click** forcibly releases the selected hand and clears its latch.
- **CTRL** charges a kick. Release CTRL to kick only if a foot is braced against a surface and the cursor direction is aligned with that contact.
- **F3** opens/closes the physics calibration panel and debug overlays; its EVA equipment checkbox toggles the suit and backpack.

## Physics units

The project uses an explicit SI adapter:

- 100 Godot 2D pixels = 1 metre.
- `RigidBody2D.mass` values are kilograms.
- Forces are configured in newtons and converted at the physics API boundary.
- Torques are configured in newton-metres and converted at the physics API boundary.
- Linear velocity is displayed in metres per second.
- Moment of inertia is cached and exposed internally in kg*m^2.

## 0.1.4b changes

- Corrected the per-limb de Leva masses. Each listed limb fraction is applied in full to each side; the bilateral total now sums to 75 kg.
- Removed astronaut self-collision from every anatomical body while retaining collision with the environment.
- Replaced the separate suit/backpack rigid bodies and PinJoint2D links with two collision shapes attached to the torso body.
- Added suit/backpack mass to the torso and calculated a combined centre of mass and moment of inertia using the parallel-axis theorem.
- Placed the backpack toward the neck/upper-torso end of the body-local view, matching the stated chest-down camera orientation.
- Folded the neutral arm pose closer to the torso and crossed the ankles slightly.
- Changed leg rendering to draw the complete left leg first and the complete right leg second, including feet.
- Changed kicks to use a charge-dependent 45–135 N*m motor, a longer extension window, a hip target clamped to the hip's angular limits, and a straight-knee target. Physical segment lengths are no longer visually stretched.

## F3 calibration

- Arm motor force, response, and joint stiffness.
- Mouse-to-hand movement ratio (0.02×–0.75×; default 0.10×). At 0.10×, 100 screen pixels of mouse travel move the hand target approximately 10 cm, after camera-transform conversion. Mouse movement is accumulated in a 0.10-second window (0.50 screen-pixel threshold) when checking the 0.45-second stationary latch.
- EVA suit + life-support backpack toggle.

The calibration sliders change runtime tuning only; they do not rewrite source configuration files.

## 0.1.4c changes

- Replaced the two competing arm target/rest motor commands with one damped IK target per joint. Arm effort increases with hand-to-target distance; resting arms return more slowly and yield more readily to external pushes.
- Ordinary physical surfaces now default to 0.35 grip strength. `grip_strength` metadata overrides the default, while the `ungrabbable` group explicitly opts an object out.
- A near-contact hand proximity sensor (7.5 cm radius against the 6.5 cm collision radius) attempts capture roughly 1 cm before physical contact. Fast approaches are rejected until the hand leaves proximity and the pointer deliberately moves away.
- A successful grip creates a damped spring attachment with a 0.92 damping ratio and 2,200 N/m stiffness. The grip-load estimate uses the spring stiffness and effective hand/target mass to derive its damping coefficient, including target-point angular velocity. The hand's world collision is suppressed while attached, allowing the spring to transmit pull forces without hand/surface collision impulses fighting it.
- Reaching uses absolute cursor coordinates; after grip, captured mouse deltas move the hand target relative to its original contact anchor. The F3 slider calibrates the mouse-to-hand ratio.
- 0.45 seconds of sufficiently stationary input latches the hand. The hand can latch in free space or while gripping; mouse release preserves a latch, and the next corresponding press unlocks it.
- Gripped hands render green; a lock ring indicates latching. Free-space latches use an amber ring.
- Kick direction now uses a raycast-derived surface normal rather than the contacted body's centre as a direction proxy.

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

See `docs/versions/0.1.1.md`, `docs/versions/0.1.2.md`, `docs/versions/0.1.3.md`, `docs/versions/0.1.4.md`, and `docs/versions/0.1.4b.md`, and `docs/versions/0.1.4c.md` for release history and implementation notes.
