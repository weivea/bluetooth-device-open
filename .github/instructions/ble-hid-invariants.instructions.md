---
description: Mandatory BLE HID over GATT (HOGP), iOS CoreBluetooth, Windows, Android/ColorOS, iPadOS, and macOS protocol invariants and debugging patterns for BluetoothDevices.
applyTo: 'Packages/BLEHIDOpenCore/**,App/Sources/**'
---

# BLE HID Cross-Platform Invariants

Every constraint below was discovered through real-device testing and packet-level traces (`btsnoop`, Windows Event Log/PnP, iPadOS `log collect`). Treat them as non-negotiable guardrails when editing `Packages/BLEHIDOpenCore` or `App/Sources`.

## 1. iOS CoreBluetooth Peripheral Rules

- **Canonical 128-bit GATT UUIDs vs 16-bit Adv UUID**:
  - Correct: Register all GATT services (`180A`, `180F`, `1812`), characteristics, and descriptors (`2907`, `2908`) with `HIDUUID.canonical128Bit(...)`; use `HIDUUID.advertisingHIDService` (`CBUUID(string: "1812")`) ONLY in `CBAdvertisementDataServiceUUIDsKey`.
  - Wrong: Registering 16-bit SIG UUIDs on `CBPeripheralManager` (rejected as system-reserved) or advertising a 128-bit UUID (exceeds 31-byte legacy adv payload).
- **Never enable `CBPeripheralManagerOptionRestoreIdentifierKey`**:
  - CoreBluetooth normalizes 128-bit `0x2907`/`0x2908` descriptors to 16-bit inside `handleRestoringState:`, triggering `CBMutableDescriptor`'s `NSAssertionHandler` and crashing with `SIGABRT`.
- **Never set `.extendedProperties`** on Protocol Mode (`2A4E`), Boot Keyboard Output (`2A32`), or Output Report (`2A4D`) characteristics — CoreBluetooth auto-injects an extra descriptor that breaks host HID GATT parsers.
- **Never call `registerForConnectionEvents(options: nil)`**:
  - Passing `nil` **clears** all registered matching options. Always pass `[.peripheralUUIDs: peerUUIDs]` and refresh whenever `knownHosts` changes (`BLEConnectionMonitor.updateWatchedConnectionPeers`).
- **Async fresh-instance `cycleServiceChanged`**:
  - Correct: Remove existing `serviceChangedTriggerService`, wait ~150ms, then add a **brand-new** `CBMutableService` instance with the deterministic UUID `HIDUUID.serviceChangedTriggerService` (`7E57C0DE-1812-4A4B-9C5D-B7D3E1000001`).
  - Wrong: Synchronously calling `remove(existing)` + `add(existing)` on the same instance, or generating random UUIDs (causes Windows PnP phantom device accumulation).
- **Clean reset & GATT reinstall across `.poweredOff` / `.resetting`**:
  - CoreBluetooth does NOT fire `didUnsubscribeFrom` when Bluetooth powers off/resets and drops published GATT services (`0x180F`/`0x180A`/`0x1812`) plus invalidates cached `CBPeripheral` handles. `BLEHIDPeripheralManager.handleBluetoothStateUpdate` MUST clear `connectedHosts`/subscriptions/service handles on non-`.poweredOn` and reinstall `Battery -> DIS -> HID` when `.poweredOn` returns; `BLEConnectionMonitor.handleCentralStateUpdate` MUST also clear `discoveredPeripherals`.

## 2. Boot vs Report Protocol Routing (Android Backpressure Storm Guard)

