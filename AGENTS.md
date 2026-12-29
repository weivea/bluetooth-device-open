# AGENTS.md — BT 外设 (Open-Source Pure BLE HID)

Repository guide for AI coding agents working on `weivea/bluetooth-device-open`.

## Project Boundary

This repository is **BT 外设 Open** (`io.github.weivea.bluetooth-devices-open`, `BluetoothDevicesOpen` scheme, `Packages/BLEHIDOpenCore`). It may be checked out as the gitignored `bluetooth-device-open/` directory inside the separate **BT 外设 Pro** repository (`weivea/bluetooth-devices`, `io.github.weivea.bluetooth-devices`, `BluetoothDevices`, `Packages/BLEHIDCore`); it is not a submodule.

Confirm the requested edition and installed bundle ID before editing, building, or deploying. Check `git status` in each relevant repository, follow that repository's instructions and scope, and do not propagate changes to the other edition without authorization. Run each modified edition's own tests and report validation separately.

## Overview

`BT 外设` (`io.github.weivea.bluetooth-devices-open`, GPL-3.0) is an open-source iOS 17+ SwiftUI application and Swift Package (`BLEHIDOpenCore`) that turns an iPhone / iPad into a standard Bluetooth Low Energy HID over GATT Profile (HOGP) peripheral (keyboard, relative/absolute mouse & trackpad, air mouse, media/presentation remote, and gamepad) for macOS, iPadOS, Windows, Linux, Android tablets, and Android TV.

It runs strictly in **foreground mode** (no `UIBackgroundModes`, Bluetooth permission only) and pairs with the open-source `.NET 8` Windows reconnection tray helper (`WindowsCompanion/`) to recover Windows `CM_PROB_PHANTOM` `HidBthLE` nodes via Reverse-BLE wakeup beacons.

## Repository Layout

- `Packages/BLEHIDOpenCore/`: Core Swift Package (pure Swift + CoreBluetooth/Foundation, tested on macOS via `swift test`):
  - `Sources/BLEHIDOpenCore/Protocol/`: `HIDConstants.swift`, `HIDDeviceProfile.swift` (5 profiles), `HIDReportDescriptor.swift`, and report encoders.
  - `Sources/BLEHIDOpenCore/Transport/`: `BLEHIDPeripheralManager.swift`, `BLEConnectionMonitor.swift`, `ReportNotificationQueue.swift`.
  - `Sources/BLEHIDOpenCore/Motion/`: `AirMouseProcessor.swift`, `ThumbstickClickCoordinator.swift`, `JoyConStickTransform.swift`.
  - `Sources/BLEHIDOpenCore/`: `HIDDeviceController.swift`, `HIDHoldAction.swift`, `DialDetentAccumulator.swift`, `TrackpadMacGestureEngine.swift`, `ThreeFingerDragStateMachine.swift`, `ComboShortcutBarModel.swift`, `ModularPanelModel.swift`, `ModularPanelCatalogAndSubpanel.swift`, `AppUpdateCheckModel.swift`, `AppLocalization.swift` + `Resources/{zh-Hans,en}.lproj/Localizable.strings`.
  - `Tests/BLEHIDOpenCoreTests/`: Swift Testing unit test suite (`ModularPanelCatalogTests.swift`, `AppUpdateCheckTests.swift`, `AppLocalizationTests.swift` 等).
