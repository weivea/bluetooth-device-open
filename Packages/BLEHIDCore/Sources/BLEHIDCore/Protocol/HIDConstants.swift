import CoreBluetooth
import Foundation

/// Standard Bluetooth SIG UUIDs for HID over GATT Profile (HOGP 1.0),
/// Battery Service (BAS 1.0), and Device Information Service (DIS 1.1).
///
/// CoreBluetooth's `CBPeripheralManager` rejects 16-bit short SIG UUIDs as
/// system-reserved when registering GATT services, characteristics, and
/// descriptors, so all GATT definitions use the canonical 128-bit Bluetooth
/// Base UUID form (`0000XXXX-0000-1000-8000-00805F9B34FB`).
///
/// Advertising uses the 16-bit short UUID (`1812`) so it encodes as a compact
/// 16-bit service UUID list within the 31-byte BLE advertisement packet.
public enum HIDUUID {
    public static func canonical128Bit(_ assignedNumber: UInt16) -> CBUUID {
        let hex = String(format: "%04X", assignedNumber)
        return CBUUID(string: "0000\(hex)-0000-1000-8000-00805F9B34FB")
    }

    // MARK: - Services
    public nonisolated(unsafe) static let deviceInformationService = canonical128Bit(0x180A)
    public nonisolated(unsafe) static let batteryService = canonical128Bit(0x180F)
    public nonisolated(unsafe) static let hidService = canonical128Bit(0x1812)
    public nonisolated(unsafe) static let advertisingHIDService = CBUUID(string: "1812")

    // MARK: - Descriptors
    public nonisolated(unsafe) static let clientCharacteristicConfiguration = canonical128Bit(0x2902)
    public nonisolated(unsafe) static let externalReportReference = canonical128Bit(0x2907)
    public nonisolated(unsafe) static let reportReference = canonical128Bit(0x2908)

    // MARK: - Battery Service Characteristics
    public nonisolated(unsafe) static let batteryLevel = canonical128Bit(0x2A19)

    // MARK: - Device Information Characteristics
    public nonisolated(unsafe) static let modelNumberString = canonical128Bit(0x2A24)
    public nonisolated(unsafe) static let serialNumberString = canonical128Bit(0x2A25)
    public nonisolated(unsafe) static let firmwareRevisionString = canonical128Bit(0x2A26)
    public nonisolated(unsafe) static let manufacturerNameString = canonical128Bit(0x2A29)
    public nonisolated(unsafe) static let pnpID = canonical128Bit(0x2A50)

    // MARK: - HID Service Characteristics
    public nonisolated(unsafe) static let bootKeyboardInputReport = canonical128Bit(0x2A22)
    public nonisolated(unsafe) static let bootKeyboardOutputReport = canonical128Bit(0x2A32)
    public nonisolated(unsafe) static let bootMouseInputReport = canonical128Bit(0x2A33)
    public nonisolated(unsafe) static let hidInformation = canonical128Bit(0x2A4A)
    public nonisolated(unsafe) static let reportMap = canonical128Bit(0x2A4B)
    public nonisolated(unsafe) static let hidControlPoint = canonical128Bit(0x2A4C)
    public nonisolated(unsafe) static let report = canonical128Bit(0x2A4D)
    public nonisolated(unsafe) static let protocolMode = canonical128Bit(0x2A4E)

    /// Little-endian 16-bit UUID of Battery Level (0x2A19) used in External Report Reference (0x2907).
    public static let externalBatteryReportReferenceValue = Data([0x19, 0x2A])

    /// Deterministic auxiliary service/characteristic UUIDs used when cycling GATT Service Changed
    /// so Windows PnP (`BthLEEnum`) never accumulates random phantom custom-UUID device nodes.
    public nonisolated(unsafe) static let serviceChangedTriggerService = CBUUID(string: "7E57C0DE-1812-4A4B-9C5D-B7D3E1000001")
    public nonisolated(unsafe) static let serviceChangedTriggerCharacteristic = CBUUID(string: "7E57C0DE-1812-4A4B-9C5D-B7D3E1000002")

