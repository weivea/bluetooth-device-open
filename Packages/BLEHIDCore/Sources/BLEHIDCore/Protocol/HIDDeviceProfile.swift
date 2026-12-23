import Foundation

/// Extensible descriptor contract for a Bluetooth HID peripheral profile.
///
/// Supports both composite multi-function profiles and dedicated hardware-emulation profiles
/// (such as native Xbox Series X Model 1914 with Microsoft PnP ID `0x045E:0x0B13`).
public struct HIDDeviceProfile: Sendable, Equatable {
    public let kind: HIDDeviceProfileKind
    public let capabilities: HIDCapabilities
    public let reportMap: Data
    public let reports: [HIDReportReference]
    public let supportsBootProtocol: Bool
    public let includeExternalBatteryReport: Bool
    public let mouseInputReportID: UInt8?
    public let absoluteMouseInputReportID: UInt8?
    public let keyboardInputReportID: UInt8?
    public let keyboardLEDReportID: UInt8?
    public let consumerInputReportID: UInt8?
    public let gamepadInputReportID: UInt8?
    public let gamepadRumbleReportID: UInt8?
    public let gamepadWireFormat: GamepadWireFormat
    public let pnpIDOverride: PnPIdentifier?
    public let advertisedNameOverride: String?
    public let manufacturerOverride: String?
    public let modelNumberOverride: String?
    public let serialNumberOverride: String?
    public let firmwareRevisionOverride: String?

    public init(
        kind: HIDDeviceProfileKind,
        capabilities: HIDCapabilities,
        reportMap: Data,
        reports: [HIDReportReference],
        supportsBootProtocol: Bool,
        includeExternalBatteryReport: Bool = true,
        mouseInputReportID: UInt8? = nil,
        absoluteMouseInputReportID: UInt8? = nil,
        keyboardInputReportID: UInt8? = nil,
        keyboardLEDReportID: UInt8? = nil,
        consumerInputReportID: UInt8? = nil,
        gamepadInputReportID: UInt8? = nil,
        gamepadRumbleReportID: UInt8? = nil,
        gamepadWireFormat: GamepadWireFormat = .sdlStandard,
        pnpIDOverride: PnPIdentifier? = nil,
        advertisedNameOverride: String? = nil,
        manufacturerOverride: String? = nil,
        modelNumberOverride: String? = nil,
        serialNumberOverride: String? = nil,
        firmwareRevisionOverride: String? = nil
    ) {
        self.kind = kind
        self.capabilities = capabilities
        self.reportMap = reportMap
        self.reports = reports
        self.supportsBootProtocol = supportsBootProtocol
        self.includeExternalBatteryReport = includeExternalBatteryReport
        self.mouseInputReportID = mouseInputReportID
        self.absoluteMouseInputReportID = absoluteMouseInputReportID
        self.keyboardInputReportID = keyboardInputReportID
        self.keyboardLEDReportID = keyboardLEDReportID
        self.consumerInputReportID = consumerInputReportID
        self.gamepadInputReportID = gamepadInputReportID
        self.gamepadRumbleReportID = gamepadRumbleReportID
        self.gamepadWireFormat = gamepadWireFormat
        self.pnpIDOverride = pnpIDOverride
        self.advertisedNameOverride = advertisedNameOverride
        self.manufacturerOverride = manufacturerOverride
        self.modelNumberOverride = modelNumberOverride
        self.serialNumberOverride = serialNumberOverride
        self.firmwareRevisionOverride = firmwareRevisionOverride
    }

