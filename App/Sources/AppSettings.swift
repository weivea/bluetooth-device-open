import BLEHIDOpenCore
import Combine
import Foundation

@MainActor
final class HostAliasStore: ObservableObject {
    private static let storageKey = "settings.hostAliases"

    @Published private var aliases: [String: String]

    init() {
        aliases = UserDefaults.standard.dictionary(forKey: Self.storageKey) as? [String: String] ?? [:]
    }

    func alias(for id: UUID) -> String? {
        aliases[id.uuidString]
    }

    func setAlias(_ name: String, for id: UUID) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            aliases.removeValue(forKey: id.uuidString)
        } else {
            aliases[id.uuidString] = trimmed
        }
        UserDefaults.standard.set(aliases, forKey: Self.storageKey)
    }

    func displayName(for id: UUID, fallbackName: String?) -> String {
        if let custom = aliases[id.uuidString], !custom.isEmpty {
            return custom
        }
        if let fallbackName, !fallbackName.isEmpty {
            return fallbackName
        }
        return "Host \(String(id.uuidString.prefix(8)))"
    }
}

extension HostDeviceType {
    var displayName: String {
        switch self {
        case .macOS: return "macOS (⌘)"
        case .iPadOS: return "iPadOS / iOS (⌘)"
        case .windows: return "Windows (Ctrl)"
        case .androidTablet: return AppL10n.tr("Android 平板")
        case .androidTV: return AppL10n.tr("Android 电视")
        }
    }

    var shortName: String {
        switch self {
        case .macOS: return "Mac"
        case .iPadOS: return "iPad"
        case .windows: return "Win"
        case .androidTablet: return "Android"
        case .androidTV: return "TV"
        }
    }

    var systemImage: String {
        switch self {
        case .macOS: return "laptopcomputer"
        case .iPadOS: return "ipad"
        case .windows: return "pc"
        case .androidTablet: return "ipad.landscape"
        case .androidTV: return "tv"
        }
    }

    var usesAppleModifiers: Bool {
        self == .macOS || self == .iPadOS
    }

    var primaryModifier: KeyboardModifiers {
        usesAppleModifiers ? .leftGUI : .leftControl
    }

    var primaryModifierLabel: String {
        usesAppleModifiers ? "⌘" : "Ctrl+"
    }

    var appSwitchModifier: KeyboardModifiers {
        usesAppleModifiers ? .leftGUI : .leftAlt
    }

    /// Mouse Wheel and AC Pan use standard 1:1 Logical/Physical range for cross-platform
    /// Windows/macOS/iPadOS/Android compatibility (avoiding Windows HidP_GetScaledUsageValue truncation).
    var usesHighResolutionScroll: Bool {
        false
    }

    var supportsPinchZoom: Bool {
        self != .androidTV && self != .androidTablet
    }
}

extension HIDDeviceController {
    func resolvedDeviceType(fallbackRaw: String) -> HostDeviceType {
        if let activeType = activeHostDeviceType {
            return activeType
        }
        return HostDeviceType.fromStoredRawValue(fallbackRaw) ?? .macOS
    }
}

extension HIDDeviceProfileKind {
    var displayName: String {
        switch self {
        case .universalComposite:
            return AppL10n.tr("全平台键鼠与媒体（推荐 · 兼容 iPad / Mac / Win）")
        case .desktopProComposite:
            return AppL10n.tr("桌面增强（含绝对空鼠 + 手柄 · 限 Mac / Win）")
        case .keyboardMouseOnly:
            return AppL10n.tr("极简纯键鼠（高兼容精简版）")
        case .gamepadOnly:
            return AppL10n.tr("纯游戏手柄（SDL3 / Win / iPad 推荐）")
        case .xboxSeriesXNative:
            return AppL10n.tr("Xbox Series X 原生（macOS / Linux 推荐）")
        }
    }

    var shortName: String {
        switch self {
        case .universalComposite: return AppL10n.tr("键鼠媒体")
        case .desktopProComposite: return AppL10n.tr("桌面增强")
        case .keyboardMouseOnly: return AppL10n.tr("纯键鼠")
        case .gamepadOnly: return AppL10n.tr("纯手柄")
        case .xboxSeriesXNative: return AppL10n.tr("Xbox原生")
        }
    }
}