    /// Shared Reverse-BLE companion wakeup beacon advertised by `WindowsCompanion` (`GattServiceProvider`)
    /// only while a paired iPhone's `0x1812` HID service is phantom on Windows. iOS initiates the BLE ACL
    /// link to Windows's fixed Bluetooth MAC address (bypassing 15-minute iOS RPA rotation & adapters
    /// without hardware Resolving Lists), allowing Windows to run `GetGattServicesAsync(Uncached)` on
    /// the already-connected link and instantly restore native `HidBthLE`.
    public nonisolated(unsafe) static let companionBeaconService = CBUUID(string: "7E57C0DE-1812-4A4B-9C5D-B7D3E1000099")
    public nonisolated(unsafe) static let companionBeaconCharacteristic = CBUUID(string: "7E57C0DE-1812-4A4B-9C5D-B7D3E100009A")
}

/// HID Report Type values defined in HOGP Report Reference Descriptor (0x2908).
public enum HIDReportType: UInt8, Sendable, Hashable {
    case input = 0x01
    case output = 0x02
    case feature = 0x03
}

/// Report IDs exposed in the composite HID Report Map.
public enum HIDReportID: UInt8, Sendable, Hashable, CaseIterable {
    case mouse = 1
    case keyboard = 2
    case keyboardLEDs = 3
    case battery = 4
    case consumerControl = 5
    case gamepad = 6
    case gamepadRumble = 7
    case absoluteMouse = 8
}

/// Capabilities supported by a given Bluetooth HID peripheral profile.
public struct HIDCapabilities: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let mouse         = HIDCapabilities(rawValue: 1 << 0)
    public static let keyboard      = HIDCapabilities(rawValue: 1 << 1)
    public static let consumerMedia = HIDCapabilities(rawValue: 1 << 2)
    public static let gamepad       = HIDCapabilities(rawValue: 1 << 3)
    public static let absoluteMouse = HIDCapabilities(rawValue: 1 << 4)

    public static let keyboardAndMouse: HIDCapabilities = [.mouse, .keyboard]
    public static let keyboardMouseAndMedia: HIDCapabilities = [.mouse, .keyboard, .consumerMedia]
    public static let all: HIDCapabilities = [.mouse, .absoluteMouse, .keyboard, .consumerMedia, .gamepad]
}

/// Built-in Bluetooth HID device profiles exposed over GATT.
///
/// - `.universalComposite`: Cross-platform Keyboard + Relative Mouse + Consumer Media (100% compatible
///   with iPadOS, iOS, macOS, Windows, and Linux — omits Report ID 8 Absolute Mouse and composite Gamepad,
///   both of which cause iPadOS's `IOHIDEventDriver` to reject the entire peripheral).
/// - `.desktopProComposite`: Full desktop power profile adding Report ID 8 Absolute Mouse (point-and-shoot
///   Air Mouse) and SDL3 Gamepad for macOS / Windows hosts.
/// - `.keyboardMouseOnly`: Minimal Keyboard + Relative Mouse profile for strict/BIOS hosts.
/// - `.gamepadOnly`: Clean dedicated SDL3-standard Gamepad (best for Windows / lichii / DirectInput / WGI).
/// - `.xboxSeriesXNative`: Byte-exact Xbox Series X Model 1914 (`045E:0B13`) for macOS `GCController` & Linux `xpad`.
public enum HIDDeviceProfileKind: String, Sendable, Hashable, CaseIterable, Identifiable {
    case universalComposite
    case desktopProComposite
    case keyboardMouseOnly
    case gamepadOnly
    case xboxSeriesXNative

    public var id: String { rawValue }
}

/// Wire encoding format used for HID Gamepad input reports.
public enum GamepadWireFormat: Sendable, Equatable {
    /// 15-byte collision-free Standard HID Gamepad aligned 1:1 with SDL3 `SDL_GamepadButton` (0..15)
    /// and `SDL_GamepadAxis` (0..5: X, Y, Z, Rz, Rx, Ry in separate single-usage INPUT items).
    case sdlStandard
    /// 16-byte Microsoft Xbox Series X (Model 1914) BLE wire format with sparse 15-bit button bitmask
    /// and Simulation Controls Brake/Accelerator triggers.
    case xbox1914
}

