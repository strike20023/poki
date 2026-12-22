# iPad floating-window regression checks

This work is scoped to the in-process automation path on iPadOS. It does not change the iPhone Duo pane geometry.

## Reproduce the checks

Use a dedicated booted iPad simulator with Windowed Apps enabled (Settings > Multitasking & Gestures). Do not use a personal device or a simulator containing personal data.

```sh
POKI_CHECK_OUT=/tmp/poki-window-mock native/ios-app/scripts/inprocess-sim/ipad-window-shot.sh "$IPAD_UDID"
POKI_CHECK_OUT=/tmp/poki-window-live native/ios-app/scripts/inprocess-sim/ipad-window-live.sh "$IPAD_UDID" prepare
```

Open the four installed fixture apps (alpha, bravo, charlie, delta). Resize and move them so all four are visible and overlapping. Open and resize the InProcessCheck probe as another small window, rather than leaving it full-screen. Then:

```sh
POKI_CHECK_OUT=/tmp/poki-window-live native/ios-app/scripts/inprocess-sim/ipad-window-live.sh "$IPAD_UDID" run
native/ios-app/scripts/inprocess-sim/duo-panel-shot.sh "$DUO_UDID"
```

The live probe activates each target, reads its accessibility tree, crops the actual iPadOS screenshot, verifies the point hit and presses its fixture button, then checks the button label changed. The four labelled crops and JSON are saved to the output directory. The deterministic harness additionally simulates stale geometry, a foreign covering window, and replacement by a different scene with the same PID, rectangle and window identifier.

The fixture buttons are one-shot; terminate/reopen the disposable fixtures before repeating the live check.

## Geometry and safety boundaries

On the tested iOS 27.2 iPad simulator, the accessibility app and duplicate Window roots report the scene-local rectangle (origin 0,0), not its screen position. The unscoped XCAXClient hit test raises an exception on iOS. The scoped hit test against the system application returns the actual PID at a display point. The resolver measures the visible extent and checks it against the reported scene dimensions; on the tested floating windows, the system title bar is 32 points and omitted from PID hits. Other extent mismatches are refused instead of using guessed coordinates.

Window crops are of the composited screen, not window backing stores. Obscured pixels cannot be restored, and the rectangular crop can contain a small amount of background in rounded corners. Known foreign overlaps and stale observations are refused; the focused/activated target should be raised before capture. Scene-content fingerprints supplement the process and bounds but are not a system-provided permanent scene identifier. Identical content with no unique AX identity remains an ambiguity. The same-process replacement is covered by the deterministic harness; separate scenes of one app have not been verified on a physical iPad.

The implementation uses existing developer automation authorization; it does not unlock or bypass the device's lock screen.
