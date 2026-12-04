# SALVAGE-EVA

Greenfield 2D top-down zero-gravity EVA salvage prototype.

- Engine target: Godot 4.7.2 stable
- Current release: v0.1.4
- Scale: 100 px = 1 m
- World gravity: 0
- Current milestone: contact-based hand gripping, compliant load transfer and relative mouse control

## Controls

- Hold **LMB** to reach/grip with the left hand.
- Hold **RMB** to reach/grip with the right hand.
- Both hands operate independently and can grip simultaneously.
- A hand grips only after its physical collision contacts a body with a `GrabbableSurface` child. Proximity alone never latches.
- While gripping, mouse capture and a virtual cursor are used. Post-contact mouse displacement is accumulated relative to the grip point at 0.10 sensitivity by default.
- Release the corresponding mouse button to release the grip and return that arm toward rest.
- **Shift + click** force-releases the corresponding hand.
- Mouse capture remains active until the final grip is released. The OS cursor is then restored.
- Press **F3** to show/hide the debug panel. The panel includes mass, per-hand grip diagnostics and a mouse-sensitivity slider.

## Test environment

- Astronaut mass: 75 kg human + 108.75 kg fictional EVA suit = 183.75 kg with the suit enabled.
- Four movable cargo objects: 10, 30, 75 and 150 kg.
- Fixed handhold and a dedicated starter handle within the left arm's 200-degree aiming sector and physical reach.
- All test-scene grabbable surfaces are configured to 100% grip compatibility (no weakening of the baseline 390 N hand limit).

## Current limits

The grip is a force-limited compliant spring-damper anchor, not an infinitely rigid joint. Initial stiffness is 1,800 N/m, damping is 90 N·s/m, grip limit is 390 N per hand and overload grace is 0.08 s. These are starting gameplay values that require runtime tuning.

Torso heading/stabilization and leg probing/push-off have not yet been implemented.

See `versions/v0.1.4/RELEASE.md` for architecture, test coverage, limitations and research references. Run the four release test suites using `versions/v0.1.4/TESTING.md`.
