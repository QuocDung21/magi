# Magi — Tasks & Audit Notes

## Completed

- [x] Mutually exclusive 1-finger tap vs left/right touch-zone click modes, normalized on launch.
- [x] Device-scoped gesture sessions and safe disconnect cleanup (clears active contacts, visualizer, and releases active two-finger left drag).
- [x] Runtime fail-closed `MTTouch` ABI guard (`MemoryLayout<MTTouch>.stride == 96`) in `MultitouchBridge`.
- [x] Isolated `TouchVisualizerModel` (0 `SettingsView` re-diffs at 35 FPS) and `ResourceMonitor` RAM/CPU leak diagnostics.
- [x] Separated `Magi Dev` (`com.sasuke.Magi.dev`, DEV icon) and `Magi` (`com.sasuke.Magi`) with `SiblingInstanceMonitor` conflict detection.
- [x] Redesigned Control Center `MenuBarView`, inline `%` `BatteryBadgeView`, interactive 3-step `OnboardingView`, and headphone-only `ClickSoundService` (5 styles + volume).
- [x] Complete VI/EN localization (`Localizable.xcstrings`: 0 missing EN, 0 stale keys).
- [x] Zero Swift compiler warnings across `Magi` and `MagiTests` (71/71 unit tests passing).
- [x] Release automation (`scripts/build.sh`, `scripts/release-beta.sh`) and `README.md`.

## Next (v0.1.0 → v0.2.0)

- [ ] **BatteryService unit tests:** Add HID registry test seam covering matching products, missing values, invalid percentages, and reconnect refresh.
- [ ] **Cache HID device lookup** in `HIDMouseActivityMonitor` (`MagicMouseSpeedManager.swift`) to avoid repeated IOKit queries.
- [ ] **Per-App Profiles:** Allow disabling or customizing gestures per active macOS application.
- [ ] **Independent Magic Mouse scroll direction:** Toggle Natural Scroll for Magic Mouse separately from Trackpad.
- [ ] **Low battery notification & Menu Bar `%` option:** Alert at 20%/10% and optional battery percentage on Menu Bar.
- [ ] **Import / Export settings (JSON).**

## Release Readiness (v1.0.0)

- [ ] **Apple Developer ID signing & Notarization** for Gatekeeper-free `.dmg` distribution.
- [ ] **Sparkle 2 auto-update** integration.
- [ ] **GitHub Actions CI** running `./scripts/build.sh test` on macOS runners.
- [ ] **Hardware smoke-test checklist** across Magic Mouse 1/2/USB-C, sleep/wake, reconnect, and multi-display setups.
