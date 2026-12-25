# Copilot Repository Instructions — BT 外设 (Open)

This repository implements the open-source (GPL-3.0) pure-BLE HID over GATT Profile (HOGP) iOS peripheral app (`App/` + `Packages/BLEHIDOpenCore/`) alongside the `.NET 8` Windows BLE reconnection helper (`WindowsCompanion/`).

## Edition Boundary

This is **BT 外设 Open** (`io.github.weivea.bluetooth-devices-open`, `BluetoothDevicesOpen`, `BLEHIDOpenCore`), a separate Git repository from **BT 外设 Pro** (`io.github.weivea.bluetooth-devices`, `BluetoothDevices`, `BLEHIDCore`). It may be nested in Pro as a gitignored `bluetooth-device-open/` checkout. Confirm the requested edition and installed bundle ID before editing or deploying, check each repository's status separately, and do not propagate changes between editions without authorization. See `AGENTS.md` for details.

## Quick Reference

- **Architecture & commands**: See `AGENTS.md`.
- **Cross-platform BLE HID root causes & troubleshooting**: See `docs/platform-compatibility.md`.
- **Mandatory protocol & CoreBluetooth invariants**: See `.github/instructions/ble-hid-invariants.instructions.md`.

## Working Guidelines

1. **Test before finishing**: Run `swift test --package-path Packages/BLEHIDOpenCore` after modifying `BLEHIDOpenCore`, and `dotnet test WindowsCompanion/BTDevicesCompanion.sln` on Windows when modifying `WindowsCompanion/`.
2. **Xcode project sync**: `BluetoothDevicesOpen.xcodeproj` is generated from `project.yml` via `./scripts/generate.sh`.
3. **Scope guard**: Keep `App/Info.plist` foreground-only with Bluetooth permission only (no `UIBackgroundModes`, Camera, Microphone, Local Network, or Live Activities).
4. **Never regress one OS while fixing another**: Verify against `.github/instructions/ble-hid-invariants.instructions.md`.
5. **Keep documentation in sync after every feature or behavioral change (Mandatory)**: Before concluding any feature implementation, protocol adjustment, or platform compatibility fix, update the directly affected documentation to match factual code behavior:
   - User-facing features / repo tree / quick start / Pro comparison → `README.md`
   - Agent repo layout / build & test commands / conventions → `AGENTS.md`
   - Cross-platform BLE/OS quirks, workarounds, and verified hardware findings → `docs/platform-compatibility.md` & `.github/instructions/ble-hid-invariants.instructions.md`
   - Windows helper usage, CLI flags, and revival behavior → `WindowsCompanion/README.md`
6. **Language**: Swift identifiers/comments in English, user-facing UI strings in Simplified Chinese (`zh-Hans`), commits in Conventional Commit format.
