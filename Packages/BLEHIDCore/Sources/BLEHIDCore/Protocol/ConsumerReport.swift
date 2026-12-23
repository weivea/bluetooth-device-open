import Foundation

/// USB HID Usage Page 0x0C (Consumer) usages supported by Report ID 5.
public enum ConsumerUsage: UInt16, Sendable, Hashable, CaseIterable {
    case none              = 0x0000
    case power             = 0x0030
    case brightnessUp      = 0x006F
    case brightnessDown    = 0x0070
    case fastForward       = 0x00B3
    case rewind            = 0x00B4
    case scanNextTrack     = 0x00B5
    case scanPreviousTrack = 0x00B6
    case stop              = 0x00B7
    case playPause         = 0x00CD
    case mute              = 0x00E2
    case volumeUp          = 0x00E9
    case volumeDown        = 0x00EA
    /// AL Task/Project Manager (0x01A2), mapped by Linux `hid-input` to `KEY_APPSELECT` (580)
    /// and Android `Generic.kl` to `KEYCODE_APP_SWITCH` (native Overview / Recent Apps screen).
    case alAppSelect       = 0x01A2
    case acHome            = 0x0223
    case acBack            = 0x0224
    /// Apple Globe / Fn modifier key (`kHIDUsage_Csmr_ACKeyboardLayoutSelect`),
    /// used on iPadOS for Globe+Up (App Switcher), Globe+H (Home), etc.
    case acKeyboardLayoutSelect = 0x029D
}

/// 2-byte little-endian Consumer Control input report matching Report ID 5.
public struct ConsumerReport: Sendable, Equatable {
    public var usage: ConsumerUsage

    public static let released = ConsumerReport(usage: .none)

    public init(usage: ConsumerUsage = .none) {
        self.usage = usage
    }

    public var encoded: Data {
        let raw = usage.rawValue
        return Data([
            UInt8(raw & 0xFF),
            UInt8(raw >> 8)
        ])
    }
}
