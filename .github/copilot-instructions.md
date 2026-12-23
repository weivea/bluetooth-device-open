# Copilot Repository Instructions — BT 外设 (Open)

This repository implements the open-source (GPL-3.0) pure-BLE HID over GATT Profile (HOGP) iOS peripheral app (`App/` + `Packages/BLEHIDOpenCore/`) alongside the `.NET 8` Windows BLE reconnection helper (`WindowsCompanion/`).

## Quick Reference

- **Architecture & commands**: See `AGENTS.md`.
- **Cross-platform BLE HID root causes & troubleshooting**: See `docs/platform-compatibility.md`.
- **Mandatory protocol & CoreBluetooth invariants**: See `.github/instructions/ble-hid-invariants.instructions.md`.

## Working Guidelines

1. **Test before finishing**: Run `swift test --package-path Packages/BLEHIDOpenCore` after modifying `BLEHIDOpenCore`, and `dotnet test WindowsCompanion/BTDevicesCompanion.sln` on Windows when modifying `WindowsCompanion/`.
2. **Xcode project sync**: `BluetoothDevicesOpen.xcodeproj` is generated from `project.yml` via `./scripts/generate.sh`.
3. **Scope guard**: Keep `App/Info.plist` foreground-only with Bluetooth permission only (no `UIBackgroundModes`, Camera, Microphone, Local Network, or Live Activities).
4. **Never regress one OS while fixing another**: Verify against `.github/instructions/ble-hid-invariants.instructions.md`.
5. **Language**: Swift identifiers/comments in English, user-facing UI strings in Simplified Chinese (`zh-Hans`), commits in Conventional Commit format.