enum GamepadPreset: String, CaseIterable, Identifiable, Sendable {
    case xbox
    case nintendoSwitch
    case joyConLeft
    case joyConRight
    case psp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .xbox: return "Xbox"
        case .nintendoSwitch: return "Switch"
        case .joyConLeft: return "Joy-Con L"
        case .joyConRight: return "Joy-Con R"
        case .psp: return "PSP"
        }
    }

    var subtitle: String {
        switch self {
        case .xbox: return AppL10n.tr("双摇杆 · 线性扳机 LT/RT")
        case .nintendoSwitch: return AppL10n.tr("Joy-Con 蓝红 · X/Y/A/B")
        case .joyConLeft: return AppL10n.tr("横竖左单柄 · L/ZL + SL/SR")
        case .joyConRight: return AppL10n.tr("横竖右单柄 · R/ZR + SL/SR")
        case .psp: return AppL10n.tr("经典单摇杆 · △○×□")
        }
    }

    var supportsBothOrientations: Bool {
        self == .joyConLeft || self == .joyConRight
    }
}

enum GamepadMotionMode: String, CaseIterable, Identifiable, Sendable {
    case off
    case gyroAim
    case tiltSteer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return AppL10n.tr("关闭")
        case .gyroAim: return AppL10n.tr("体感瞄准")
        case .tiltSteer: return AppL10n.tr("体感方向盘")
        }
    }

    var shortLabel: String {
        switch self {
        case .off: return AppL10n.tr("体感关")
        case .gyroAim: return AppL10n.tr("陀螺瞄准")
        case .tiltSteer: return AppL10n.tr("重力方向盘")
        }
    }
}

extension AirMouseTrackingMode {
    var title: String {
        switch self {
        case .absoluteRaycast: return AppL10n.tr("指哪打哪 · 绝对")
        case .relativeAngular: return AppL10n.tr("多屏 · 相对")
        }
    }

    var shortTitle: String {
        switch self {
        case .absoluteRaycast: return AppL10n.tr("绝对指向")
        case .relativeAngular: return AppL10n.tr("相对位移")
        }
    }
}

enum KeyboardInputStyle: String, CaseIterable, Identifiable, Sendable {
    case physicalBoard
    case systemDirect

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemDirect: return AppL10n.tr("系统直输")
        case .physicalBoard: return AppL10n.tr("实体键盘")
        }
    }

    var settingsTitle: String {
        switch self {
        case .systemDirect: return AppL10n.tr("系统键盘无框直输")
        case .physicalBoard: return AppL10n.tr("自绘实体 QWERTY 键盘（推荐）")
        }
    }
}

enum AppSettingsKey {
    static let deviceName = "settings.deviceName"
    static let strictKeyboardMouseOnly = "settings.strictKeyboardMouseOnly"
    static let activeSurface = "settings.activeSurface"
    static let gamepadPreset = "settings.gamepadPreset"
    static let switchNativeABLayout = "settings.switchNativeABLayout"
    static let joyConLeftStickAxisMode = "settings.joyConLeftStickAxisMode"
    static let joyConRightStickAxisMode = "settings.joyConRightStickAxisMode"
    static let joyConRightStickChannel = "settings.joyConRightStickChannel"
    static let gamepadMotionMode = "settings.gamepadMotionMode"
    static let gamepadMotionSensitivity = "settings.gamepadMotionSensitivity"
    static let gamepadGyroOnlyWhenAiming = "settings.gamepadGyroOnlyWhenAiming"
    static let gamepadRumbleEnabled = "settings.gamepadRumbleEnabled"
    static let airMouseMode = "settings.airMouseMode"
    static let airMouseHorizontalFOV = "settings.airMouseHorizontalFOV"
    static let airMouseRelativeSensitivity = "settings.airMouseRelativeSensitivity"
    static let airMouseSmoothing = "settings.airMouseSmoothing"
    static let airMouseShakeRecenter = "settings.airMouseShakeRecenter"
    static let airMouseHoldToAim = "settings.airMouseHoldToAim"
    static let fabDockEdge = "settings.fabDockEdge"
    static let fabEdgeFraction = "settings.fabEdgeFraction"
    static let autoAdvertise = "settings.autoAdvertise"
    static let cursorSensitivity = "settings.cursorSensitivity"
    static let scrollSensitivity = "settings.scrollSensitivity"
    static let naturalScrolling = "settings.naturalScrolling"
    static let threeFingerDragEnabled = "settings.threeFingerDragEnabled"
    static let fourFingerGesturesEnabled = "settings.fourFingerGesturesEnabled"
    static let pinchToZoomEnabled = "settings.pinchToZoomEnabled"
    static let keyboardInputStyle = "settings.keyboardInputStyle"
    static let hapticsEnabled = "settings.hapticsEnabled"
    static let shortcutPlatform = "settings.shortcutPlatform"
}