/// Identifies a specific Report characteristic (0x2A4D) via its Report Reference descriptor (0x2908).
public struct HIDReportReference: Sendable, Hashable {
    public let reportIDValue: UInt8
    public let reportType: HIDReportType

    public init(reportID: HIDReportID, reportType: HIDReportType) {
        self.reportIDValue = reportID.rawValue
        self.reportType = reportType
    }

    public init(rawReportID: UInt8, reportType: HIDReportType) {
        self.reportIDValue = rawReportID
        self.reportType = reportType
    }

    public var reportID: HIDReportID? {
        HIDReportID(rawValue: reportIDValue)
    }

    public var encoded: Data {
        Data([reportIDValue, reportType.rawValue])
    }
}

/// Device Information Service PnP ID characteristic payload (7 bytes, little-endian).
public struct PnPIdentifier: Sendable, Equatable {
    /// 0x01 = Bluetooth SIG assigned, 0x02 = USB Implementer's Forum assigned.
    public let vendorIDSource: UInt8
    public let vendorID: UInt16
    public let productID: UInt16
    public let productVersion: UInt16

    public init(
        vendorIDSource: UInt8 = 0x01,
        vendorID: UInt16 = 0xFFFF,
        productID: UInt16 = 0x0001,
        productVersion: UInt16 = 0x0100
    ) {
        self.vendorIDSource = vendorIDSource
        self.vendorID = vendorID
        self.productID = productID
        self.productVersion = productVersion
    }

    public var encoded: Data {
        Data([
            vendorIDSource,
            UInt8(vendorID & 0xFF), UInt8(vendorID >> 8),
            UInt8(productID & 0xFF), UInt8(productID >> 8),
            UInt8(productVersion & 0xFF), UInt8(productVersion >> 8)
        ])
    }
}

/// HID Information characteristic (0x2A4A) payload (4 bytes).
public struct HIDInformation: Sendable, Equatable {
    /// USB HID specification version in BCD (0x0111 = v1.11).
    public let bcdHID: UInt16
    /// Hardware target country code (0x00 = Not localized).
    public let countryCode: UInt8
    /// Bit 0 = RemoteWake, Bit 1 = NormallyConnectable.
    public let flags: UInt8

    public init(bcdHID: UInt16 = 0x0111, countryCode: UInt8 = 0x00, flags: UInt8 = 0x03) {
        self.bcdHID = bcdHID
        self.countryCode = countryCode
        self.flags = flags
    }

    public var encoded: Data {
        Data([
            UInt8(bcdHID & 0xFF),
            UInt8(bcdHID >> 8),
            countryCode,
            flags
        ])
    }
}

/// Static peripheral identity and capabilities exposed over GATT.
public struct HIDDeviceConfiguration: Sendable, Equatable {
    public var deviceName: String
    public var manufacturer: String
    public var modelNumber: String
    public var pnpID: PnPIdentifier
    public var hidInfo: HIDInformation
    public var enableBootProtocol: Bool
    public var profileKind: HIDDeviceProfileKind

    public init(
        deviceName: String = "BT Devices",
        manufacturer: String = "BluetoothDevices",
        modelNumber: String = "BD-HID-2.0",
        pnpID: PnPIdentifier = PnPIdentifier(),
        hidInfo: HIDInformation = HIDInformation(),
        enableBootProtocol: Bool = true,
        profileKind: HIDDeviceProfileKind = .universalComposite
    ) {
        self.deviceName = deviceName
        self.manufacturer = manufacturer
        self.modelNumber = modelNumber
        self.pnpID = pnpID
        self.hidInfo = hidInfo
        self.enableBootProtocol = enableBootProtocol
        self.profileKind = profileKind
    }
}
