import BLEHIDCore
import SwiftUI

/// Registry of pluggable remote control surfaces rendered on Layer 0 (the full-screen canvas).
///
/// Adding a new simulated Bluetooth peripheral (e.g. numpad, drawing tablet, macro deck)
/// only requires registering a case here, declaring its required HID capabilities, and
/// providing its SwiftUI surface view.
enum ControlSurfaceKind: String, CaseIterable, Identifiable, Sendable {
    case combo
    case airMouse
    case mediaPresenter
    case gamepadXbox
    case gamepadSwitch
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
        case .gamepadXbox, .gamepadSwitch, .gamepadPSP: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .combo: return "键鼠一体"
        case .airMouse: return "飞行键鼠"
        case .mediaPresenter: return "影音演示"
        case .gamepadXbox: return "Xbox 手柄"
        case .gamepadSwitch: return "Switch 手柄"
        case .gamepadPSP: return "PSP 手柄"
        }
    }

    var shortSubtitle: String {
        switch self {
        case .combo: return "触控板 · 悬浮全键盘"
        case .airMouse: return "体感指哪打哪 · 键盘"
        case .mediaPresenter: return "影音 · PPT翻页"
        case .gamepadXbox: return "Series X|S · 横屏"
        case .gamepadSwitch: return "双 Joy-Con · 横屏"
        case .gamepadPSP: return "PSP-3000 · 横屏"
        }
    }

    var systemImage: String {
        switch self {
        case .combo: return "rectangle.and.hand.point.up.left.filled"
        case .airMouse: return "scope"
        case .mediaPresenter: return "play.tv"
        case .gamepadXbox: return "gamecontroller.fill"
        case .gamepadSwitch: return "gamecontroller.fill"
        case .gamepadPSP: return "gamecontroller"
        }
    }

    var accentColor: Color {
        switch self {
        case .combo: return .blue
        case .airMouse: return .cyan
        case .mediaPresenter: return .orange
        case .gamepadXbox: return Color(red: 0.09, green: 0.65, blue: 0.14)
        case .gamepadSwitch: return Color(red: 0.96, green: 0.28, blue: 0.26)
        case .gamepadPSP: return .indigo
        }
    }

    var requiredCapabilities: HIDCapabilities {
        switch self {
        case .combo: return [.mouse, .keyboard]
        case .airMouse: return [.mouse, .keyboard]
        case .mediaPresenter: return [.consumerMedia]
        case .gamepadXbox, .gamepadSwitch, .gamepadPSP: return [.gamepad]
        }
    }

    var showsPointerSensitivityControl: Bool {
        self == .combo
    }

    func isSupported(by capabilities: HIDCapabilities) -> Bool {
        capabilities.isSuperset(of: requiredCapabilities)
    }
}

enum ControlCenterDestination: String, Identifiable {
    case connections
    case settings

    var id: String { rawValue }
}