enum AppSettingsDefault {
    static let deviceName = "BT Peripheral"
    static let strictKeyboardMouseOnly = false
    static let activeSurface = "combo"
    static let gamepadPreset = GamepadPreset.xbox.rawValue
    static let switchNativeABLayout = true
    static let joyConLeftStickAxisMode = JoyConStickAxisMode.screenAligned.rawValue
    static let joyConRightStickAxisMode = JoyConStickAxisMode.screenAligned.rawValue
    static let joyConRightStickChannel = JoyConStickChannel.auto.rawValue
    static let gamepadMotionMode = GamepadMotionMode.off.rawValue
    static let gamepadMotionSensitivity = 1.0
    static let gamepadGyroOnlyWhenAiming = false
    static let gamepadRumbleEnabled = true
    static let airMouseMode = AirMouseTrackingMode.absoluteRaycast.rawValue
    static let airMouseHorizontalFOV = 44.0
    static let airMouseHorizontalFOVRange: ClosedRange<Double> = 24.0...80.0
    static let airMouseRelativeSensitivity = 1.0
    static let airMouseRelativeSensitivityRange: ClosedRange<Double> = 0.3...2.5
    static let airMouseSmoothing = 1.0
    static let airMouseSmoothingRange: ClosedRange<Double> = 0.0...2.0
    static let airMouseShakeRecenter = true
    static let airMouseHoldToAim = false
    static let fabDockEdge = "trailing"
    static let fabEdgeFraction = 0.0
    static let autoAdvertise = true
    static let cursorSensitivity = 5.0
    static let cursorSensitivityRange: ClosedRange<Double> = 0.5...10.0
    static let scrollSensitivity = 1.0
    static let scrollSensitivityRange: ClosedRange<Double> = 0.5...3.0
    static let naturalScrolling = true
    static let threeFingerDragEnabled = true
    static let fourFingerGesturesEnabled = true
    static let pinchToZoomEnabled = true
    static let keyboardInputStyle = KeyboardInputStyle.physicalBoard.rawValue
    static let hapticsEnabled = true
    static let shortcutPlatform = HostDeviceType.macOS.rawValue

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            AppSettingsKey.deviceName: deviceName,
            AppSettingsKey.strictKeyboardMouseOnly: strictKeyboardMouseOnly,
            AppSettingsKey.activeSurface: activeSurface,
            AppSettingsKey.gamepadPreset: gamepadPreset,
            AppSettingsKey.switchNativeABLayout: switchNativeABLayout,
            AppSettingsKey.joyConLeftStickAxisMode: joyConLeftStickAxisMode,
            AppSettingsKey.joyConRightStickAxisMode: joyConRightStickAxisMode,
            AppSettingsKey.joyConRightStickChannel: joyConRightStickChannel,
            AppSettingsKey.gamepadMotionMode: gamepadMotionMode,
            AppSettingsKey.gamepadMotionSensitivity: gamepadMotionSensitivity,
            AppSettingsKey.gamepadGyroOnlyWhenAiming: gamepadGyroOnlyWhenAiming,
            AppSettingsKey.gamepadRumbleEnabled: gamepadRumbleEnabled,
            AppSettingsKey.airMouseMode: airMouseMode,
            AppSettingsKey.airMouseHorizontalFOV: airMouseHorizontalFOV,
            AppSettingsKey.airMouseRelativeSensitivity: airMouseRelativeSensitivity,
            AppSettingsKey.airMouseSmoothing: airMouseSmoothing,
            AppSettingsKey.airMouseShakeRecenter: airMouseShakeRecenter,
            AppSettingsKey.airMouseHoldToAim: airMouseHoldToAim,
            AppSettingsKey.fabDockEdge: fabDockEdge,
            AppSettingsKey.fabEdgeFraction: fabEdgeFraction,
            AppSettingsKey.autoAdvertise: autoAdvertise,
            AppSettingsKey.cursorSensitivity: cursorSensitivity,
            AppSettingsKey.scrollSensitivity: scrollSensitivity,
            AppSettingsKey.naturalScrolling: naturalScrolling,
            AppSettingsKey.threeFingerDragEnabled: threeFingerDragEnabled,
            AppSettingsKey.fourFingerGesturesEnabled: fourFingerGesturesEnabled,
            AppSettingsKey.pinchToZoomEnabled: pinchToZoomEnabled,
            AppSettingsKey.keyboardInputStyle: keyboardInputStyle,
            AppSettingsKey.hapticsEnabled: hapticsEnabled,
            AppSettingsKey.shortcutPlatform: shortcutPlatform
        ])
    }
}
