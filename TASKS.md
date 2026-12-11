# Magi — Tasks & Audit Notes

## Current status

- [x] Make regular one-finger tap and left/right touch-zone click mutually exclusive. The selected mode disables the other; legacy conflicting preferences are normalized on launch.
- [x] Include left/right touch-zone mode in the menu-bar tap-to-click group state.
- [x] Add generated gesture/settings stress scenarios with CPU, throughput, and memory measurements.
- [ ] Review and commit the current working-tree changes. Battery support, English localization, and the gesture-setting changes are still local.
- [ ] Ignore generated profiling artifacts such as `default.profraw`.

## P1 — Input reliability

- [ ] **Scope gesture sessions to a device.** Include a device identifier in recognizer state so frames from multiple eligible devices cannot be combined.
  - Acceptance: interleaved frames from two devices never create a gesture; only the configured device can trigger actions.
- [ ] **Clear state on disconnect.** Reset active contacts and visualizer state when the active device is removed or replaced.
  - Acceptance: unplugging during a touch clears the visualizer and cannot leave stale contacts eligible for click remapping.
- [ ] **Expose runtime readiness and failures.** Report Accessibility permission, event-tap startup, and multitouch-framework availability separately in Settings.
  - Acceptance: the UI distinguishes “permission missing,” “event tap unavailable,” “multitouch unavailable,” and “no compatible device.”
- [ ] **Guard the private multitouch ABI.** Validate required framework symbols and the `MTTouch` layout at runtime; fail closed instead of decoding incompatible frames.
  - Acceptance: missing symbols or an unexpected layout produce a clear diagnostic without reading touch data.

## P2 — Tests and maintainability

- [ ] **Add battery-service tests.** Introduce a test seam for HID registry values and cover matching products, missing values, invalid percentages, and refresh after reconnect.
- [ ] **Stabilize memory benchmarks.** Investigate the prior lifecycle-churn result (4.67 MB against a 4 MB ceiling, with no surviving engines); reduce measurement noise and keep leak checks deterministic.
- [ ] **Add macOS CI.** Build the app and run deterministic gesture/unit tests on a macOS runner. Keep hardware-dependent checks separate.
- [ ] **Add an interaction matrix.** Cover single-/multi-finger taps, physical clicks, swipes, pinches, mode conflicts, and trackpad testing, including disabled-feature cases.

## P2 — Release readiness

- [ ] **Write user documentation.** Expand the README with installation, Accessibility setup, supported gestures, battery reporting, troubleshooting, and reset behavior.
- [ ] **Document compatibility and distribution.** Record tested macOS versions/devices and decide whether to distribute through notarized direct downloads or another channel, given the private framework dependencies.
- [ ] **Add a hardware smoke-test checklist.** Verify Magic Mouse connection, battery status, gestures, sleep/wake, reconnect, and permission changes on supported macOS versions.

## Audit notes

- Gesture recognition currently distinguishes most simultaneous features by contact count, movement direction, tap-versus-press, and pinch-versus-swipe geometry; these settings should remain independently selectable unless new evidence shows an actual overlap.
- The recognizer currently keeps one shared state while processing frames from every eligible device. Trackpad testing makes multiple eligible devices possible.
- Device-change callbacks update the connected-device list, but do not currently guarantee that active touch/visualizer state is cleared on removal.
- `MultitouchSupport.framework` and Dock notifications are private macOS APIs; behavior may change across OS releases and needs explicit compatibility handling.
- `default.profraw` is currently untracked in the working tree.
