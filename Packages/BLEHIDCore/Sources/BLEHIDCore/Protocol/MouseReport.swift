import Foundation

/// Bitmask of standard 3-button HID mouse buttons.
public struct MouseButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue & 0x07
    }

    public static let left = MouseButtons(rawValue: 1 << 0)
    public static let right = MouseButtons(rawValue: 1 << 1)
    public static let middle = MouseButtons(rawValue: 1 << 2)
}

/// 5-byte relative mouse HID input report matching Report ID 1.
public struct MouseReport: Sendable, Equatable {
    public var buttons: MouseButtons
    public var deltaX: Int8
    public var deltaY: Int8
    public var wheel: Int8
    public var pan: Int8

    public static let neutral = MouseReport()

    public init(
        buttons: MouseButtons = [],
        deltaX: Int8 = 0,
        deltaY: Int8 = 0,
        wheel: Int8 = 0,
        pan: Int8 = 0
    ) {
        self.buttons = buttons
        self.deltaX = Self.clampInt8(deltaX)
        self.deltaY = Self.clampInt8(deltaY)
        self.wheel = Self.clampInt8(wheel)
        self.pan = Self.clampInt8(pan)
    }

    /// 5-byte Report Protocol payload: [buttons, dx, dy, wheel, acPan].
    public var encoded: Data {
        Data([
            buttons.rawValue,
            UInt8(bitPattern: deltaX),
            UInt8(bitPattern: deltaY),
            UInt8(bitPattern: wheel),
            UInt8(bitPattern: pan)
        ])
    }

    /// 3-byte Boot Protocol Mouse payload (USB HID 1.11 Appendix B.2): [buttons, dx, dy].
    public var bootEncoded: Data {
        Data([
            buttons.rawValue,
            UInt8(bitPattern: deltaX),
            UInt8(bitPattern: deltaY)
        ])
    }

    public var hasMotion: Bool {
        deltaX != 0 || deltaY != 0 || wheel != 0 || pan != 0
    }

    /// Clamps a floating-point delta into USB HID's symmetric signed range [-127, 127].
    public static func clampDelta(_ value: Double) -> Int8 {
        guard value.isFinite else { return 0 }
        let rounded = Int(value.rounded(.towardZero))
        return Int8(max(-127, min(127, rounded)))
    }

    /// Clamps a saturating sum of two deltas into [-127, 127].
    public static func saturatingAdd(_ lhs: Int8, _ rhs: Int8) -> Int8 {
        let sum = Int(lhs) + Int(rhs)
        return Int8(max(-127, min(127, sum)))
    }

    private static func clampInt8(_ value: Int8) -> Int8 {
        value == .min ? -127 : value
    }
}
