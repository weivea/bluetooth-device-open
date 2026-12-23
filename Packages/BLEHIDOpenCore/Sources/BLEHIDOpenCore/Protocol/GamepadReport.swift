import Foundation

/// Exact Xbox Wireless Controller (Model 1914 / Series X|S) BLE HID button bitmask
/// matching Windows XInput, macOS `GCController`, SDL2, Ryujinx, Yuzu, PPSSPP, and Steam.
///
/// Unused gap bits (bits 2, 5, 8, 9, 15) are intentionally preserved from the real
/// Xbox 1914 HID descriptor so every OS and emulator auto-maps buttons without remapping:
/// - bit  0 (0x0001): A / South (Switch B, PSP ×)
/// - bit  1 (0x0002): B / East  (Switch A, PSP ○)
/// - bit  3 (0x0008): X / West  (Switch Y, PSP □)
/// - bit  4 (0x0010): Y / North (Switch X, PSP △)
/// - bit  6 (0x0040): LB / L1   (Switch L, PSP L)
/// - bit  7 (0x0080): RB / R1   (Switch R, PSP R)
/// - bit 10 (0x0400): View / Select (Switch -)
/// - bit 11 (0x0800): Menu / Start  (Switch +)
/// - bit 12 (0x1000): Guide / Home  (Switch Home, PSP PS)
/// - bit 13 (0x2000): Left Stick Click (L3)
/// - bit 14 (0x4000): Right Stick Click (R3)
public struct GamepadButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue & 0x7FFF
    }

    public static let south         = GamepadButtons(rawValue: 0x0001) // bit 0:  Xbox A / Switch B / PSP ×
    public static let east          = GamepadButtons(rawValue: 0x0002) // bit 1:  Xbox B / Switch A / PSP ○
    public static let west          = GamepadButtons(rawValue: 0x0008) // bit 3:  Xbox X / Switch Y / PSP □
    public static let north         = GamepadButtons(rawValue: 0x0010) // bit 4:  Xbox Y / Switch X / PSP △
    public static let leftShoulder  = GamepadButtons(rawValue: 0x0040) // bit 6:  Xbox LB / Switch L / PSP L
    public static let rightShoulder = GamepadButtons(rawValue: 0x0080) // bit 7:  Xbox RB / Switch R / PSP R
    public static let select        = GamepadButtons(rawValue: 0x0400) // bit 10: Xbox View / Switch - / PSP SELECT
    public static let start         = GamepadButtons(rawValue: 0x0800) // bit 11: Xbox Menu / Switch + / PSP START
    public static let home          = GamepadButtons(rawValue: 0x1000) // bit 12: Xbox Guide / Switch Home / PSP PS
    public static let leftThumb     = GamepadButtons(rawValue: 0x2000) // bit 13: L3
    public static let rightThumb    = GamepadButtons(rawValue: 0x4000) // bit 14: R3
}

/// Xbox Series X 1914 BLE Hat Switch encoding:
/// `0` = centered (Null State), `1...8` = clockwise from North (0°...315° in 45° steps).
public enum GamepadHatDirection: UInt8, Sendable, Hashable, CaseIterable {
    case centered  = 0
    case up        = 1
    case upRight   = 2
    case right     = 3
    case downRight = 4
    case down      = 5
    case downLeft  = 6
    case left      = 7
    case upLeft    = 8