- Android `bta_hh_le` subscribes to **both** Report (`0x2A4D`) and Boot (`0x2A22`/`0x2A33`) characteristics while operating in Report Mode (`protocolMode != 0x00`).
- **Correct**: Always compute Boot recipients with `HIDBootProtocolRouting.bootRecipientIDs(reportSubscribers:bootSubscribers:protocolModes:)` so a host already receiving Report notifications in Report Mode NEVER also receives Boot notifications.
- **Wrong**: Mirroring keyboard or mouse packets to both `0x2A4D` and `0x2A22`/`0x2A33` for the same host. When `0x2A4D` succeeds and `0x2A22` returns `false`, `drainNotificationQueue()` retries the entire packet on `0x2A4D` indefinitely (empirically produced 3,487 duplicate `Left Alt DOWN` packets over 43 seconds, sticking modifiers and hiding Android's cursor).

## 3. HID Report Descriptor Rules (iPadOS / macOS / Windows)

- **Keyboard before Mouse in composite Report Maps**:
  - `keyboardAndMouseReportMap`, `universalCompositeReportMap`, and `desktopProCompositeReportMap` MUST start with Keyboard (`0x05 0x01, 0x09 0x06`) before Mouse (`0x05 0x01, 0x09 0x02`) so iPadOS `backboardd` attaches `BKKeyboardHIDEventProcessor` alongside `BKMousePointer`.
- **Keep `universalComposite` clean for iPadOS**:
  - Do NOT add Report ID 8 (Absolute Mouse) or composite Gamepad to `universalComposite`; both cause iPadOS `IOHIDEventDriver` to reject the entire peripheral. Desktop-only features belong in `desktopProComposite`.
- **Windows `mouhid.sys` & `hidparse.sys`**:
  - **Never declare `Physical Minimum (-1)` / `Physical Maximum (1)` on Relative Mouse `Wheel (0x01/0x38)` or `AC Pan (0x0C/0x0238)`**: Windows `mouhid.sys` reads both via `HidP_GetScaledUsageValue`, whose integer scaling `-1 + ((v + 127) * 2) / 254` maps negative deltas (`-127...-1`) to `-1` while truncating `+1...+126` to `0`, breaking upward and rightward scrolling on Windows. Keep `Wheel` and `AC Pan` on standard 1:1 Logical `[-127, 127]` / Physical `[0, 0]`.
  - Absolute Mouse (Report ID 8) MUST include non-overlapping dummy Button 8 (`0x08`) so Windows `mouhid.sys` sees `NumberOfButtons > 0` without clobbering Report ID 1 Buttons 1..3 on macOS `IOHIDEventDriver`.
  - Gamepad axes (`X, Y, Z, Rz, Rx, Ry`) and Absolute Mouse X/Y MUST each be declared in their own `Report Count = 1` `INPUT` item so Windows `hidparse.sys` does not reverse axis usages.
- **Dual `0x180A` DIS on Windows**:
  - iOS exposes a system `0x180A` without PnP ID at a lower handle. Windows `BthLEEnum` reads only the first `0x180A`, assigning `VID=0000:PID=0000` to all iOS BLE gamepads. Keep `gamepadOnly` as collision-free SDL3 standard HID for Windows, and `xboxSeriesXNative` (`045E:0B13`) for macOS/Linux.

## 4. Windows Reconnection & PnP Rules

- **Never remove `0x1812` while hosts are connected**: `disconnectAllHostsAndStop()` must stop advertising and pause active hosts WITHOUT calling `removeAllServices()`; removing `0x1812` triggers Windows `BthLEEnum` surprise removal into `CM_PROB_PHANTOM`.
- **Do not emit mid-session Service Changed to healthy subscribed Windows hosts**: Keep `BLEStaleGATTCachePolicy` and `BLEStartupServiceChangedPolicy` bounded so healthy Windows `mshidumdf` sessions are not disrupted.
- **Reverse-BLE Companion Beacon**: Keep `HIDUUID.companionBeaconService` (`7E57C0DE-1812-4A4B-9C5D-B7D3E1000099`) scanning in `BLEConnectionMonitor` so iOS can establish the ACL link to Windows's fixed MAC when `WindowsCompanion` advertises phantom recovery.

## 5. Android Tablet (ColorOS 14 / Android 14) Rules

- **Multitasking shortcut**:
  - Correct: Send **`Meta+Tab`** (`pressShortcut(.tab, modifiers: .leftGUI)`) and do NOT enter cursor-locking `isTaskSwitcherActive` mode. In AOSP Android 14 `PhoneWindowManager.java`, `Meta+Tab` invokes `showRecentApps(false)` — Overview opens and stays open with zero held modifiers so the user can click any app card with the trackpad cursor.
  - Wrong: Sending `Alt+Tab` (invokes `showRecentApps(true)`, closes immediately on `Alt` release; holding `Alt` freezes cursor while ColorOS Recents ignores `Tab` card cycling) or Consumer `0x01A2` (ColorOS 14 `Generic.kl` remaps `0x0c01A2` to `KEYCODE_ALL_APPS`).
- **Host name inference precedence (`HostDeviceType.infer(fromName:)`)**:
  - Always evaluate `.iPadOS` and `.windows` (including `ThinkPad`/`IdeaPad`) and `.androidTV` BEFORE matching generic `pad`/`tab` Android tablet tokens (`oppo`, `oneplus`, `xiaomi`, `redmi`, `vivo`, `iqoo`, `honor`, `huawei`, `realme`, `matepad`, `tablet`, `平板`, standalone `pad`/`tab`).
- **Known OS reconnect boundary (verified 2026-12)**:
  - **Android 16+**: Confirmed auto-reconnect works natively.
  - **Below Android 16 (e.g., ColorOS 14 / Android 14)**: Cannot auto-reconnect after force-kill/reinstall; packet-level `btsnoop` proved ColorOS 14 (`libbluetooth_qti.so`) discovers iPhone's `0x2A05` CCCD (`0x0009`) during clean pairing yet never writes `0x0002`, and on reconnect loads the GATT DB from disk cache with 0 ATT writes. Recovery requires forgetting the bond on both devices (do not waste cycles trying to force `0x2A05` from iOS; any future Android <16 keep-alive helper requires an unrooted Kotlin PoC first to verify if app-space `connectGatt()`/`refresh()` can force `bta_hh_le` to rewrite HID CCCDs).

## 6. Shortcut Pacing & Debugging Tips

- Maintain BLE-interval-safe shortcut pacing in `HIDDeviceController` (`40ms` modifier pre-hold / `40ms` key hold / `35ms` post-release; `>=220ms` for Caps Lock on macOS).
- When debugging Android BLE issues locally, use `./tools/platform-tools/adb shell dumpsys bluetooth_manager` and decode the embedded `BTSNOOP_LOG_SUMMARY` (`btsnooz v2`: 1B version + 8B base timestamp + zlib stream of `<HHIB` `[incl_len, orig_len, delta_us, ptype]` records) for rootless packet-level HCI/ATT visibility.
