import Foundation

/// Which physical Nintendo Switch Joy-Con half a single-Joy-Con layout represents.
public enum JoyConSide: String, CaseIterable, Codable, Hashable, Sendable {
    case left
    case right
}

/// Output HID stick channel for a standalone Joy-Con controller.
///
/// Especially useful for Joy-Con (R): when held horizontally as a standalone 1P/2P controller,
/// games expect the primary Left Stick (`LS`/`L3`); when held vertically as the right half in a
/// Switch emulator (Ryujinx / Yuzu / Eden), emulators often bind Right Joy-Con to `RS`/`R3`.
public enum JoyConStickChannel: String, CaseIterable, Codable, Hashable, Sendable {
    case auto
    case leftStick
    case rightStick

    public var title: String {
        switch self {
        case .auto: return CoreL10n.tr("自动（横握左轴 / 竖握右轴）")
        case .leftStick: return CoreL10n.tr("固定输出左摇杆（LS / L3）")
        case .rightStick: return CoreL10n.tr("固定输出右摇杆（RS / R3）")
        }
    }

    public var shortLabel: String {
        switch self {
        case .auto: return CoreL10n.tr("自动轴")
        case .leftStick: return CoreL10n.tr("左摇杆")
        case .rightStick: return CoreL10n.tr("右摇杆")
        }
    }

    public func resolvedUsesRightStick(side: JoyConSide, isHorizontal: Bool) -> Bool {
        switch self {
        case .leftStick:
            return false
        case .rightStick:
            return true
        case .auto:
            guard side == .right else { return false }
            return !isHorizontal
        }
    }
}

/// Logical HID channel assigned to each of the 4 shoulder/rail controls on a single Joy-Con
/// (`SL`, `SR`, `L`/`R`, `ZL`/`ZR`) so all 4 are 100% mutually distinct on standard HID gamepads.
public enum JoyConShoulderOutput: Hashable, Sendable {
    case button(GamepadButtons)
    case leftTrigger
    case rightTrigger
}

/// Collision-free 4-to-4 shoulder & rail mapping for standalone Joy-Con (L) and Joy-Con (R).
public struct JoyConShoulderMapping: Equatable, Sendable {
    public let sl: JoyConShoulderOutput
    public let sr: JoyConShoulderOutput
    public let outerShoulder: JoyConShoulderOutput
    public let outerTrigger: JoyConShoulderOutput

    public static func mapping(for side: JoyConSide) -> JoyConShoulderMapping {
        switch side {
        case .left:
            return JoyConShoulderMapping(
                sl: .button(.leftShoulder),
                sr: .button(.rightShoulder),
                outerShoulder: .rightTrigger,
                outerTrigger: .leftTrigger
            )
        case .right:
            return JoyConShoulderMapping(
                sl: .button(.leftShoulder),
                sr: .button(.rightShoulder),
                outerShoulder: .leftTrigger,
                outerTrigger: .rightTrigger
            )
        }
    }

    public var allOutputs: [JoyConShoulderOutput] {
        [sl, sr, outerShoulder, outerTrigger]
    }
}

/// Coordinate transformation applied to on-screen Joy-Con thumbstick input `(x, y)`
/// (`x: -1 left ... +1 right`, `y: -1 up ... +1 down`) before encoding into HID stick reports.
public enum JoyConStickAxisMode: String, CaseIterable, Codable, Hashable, Sendable {
    /// Direct screen-aligned axes `(x, y)`. Matches Pro Controller / standard PC / SDL mapping.
    case screenAligned

    /// Compensates Switch emulator (`JoyconLeft` / `JoyconRight`) sideways 90° stick rotation:
    /// - Vertical (portrait): passes `(x, y)` unchanged (already aligned with upright Joy-Con).
    /// - Horizontal (landscape):
    ///   - Joy-Con (L) rotated 90° CCW in hand -> pre-rotates 90° CW: `(outX = -y, outY = x)`.
    ///   - Joy-Con (R) rotated 90° CW in hand  -> pre-rotates 90° CCW: `(outX = y, outY = -x)`.
    case switchSideways

    /// Inverts Y axis only `(x, -y)`.
    case invertY

    /// Inverts both X and Y axes `(-x, -y)` (180° flip).
    case invertXY

    public var title: String {
        switch self {
        case .screenAligned: return CoreL10n.tr("屏幕直出（标准 / Pro 模式）")
        case .switchSideways: return CoreL10n.tr("Switch 单柄横握 90° 补偿")
        case .invertY: return CoreL10n.tr("仅反转上下（反 Y）")
        case .invertXY: return CoreL10n.tr("上下左右全反转（180°）")
        }
    }

    public var shortLabel: String {
        switch self {
        case .screenAligned: return CoreL10n.tr("轴:标准")
        case .switchSideways: return CoreL10n.tr("轴:横握90°")
        case .invertY: return CoreL10n.tr("轴:反Y")
        case .invertXY: return CoreL10n.tr("轴:全反")
        }
    }

    public func transform(
        x: Double,
        y: Double,
        side: JoyConSide,
        isHorizontal: Bool
    ) -> (x: Double, y: Double) {
        let cx = max(-1.0, min(1.0, x.isFinite ? x : 0))
        let cy = max(-1.0, min(1.0, y.isFinite ? y : 0))

        switch self {
        case .screenAligned:
            return (cx, cy)

        case .switchSideways:
            guard isHorizontal else { return (cx, cy) }
            switch side {
            case .left:
                return (-cy, cx)
            case .right:
                return (cy, -cx)
            }

        case .invertY:
            return (cx, -cy)

        case .invertXY:
            return (-cx, -cy)
        }
    }
}

/// Interface orientation abstraction for pure, testable CoreMotion gamepad kinematics.
public enum GamepadMotionOrientation: Sendable, Equatable {
    case portrait
    case landscapeRight
    case landscapeLeft
}

/// Pure right-hand-rule CoreMotion axis projection into HID Gamepad coordinates
/// (`+X = right`, `-Y = up`, `+Y = down`).
public enum GamepadMotionKinematics {
    public static func gyroAimRawAxes(
        rotationRateX rx: Double,
        rotationRateY ry: Double,
        orientation: GamepadMotionOrientation
    ) -> (yaw: Double, pitch: Double) {
        switch orientation {
        case .landscapeRight:
            return (-rx, -ry)
        case .landscapeLeft:
            return (rx, ry)
        case .portrait:
            return (-ry, rx)
        }
    }

    public static func tiltSteerRawX(
        gravityX gx: Double,
        gravityY gy: Double,
        orientation: GamepadMotionOrientation
    ) -> Double {
        switch orientation {
        case .landscapeRight:
            return -gy
        case .landscapeLeft:
            return gy
        case .portrait:
            return gx
        }
    }
}
