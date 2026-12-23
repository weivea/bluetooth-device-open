import Foundation

/// 5-byte pure absolute pointer HID input report matching Report ID 8 (0...32767 screen space).
///
/// Layout:
/// - Byte 0: Reserved dummy Button 8 byte (always 0x00; satisfies Windows `mouhid.sys` `Buttons > 0`
///   without colliding with Report ID 1's Buttons 1..3 on macOS `IOHIDEventDriver`)
/// - Bytes 1..2: Absolute X (UInt16 LE, 0 = left edge, 16384 = center, 32767 = right edge)
/// - Bytes 3..4: Absolute Y (UInt16 LE, 0 = top edge, 16384 = center, 32767 = bottom edge)
///
/// All mouse buttons, drag motion, and scroll wheel route exclusively through Report ID 1
/// (Relative Mouse), while Report ID 8 handles acceleration-free point-and-shoot positioning.
public struct AbsoluteMouseReport: Sendable, Equatable {
    public static let maxCoordinate: UInt16 = 32_767
    public static let centerCoordinate: UInt16 = 16_384

    public var x: UInt16
    public var y: UInt16

    public static let centered = AbsoluteMouseReport()

    public init(
        x: UInt16 = AbsoluteMouseReport.centerCoordinate,
        y: UInt16 = AbsoluteMouseReport.centerCoordinate
    ) {
        self.x = min(x, Self.maxCoordinate)
        self.y = min(y, Self.maxCoordinate)
    }

    public init(normalizedX: Double, normalizedY: Double) {
        self.init(
            x: Self.encodeNormalized(normalizedX),
            y: Self.encodeNormalized(normalizedY)
        )
    }

    /// 5-byte Report Protocol payload: [0x00, xLo, xHi, yLo, yHi].
    public var encoded: Data {
        Data([
            0x00,
            UInt8(x & 0xFF),
            UInt8(x >> 8),
            UInt8(y & 0xFF),
            UInt8(y >> 8)
        ])
    }

    /// Maps normalized screen coordinate `[0.0, 1.0]` into `0...32767`.
    public static func encodeNormalized(_ value: Double) -> UInt16 {
        guard value.isFinite else { return centerCoordinate }
        let clamped = max(0.0, min(1.0, value))
        return UInt16((clamped * Double(maxCoordinate)).rounded())
    }
}
