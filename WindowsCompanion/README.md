# Windows BLE HID companion

The companion is a user-mode tray application for Windows 10 version 2004 or
later. It inspects paired BLE devices and their local PnP nodes, advertises an
on-demand Reverse-BLE wakeup beacon (`GattServiceProvider`) so iOS can initiate
the BLE ACL link to Windows's fixed address (bypassing iOS RPA rotation and
controller Resolving List limitations), watches for the standard HID service
UUID for forward revival on adapters that support it, and requests an uncached
GATT service enumeration to let Windows reattach the native HID stack. No
elevation, unpairing or retained device handle is required. Device names are
used only for display.

## Build and run

Requires the .NET 8 SDK and a Bluetooth LE adapter.

```powershell
dotnet test WindowsCompanion\BTDevicesCompanion.sln
dotnet build WindowsCompanion\BTDevicesCompanion.sln -c Release
.\WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.exe
dotnet publish WindowsCompanion\src\BTDevicesCompanion\BTDevicesCompanion.csproj -c Release -r win-x64 --self-contained true -o WindowsCompanion\publish
```

Only one tray instance runs per Windows user session. The tray menu controls
automatic reconnection, per-device overrides, and optional startup via the
current user's Run key. Startup and resume refresh PnP status and synchronize
the watcher and Reverse-BLE beacon. Automatic revival triggers from either a
Reverse-BLE trigger read (`7E57C0DE-1812-4A4B-9C5D-B7D3E1000099` /
`7E57C0DE-1812-4A4B-9C5D-B7D3E100009A`, `ReadProtectionLevel.Plain`, replies
`0x01`) or a newly received HID advertisement (`0x1812`). While the Reverse-BLE
beacon is actively advertising, forward HID advertisements defer briefly (1.5 s)
so Reverse-BLE connects first without unnecessary worker churn, and Reverse-BLE
triggers still preempt any in-flight forward revival so the live BLE ACL link is
used immediately. Forward timeouts immediately back off to 60 seconds while keeping
the Reverse-BLE beacon advertising; non-timeout forward failures use exponential
backoff capped at 60 seconds, and successful revivals apply an eight-second
settle period. The Reverse-BLE beacon advertises only while automatic reconnect
is enabled and at least one eligible paired device needs revival, and stops as
soon as all eligible devices are online. If a paired device's present `0x1812`
HID parent enters an unhealthy driver state (such as `Code 10` /
`CM_PROB_FAILED_START`), the tray surfaces it as unhealthy and offers an
explicit, user-confirmed menu item to restart only that single HID devnode via
`pnputil.exe /restart-device` (with normal UAC elevation). The manual reconnect
command can explicitly probe eligible devices at any time. A five-second PnP
refresh updates the tray and beacon state.

## Diagnostics and configuration

Run diagnostics through `dotnet` so their output appears in the console:

```powershell
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --status
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --probe-scanning
dotnet WindowsCompanion\src\BTDevicesCompanion\bin\Release\net8.0-windows10.0.19041.0\BTDevicesCompanion.dll --revive-id "<paired AEP id>"
```

The probe listens for three seconds in each mode. Zero advertisements in either
window are inconclusive if the phone is not advertising. Set `UseActiveScanning`
in `%LocalAppData%\BTDevicesCompanion\config.json` to choose scanning mode
(default: passive); restart the companion after editing the file. Other settings
are `AutoReconnectEnabled`, `DisabledDeviceAddresses`, and
`PinnedDeviceAddresses`; addresses are 12 hexadecimal digits. Disabled entries
take precedence over pinned entries. Logs rotate at approximately 1 MB in
`%LocalAppData%\BTDevicesCompanion\companion.log`.

The PnP inspector reports `present` independently of the problem code. Windows
can return no problem-code property for an absent devnode; diagnostics display
`unknown` in that case rather than assuming a code. Check Windows Device Manager
or `Get-PnpDevice` for further details. If discovery fails, inspect the log and
verify that Bluetooth is enabled, the device remains paired, and the phone is
advertising HID. Uncached GATT enumeration success is not itself proof that HID
collections have attached; use `--status` to check them.

Before connecting, the tray stops its advertisement watcher, waits for Stopped
and a 300 ms radio settle period, then launches a hidden `--revive-id` child.
The child bypasses the tray mutex and logs native WinRT stages. Completed
operations are not redundantly cancelled or closed; a timed-out operation is
cancelled before device disposal. The parent kills the child's process tree
after 18 seconds if Windows blocks discovery, cancellation, or disposal. It
then releases in-flight state and resumes scanning in `finally`, without a
stranded native BLE thread in the tray. Success is followed by a delayed PnP
check. Logs are synchronized across parent and worker processes.

The standalone `--revive-id` command directly probes the supplied paired ID
without starting a watcher. When running it manually, supervise it with an
external process timeout: unlike the tray, a directly launched child has no
parent enforcing the 18-second kill budget.

## Revival matching

Only paired devices with the app marker service, a recognized Apple system
service (ANCS, AMS, Continuity, or Nearby), or an explicit user pin can be
revived. A disabled device is never selected. Other paired BLE HID devices are
still listed unchecked under `已配对设备`; clicking one opts it in by pinning it.

Revival requires the HID service or all native HID collections to be missing
or absent. Present nodes with a problem code are shown as unhealthy rather
than revived; a healthy HID service and any healthy HID collection count as
online. On a HID advertisement, an eligible device at the exact address takes
priority. If none qualifies, the companion considers other eligible paired
devices. This handles address rotation without assuming which paired device
sent the advertisement.
