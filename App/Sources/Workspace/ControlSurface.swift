import BLEHIDOpenCore
import SwiftUI

/// Registry of pluggable remote control surfaces rendered on Layer 0 (the full-screen canvas).
///
/// Adding a new simulated Bluetooth peripheral (e.g. numpad, drawing tablet, macro deck)
/// only requires registering a case here, declaring its required HID capabilities, and
/// providing its SwiftUI surface view.
enum ControlSurfaceKind: String, CaseIterable, Identifiable, Sendable {
    case combo
    case comboLandscape
    case airMouse
    case airMouseLandscape
    case mediaPresenter
    case creativeDial
    case iPadWorkspace
    case androidTabletWorkspace
    case androidTVRemote
    case gamepadXbox
    case gamepadSwitch
    case gamepadJoyConLeft
    case gamepadJoyConRight
    case gamepadPSP

    var id: String { rawValue }

    init(legacyRawValue: String) {
        if let exact = ControlSurfaceKind(rawValue: legacyRawValue) {
            self = exact
        } else if legacyRawValue == "gamepad" {
            self = .gamepadXbox
        } else {
            self = .combo
        }
    }

    var isGamepadConsole: Bool {
        switch self {
        case .gamepadXbox, .gamepadSwitch, .gamepadJoyConLeft, .gamepadJoyConRight, .gamepadPSP: return true
        default: return false
        }
    }

    var isAirMouseSurface: Bool {
        self == .airMouse || self == .airMouseLandscape
    }

    var title: String {
        switch self {
        case .combo: return AppL10n.tr("键鼠一体")
        case .comboLandscape: return AppL10n.tr("键鼠横屏")
        case .airMouse: return AppL10n.tr("飞行键鼠")
        case .airMouseLandscape: return AppL10n.tr("飞鼠横屏")
        case .mediaPresenter: return AppL10n.tr("影音演示")
        case .creativeDial: return AppL10n.tr("创意旋钮")
        case .iPadWorkspace: return AppL10n.tr("iPad 随行台")
        case .androidTabletWorkspace: return AppL10n.tr("Android 平板")
        case .androidTVRemote: return "Android TV"
        case .gamepadXbox: return AppL10n.tr("Xbox 手柄")
        case .gamepadSwitch: return AppL10n.tr("Switch 手柄")
        case .gamepadJoyConLeft: return "Joy-Con L"
        case .gamepadJoyConRight: return "Joy-Con R"
        case .gamepadPSP: return AppL10n.tr("PSP 手柄")
        }
    }

    var shortSubtitle: String {
        switch self {
        case .combo: return AppL10n.tr("竖屏 · 触控板")
        case .comboLandscape: return AppL10n.tr("横屏 · 宽屏触控")
        case .airMouse: return AppL10n.tr("竖屏 · 体感空鼠")
        case .airMouseLandscape: return AppL10n.tr("横屏 · 横握空鼠")
        case .mediaPresenter: return AppL10n.tr("PPT · 影音 · 旋钮")
        case .creativeDial: return AppL10n.tr("Taptic 旋钮 · 剪辑缩放")
        case .iPadWorkspace: return AppL10n.tr("聚焦 · 主屏 · 触控")
        case .androidTabletWorkspace: return AppL10n.tr("三大金刚键 · 触控")
        case .androidTVRemote: return AppL10n.tr("客厅大十字 · 音量")
        case .gamepadXbox: return AppL10n.tr("Series X|S · 横屏")
        case .gamepadSwitch: return AppL10n.tr("双 Joy-Con · 横屏")
        case .gamepadJoyConLeft: return AppL10n.tr("左单柄蓝 · 横竖")
        case .gamepadJoyConRight: return AppL10n.tr("右单柄红 · 横竖")
        case .gamepadPSP: return AppL10n.tr("PSP-3000 · 横屏")
        }
    }

    var systemImage: String {
        switch self {
        case .combo, .comboLandscape: return "rectangle.and.hand.point.up.left.filled"
        case .airMouse, .airMouseLandscape: return "scope"
        case .mediaPresenter: return "play.tv"
        case .creativeDial: return "dial.high.fill"
        case .iPadWorkspace: return "ipad.landscape"
        case .androidTabletWorkspace: return "apps.ipad.landscape"
        case .androidTVRemote: return "tv"
        case .gamepadXbox: return "gamecontroller.fill"
        case .gamepadSwitch: return "gamecontroller.fill"
        case .gamepadJoyConLeft: return "l.joystick.tilt.left.fill"
        case .gamepadJoyConRight: return "r.joystick.tilt.right.fill"
        case .gamepadPSP: return "gamecontroller"
        }
    }

    var accentColor: Color {
        switch self {
        case .combo: return .blue
        case .comboLandscape: return .indigo
        case .airMouse: return .cyan
        case .airMouseLandscape: return .teal
        case .mediaPresenter: return .orange
        case .creativeDial: return .mint
        case .iPadWorkspace: return .purple
        case .androidTabletWorkspace: return .green
        case .androidTVRemote: return .pink
        case .gamepadXbox: return Color(red: 0.09, green: 0.65, blue: 0.14)
        case .gamepadSwitch: return Color(red: 0.96, green: 0.28, blue: 0.26)
        case .gamepadJoyConLeft: return Color(red: 0.04, green: 0.72, blue: 0.90)
        case .gamepadJoyConRight: return Color(red: 0.99, green: 0.25, blue: 0.20)
        case .gamepadPSP: return .indigo
        }
    }

    var requiredCapabilities: HIDCapabilities {
        switch self {
        case .combo, .comboLandscape, .creativeDial, .iPadWorkspace, .androidTabletWorkspace: return [.mouse, .keyboard]
        case .airMouse, .airMouseLandscape: return [.mouse, .keyboard]
        case .mediaPresenter: return [.consumerMedia]
        case .androidTVRemote: return [.keyboard, .consumerMedia]
        case .gamepadXbox, .gamepadSwitch, .gamepadJoyConLeft, .gamepadJoyConRight, .gamepadPSP: return [.gamepad]
        }
    }

    var showsPointerSensitivityControl: Bool {
        self == .combo || self == .comboLandscape || self == .creativeDial || self == .iPadWorkspace || self == .androidTabletWorkspace
    }

    func isSupported(by capabilities: HIDCapabilities) -> Bool {
        capabilities.isSuperset(of: requiredCapabilities)
    }
}

enum ControlCenterDestination: String, Identifiable {
    case connections
    case panels
    case settings

    var id: String { rawValue }
}