    public static func make(for kind: HIDDeviceProfileKind) -> HIDDeviceProfile {
        switch kind {
        case .universalComposite:
            return HIDDeviceProfile(
                kind: .universalComposite,
                capabilities: .keyboardMouseAndMedia,
                reportMap: HIDReportDescriptor.universalCompositeReportMap,
                reports: HIDReportDescriptor.universalHIDServiceReports,
                supportsBootProtocol: true,
                includeExternalBatteryReport: true,
                mouseInputReportID: HIDReportID.mouse.rawValue,
                keyboardInputReportID: HIDReportID.keyboard.rawValue,
                keyboardLEDReportID: HIDReportID.keyboardLEDs.rawValue,
                consumerInputReportID: HIDReportID.consumerControl.rawValue
            )
        case .desktopProComposite:
            return HIDDeviceProfile(
                kind: .desktopProComposite,
                capabilities: .all,
                reportMap: HIDReportDescriptor.desktopProCompositeReportMap,
                reports: HIDReportDescriptor.desktopProHIDServiceReports,
                supportsBootProtocol: true,
                includeExternalBatteryReport: true,
                mouseInputReportID: HIDReportID.mouse.rawValue,
                absoluteMouseInputReportID: HIDReportID.absoluteMouse.rawValue,
                keyboardInputReportID: HIDReportID.keyboard.rawValue,
                keyboardLEDReportID: HIDReportID.keyboardLEDs.rawValue,
                consumerInputReportID: HIDReportID.consumerControl.rawValue,
                gamepadInputReportID: HIDReportID.gamepad.rawValue,
                gamepadRumbleReportID: HIDReportID.gamepadRumble.rawValue,
                gamepadWireFormat: .sdlStandard
            )
        case .keyboardMouseOnly:
            return HIDDeviceProfile(
                kind: .keyboardMouseOnly,
                capabilities: .keyboardAndMouse,
                reportMap: HIDReportDescriptor.keyboardAndMouseReportMap,
                reports: HIDReportDescriptor.hidServiceReports,
                supportsBootProtocol: true,
                includeExternalBatteryReport: true,
                mouseInputReportID: HIDReportID.mouse.rawValue,
                keyboardInputReportID: HIDReportID.keyboard.rawValue,
                keyboardLEDReportID: HIDReportID.keyboardLEDs.rawValue
            )
        case .gamepadOnly:
            // Dedicated Standard SDL3/Generic HID Gamepad:
            // Avoids Windows DirectInput axis collisions and matches SDL3/lichii's exact
            // 0..15 button indices + 0..5 axis order even when Windows assigns VID=0000:PID=0000.
            return HIDDeviceProfile(
                kind: .gamepadOnly,
                capabilities: [.gamepad],
                reportMap: HIDReportDescriptor.sdlStandardGamepadReportMap,
                reports: HIDReportDescriptor.xboxSeriesXServiceReports,
                supportsBootProtocol: false,
                includeExternalBatteryReport: false,
                gamepadInputReportID: 0x01,
                gamepadRumbleReportID: 0x03,
                gamepadWireFormat: .sdlStandard,
                advertisedNameOverride: "BT Gamepad"
            )
        case .xboxSeriesXNative:
            // Native Xbox Series X (Model 1914) BLE HID profile for macOS GCController & Linux xpad
            // (hosts that read our second 0x180A DIS PnP ID 0x045E:0x0B13).
            return HIDDeviceProfile(
                kind: .xboxSeriesXNative,
                capabilities: [.gamepad],
                reportMap: HIDReportDescriptor.xboxSeriesX1914ReportMap,
                reports: HIDReportDescriptor.xboxSeriesXServiceReports,
                supportsBootProtocol: false,
                includeExternalBatteryReport: false,
                gamepadInputReportID: 0x01,
                gamepadRumbleReportID: 0x03,
                gamepadWireFormat: .xbox1914,
                pnpIDOverride: PnPIdentifier(
                    vendorIDSource: 0x02,
                    vendorID: 0x045E,
                    productID: 0x0B13,
                    productVersion: 0x0509
                ),
                advertisedNameOverride: "Xbox Wireless Controller",
                manufacturerOverride: "Microsoft",
                modelNumberOverride: "1914",
                serialNumberOverride: "3039373130303637313034303231",
                firmwareRevisionOverride: "5.17.3202.0"
            )
        }
    }
}