- `App/`: Pure-BLE iOS SwiftUI app generated from `project.yml` via XcodeGen (`BluetoothDevicesOpen`):
  - `Resources/{zh-Hans,en}.lproj/`: `InfoPlist.strings` & `Localizable.strings` (default follows system language; live in-app switcher `Follow System` / `简体中文` / `English`).
  - `Sources/AppSettings.swift`: Per-host metadata & persisted settings.
  - `Sources/Helpers/`: `AirMouseMotionController`, `DirectKeyboardResponder`, `GamepadMotionAndHaptics`, `HapticFeedback`, `TapticDialView`, `AppUpdateManager`, `AppLanguageManager`.
  - `Sources/Workspace/`: `RemoteWorkspaceView`, `FloatingOverlayLayer`, `ControlCenterSheet` (3-pillar hub: iPhone `设备 | 面板 | 设置` segmented stack + iPad `NavigationSplitView`), `HostLinkControlSheet` (top-bar pure-BLE quick switch & pinned actions), `ControlSurface`.
  - `Sources/Surfaces/`: `ModularPanelSurfaceView` (5×12 modular deck + depth-1 subpanel overlay), `ComboSurfaceView`, `AirMouseSurfaceView`, `FullKeyboardOverlayView`, `PhysicalKeyboardView`, `MediaPresenterSurfaceView`, `GamepadSurfaceView`, `ComboShortcutCustomizationViews`.
  - `Sources/Views/`: `DevicesView` (3-layer pure-BLE hub), `HostDetailView`, `AddDeviceWizardSheet` (2-path guided pairing wizard), `PanelsHubView` (two-level panel groups, pinning & cross-OS custom panels), `SettingsView` (1-screen Quick Feel Hero + 3 engine subpages + `GeneralAndDiagnosticsView` + `DiagnosticLogsView`), `AppUpdateViews`, `ConnectionBanner`, `ProUpgradeShowcaseSheet` (6-slide infinite-looping Pro showcase), `WindowsKeepAliveGuideSheet`.
- `WindowsCompanion/`: Windows 10 2004+ `.NET 8` tray helper (`BTDevicesCompanion.Core`, WinForms `BTDevicesCompanion`, xUnit `BTDevicesCompanion.Tests`) for `cfgmgr32` phantom-HID detection, isolated `--revive-id` WinRT GATT uncached revival, and Reverse-BLE wakeup beacon (`7E57C0DE-...0099`).
- `docs/platform-compatibility.md`: Packet-level verified Windows, Android (ColorOS 14), iPadOS, macOS, and CoreBluetooth issues & workarounds.
- `docs/site/`: Standalone zero-dependency bilingual (ZH/EN) & Light/Dark static website (`index.html`, `privacy.html`, `support.html`, `styles.css`, `i18n.js` with `SITE_CONFIG`, `assets/`, `README.md`) for Open Edition GitHub Pages / App Store Connect URLs (strictly pure-BLE permissions, zero Pro binary assets).
- `.github/instructions/ble-hid-invariants.instructions.md`: Mandatory BLE HOGP invariants.

## Build, Test & Verify Commands

- **Run iOS core unit tests (always run after editing `BLEHIDOpenCore`)**:
  ```bash
  swift test --package-path Packages/BLEHIDOpenCore
  ```
- **Run Windows helper unit tests (Windows / .NET 8 SDK)**:
  ```bash
  dotnet test WindowsCompanion/BTDevicesCompanion.sln
  ```
- **Regenerate Xcode project after adding/removing Swift files in `App/` or editing `project.yml`**:
  ```bash
  ./scripts/generate.sh
  ```
- **Build iOS app for Simulator / generic iOS**:
  ```bash
  xcodebuild -project BluetoothDevicesOpen.xcodeproj -scheme BluetoothDevicesOpen -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
  xcodebuild -project BluetoothDevicesOpen.xcodeproj -scheme BluetoothDevicesOpen -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
  ```

## Conventions

- Keep this repository **100% pure BLE HID + Windows BLE helper**: do not introduce LAN/USB/AWDL companion networking, audio bridges, camera/microphone permissions, Live Activities, or `UIBackgroundModes`.
- Keep pure protocol/state-machine logic inside `Packages/BLEHIDOpenCore` so it remains unit-testable with `swift test` on macOS.
- **Documentation Sync (Mandatory after every feature or behavioral change)**: After completing any feature, protocol update, or verified platform-compatibility fix, update the directly affected documentation before finishing (`README.md`, `AGENTS.md`, `docs/platform-compatibility.md`, `.github/instructions/ble-hid-invariants.instructions.md`, `WindowsCompanion/README.md`).
- Keep Swift identifiers/comments in English, user-facing UI strings in Simplified Chinese (`zh-Hans`), and commit messages in Conventional Commit format.