    /// Maps a normalized 2D vector (`dx` right-positive, `dy` down-positive) into the 1...8 hat encoding.
    public init(dx: Double, dy: Double, deadzone: Double = 0.25) {
        guard dx.isFinite, dy.isFinite else {
            self = .centered
            return
        }
        guard hypot(dx, dy) >= deadzone else {
            self = .centered
            return
        }
        let radians = atan2(dx, -dy)
        let degrees = radians * 180.0 / .pi
        let normalized = degrees < 0 ? (degrees + 360.0) : degrees
        let octant = Int(((normalized + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0)
        self = GamepadHatDirection(rawValue: UInt8(octant + 1)) ?? .centered
    }
}

/// 16-byte Xbox Series X (Model 1914) BLE HID Gamepad input report.
///
/// Exact wire layout (little-endian):
/// - Bytes  0..1 : Left Stick X  (`uint16`, `0...65535`, center `0x8000`)
/// - Bytes  2..3 : Left Stick Y  (`uint16`, `0...65535`, center `0x8000`)
/// - Bytes  4..5 : Right Stick X (`uint16`, `0...65535`, center `0x8000`)
/// - Bytes  6..7 : Right Stick Y (`uint16`, `0...65535`, center `0x8000`)
/// - Bytes  8..9 : Left Trigger / Brake (`10-bit uint16`, `0...1023`, upper 6 bits 0)
/// - Bytes 10..11: Right Trigger / Accelerator (`10-bit uint16`, `0...1023`, upper 6 bits 0)
/// - Byte  12    : Hat Switch (low 4 bits: `0` centered, `1...8` directions; high 4 bits 0)
/// - Bytes 13..14: 15-bit Xbox button bitmask (`uint16` LE, bit 15 padding 0)
/// - Byte  15    : Share / Capture button (bit 0 = Consumer Record `0x00B2`; bits 1..7 padding 0)
public struct GamepadReport: Sendable, Equatable {
    public static let axisCenter: UInt16 = 0x8000
    public static let triggerMax: UInt16 = 1023

    public var leftX: UInt16
    public var leftY: UInt16
    public var rightX: UInt16
    public var rightY: UInt16
    public var leftTrigger: UInt16
    public var rightTrigger: UInt16
    public var hat: GamepadHatDirection
    public var buttons: GamepadButtons
    public var sharePressed: Bool

    public static let neutral = GamepadReport()

    public init(
        leftX: UInt16 = axisCenter,
        leftY: UInt16 = axisCenter,
        rightX: UInt16 = axisCenter,
        rightY: UInt16 = axisCenter,
        leftTrigger: UInt16 = 0,
        rightTrigger: UInt16 = 0,
        hat: GamepadHatDirection = .centered,
        buttons: GamepadButtons = [],
        sharePressed: Bool = false
    ) {
        self.leftX = leftX
        self.leftY = leftY
        self.rightX = rightX
        self.rightY = rightY
        self.leftTrigger = min(leftTrigger, Self.triggerMax)
        self.rightTrigger = min(rightTrigger, Self.triggerMax)
        self.hat = hat
        self.buttons = buttons
        self.sharePressed = sharePressed
    }

    public var isLeftTriggerPressed: Bool {
        leftTrigger >= 128
    }

    public var isRightTriggerPressed: Bool {
        rightTrigger >= 128
    }

    public var encoded: Data {
        encoded(format: .xbox1914)
    }

    public func encoded(format: GamepadWireFormat) -> Data {
        switch format {
        case .xbox1914:
            return encodedXbox1914
        case .sdlStandard:
            return encodedSDLStandard
        }
    }

    /// 16-byte Xbox Series X (Model 1914) BLE wire layout.
    public var encodedXbox1914: Data {
        let lt = leftTrigger & 0x03FF
        let rt = rightTrigger & 0x03FF
        let btn = buttons.rawValue & 0x7FFF
        return Data([
            UInt8(leftX & 0xFF), UInt8(leftX >> 8),
            UInt8(leftY & 0xFF), UInt8(leftY >> 8),
            UInt8(rightX & 0xFF), UInt8(rightX >> 8),
            UInt8(rightY & 0xFF), UInt8(rightY >> 8),
            UInt8(lt & 0xFF), UInt8(lt >> 8),
            UInt8(rt & 0xFF), UInt8(rt >> 8),
            hat.rawValue & 0x0F,
            UInt8(btn & 0xFF), UInt8(btn >> 8),
            sharePressed ? 0x01 : 0x00
        ])
    }

    /// 15-byte collision-free Standard HID Gamepad wire layout aligned 1:1 with SDL3 / lichii / Windows WGI & DirectInput.
    ///
    /// Wire layout (little-endian):
    /// - Bytes  0..1 : Left Stick X  (`0x01:0x30 X`,  `0...65535`, center `0x8000`) -> Axis 0
    /// - Bytes  2..3 : Left Stick Y  (`0x01:0x31 Y`,  `0...65535`, center `0x8000`) -> Axis 1
    /// - Bytes  4..5 : Right Stick X (`0x01:0x32 Z`,  `0...65535`, center `0x8000`) -> Axis 2
    /// - Bytes  6..7 : Right Stick Y (`0x01:0x35 Rz`, `0...65535`, center `0x8000`) -> Axis 3
    /// - Bytes  8..9 : Left Trigger  (`0x01:0x33 Rx`, `0...65535`, rest `0`)        -> Axis 4
    /// - Bytes 10..11: Right Trigger (`0x01:0x34 Ry`, `0...65535`, rest `0`)        -> Axis 5
    /// - Byte  12    : Hat Switch (`0x01:0x39`, low 4 bits `0=center, 1..8=clockwise`)
    /// - Bytes 13..14: 16 contiguous buttons (`uint16` LE) in exact `SDL_GamepadButton` 0...15 order
    public var encodedSDLStandard: Data {
        let lt16 = UInt16((UInt32(leftTrigger) * 65535) / UInt32(Self.triggerMax))
        let rt16 = UInt16((UInt32(rightTrigger) * 65535) / UInt32(Self.triggerMax))

        var sdlMask: UInt16 = 0
        if buttons.contains(.south)         { sdlMask |= (1 << 0) }  // SDL_GAMEPAD_BUTTON_SOUTH (Switch B / Xbox A)
        if buttons.contains(.east)          { sdlMask |= (1 << 1) }  // SDL_GAMEPAD_BUTTON_EAST  (Switch A / Xbox B)
        if buttons.contains(.west)          { sdlMask |= (1 << 2) }  // SDL_GAMEPAD_BUTTON_WEST  (Switch Y / Xbox X)
        if buttons.contains(.north)         { sdlMask |= (1 << 3) }  // SDL_GAMEPAD_BUTTON_NORTH (Switch X / Xbox Y)
        if buttons.contains(.select)        { sdlMask |= (1 << 4) }  // SDL_GAMEPAD_BUTTON_BACK  (Switch - / View)
        if buttons.contains(.home)          { sdlMask |= (1 << 5) }  // SDL_GAMEPAD_BUTTON_GUIDE (Home / Guide)
        if buttons.contains(.start)         { sdlMask |= (1 << 6) }  // SDL_GAMEPAD_BUTTON_START (Switch + / Menu)
        if buttons.contains(.leftThumb)     { sdlMask |= (1 << 7) }  // SDL_GAMEPAD_BUTTON_LEFT_STICK (L3)
        if buttons.contains(.rightThumb)    { sdlMask |= (1 << 8) }  // SDL_GAMEPAD_BUTTON_RIGHT_STICK (R3)
        if buttons.contains(.leftShoulder)  { sdlMask |= (1 << 9) }  // SDL_GAMEPAD_BUTTON_LEFT_SHOULDER (L / LB)
        if buttons.contains(.rightShoulder) { sdlMask |= (1 << 10) } // SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER (R / RB)
        // Mirror Hat Switch directions into SDL D-Pad buttons 11..14 so both hat-based and
        // button-based SDL fallback mappings (e.g. Eden/lichii on generic HID) work out of the box.
        switch hat {
        case .up:        sdlMask |= (1 << 11)
        case .upRight:   sdlMask |= (1 << 11) | (1 << 14)
        case .right:     sdlMask |= (1 << 14)
        case .downRight: sdlMask |= (1 << 12) | (1 << 14)
        case .down:      sdlMask |= (1 << 12)
        case .downLeft:  sdlMask |= (1 << 12) | (1 << 13)
        case .left:      sdlMask |= (1 << 13)
        case .upLeft:    sdlMask |= (1 << 11) | (1 << 13)
        case .centered:  break
        }
        if sharePressed                     { sdlMask |= (1 << 15) } // SDL_GAMEPAD_BUTTON_MISC1 (Capture / Share)

        return Data([
            UInt8(leftX & 0xFF), UInt8(leftX >> 8),
            UInt8(leftY & 0xFF), UInt8(leftY >> 8),
            UInt8(rightX & 0xFF), UInt8(rightX >> 8),
            UInt8(rightY & 0xFF), UInt8(rightY >> 8),
            UInt8(lt16 & 0xFF), UInt8(lt16 >> 8),
            UInt8(rt16 & 0xFF), UInt8(rt16 >> 8),
            hat.rawValue & 0x0F,
            UInt8(sdlMask & 0xFF), UInt8(sdlMask >> 8)
        ])
    }

    /// Maps normalized stick coordinate `[-1.0, 1.0]` to unsigned 16-bit `[0, 65535]` with `0.0 -> 0x8000`.
    public static func encodeAxis(_ normalized: Double) -> UInt16 {
        guard normalized.isFinite else { return axisCenter }
        let clamped = max(-1.0, min(1.0, normalized))
        if clamped == 0 { return axisCenter }
        if clamped > 0 {
            let scaled = Double(axisCenter) + clamped * Double(UInt16.max - axisCenter)
            return UInt16(min(Double(UInt16.max), scaled.rounded()))
        } else {
            let scaled = Double(axisCenter) + clamped * Double(axisCenter)
            return UInt16(max(0.0, scaled.rounded()))
        }
    }

    /// Maps normalized trigger depression `[0.0, 1.0]` to 10-bit unsigned `[0, 1023]`.
    public static func encodeTrigger(_ normalized: Double) -> UInt16 {
        guard normalized.isFinite else { return 0 }
        let clamped = max(0.0, min(1.0, normalized))
        return UInt16((clamped * Double(triggerMax)).rounded())
    }
}

/// Dual-motor vibration command received from a host via the 8-byte Xbox PID Set Effect Output Report
/// (Report ID 0x03 in Xbox Series X mode, or Report ID 0x07 in Universal Composite mode).
///
/// Xbox PID Output Report wire layout (8 bytes):
/// - Byte 0: `dcEnableActuators` (bit 0 = right/weak, bit 1 = left/strong, bit 2 = RT, bit 3 = LT)
/// - Byte 1: `leftTriggerMagnitude` (0...100)
/// - Byte 2: `rightTriggerMagnitude` (0...100)
/// - Byte 3: `weakMotorMagnitude` (0...100, high-frequency right motor)
/// - Byte 4: `strongMotorMagnitude` (0...100, low-frequency left motor)
/// - Byte 5: `duration` in 10ms units (0 = default 250ms)
/// - Byte 6: `startDelay` in 10ms units
/// - Byte 7: `loopCount` (0 = play once)
public struct GamepadRumbleCommand: Sendable, Equatable {
    public let leftMotor: UInt8
    public let rightMotor: UInt8
    public let durationMilliseconds: Int
    public let repeatCount: Int

    public init(leftMotor: UInt8, rightMotor: UInt8, durationMilliseconds: Int = 250, repeatCount: Int = 1) {
        self.leftMotor = leftMotor
        self.rightMotor = rightMotor
        self.durationMilliseconds = max(20, min(5000, durationMilliseconds))
        self.repeatCount = max(1, min(10, repeatCount))
    }

    public init?(data: Data) {
        guard !data.isEmpty else { return nil }
        let bytes = Array(data)

        // 8-byte standard Xbox Series X PID Set Effect Output Report
        if bytes.count >= 8 {
            let enableMask = bytes[0] & 0x0F
            guard enableMask != 0 else {
                self.init(leftMotor: 0, rightMotor: 0, durationMilliseconds: 20, repeatCount: 1)
                return
            }
            let ltMag = (enableMask & 0x08) != 0 ? bytes[1] : 0
            let rtMag = (enableMask & 0x04) != 0 ? bytes[2] : 0
            let weakMag = (enableMask & 0x01) != 0 ? bytes[3] : 0
            let strongMag = (enableMask & 0x02) != 0 ? bytes[4] : 0

            let leftCombined = max(strongMag, ltMag)
            let rightCombined = max(weakMag, rtMag)
            let leftScaled = UInt8(min(255, (Int(leftCombined) * 255) / 100))
            let rightScaled = UInt8(min(255, (Int(rightCombined) * 255) / 100))

            let durationMs = bytes[5] == 0 ? 250 : Int(bytes[5]) * 10
            let repeats = max(1, Int(bytes[7]) + (bytes[7] == 0 ? 1 : 0))
            self.init(leftMotor: leftScaled, rightMotor: rightScaled, durationMilliseconds: durationMs, repeatCount: repeats)
            return
        }

        // Fallback for compact 1..4 byte rumble payloads
        let left = bytes[0]
        let right = bytes.count > 1 ? bytes[1] : left
        let rawDuration = bytes.count > 2 ? Int(bytes[2]) : 0
        let durationMs = rawDuration == 0 ? 250 : rawDuration * 10
        let repeats = bytes.count > 3 ? max(1, Int(bytes[3])) : 1
        self.init(leftMotor: left, rightMotor: right, durationMilliseconds: durationMs, repeatCount: repeats)
    }

    public var isStopped: Bool {
        leftMotor == 0 && rightMotor == 0
    }
}
