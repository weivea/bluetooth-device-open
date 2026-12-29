import Foundation

/// Any single or composite hardware key binding that supports true physical press-down / release-up
/// delivery over BLE HID (KeyDown on touch-down, KeyUp on touch-up).
public enum HIDHoldAction: Sendable, Hashable {
    /// Standard USB HID Usage Page 0x07 key (combines with any currently held physical modifiers).
    case key(HIDKeyCode)
    /// Standard USB HID keyboard modifier bitmask (`.leftShift`, `.leftControl`, `.leftAlt`, `.leftGUI`, etc.).
    case modifier(KeyboardModifiers)
    /// Composite keyboard chord (`modifiers` + `keyCode`).
    /// On press: asserts `modifiers`, holds `keyCode` after the BLE-safe pre-hold interval for as long as pressed.
    /// On release: releases `keyCode` while `modifiers` remain held, then releases `modifiers` after the BLE-safe post-release interval.
    case shortcut(keyCode: HIDKeyCode, modifiers: KeyboardModifiers)
    /// USB HID Usage Page 0x0C Consumer Control usage (e.g. `.acKeyboardLayoutSelect` [Fn/Globe], `.volumeUp`, `.playPause`, `.acHome`).
    case consumer(ConsumerUsage)
}

/// Lifecycle phase for an active held shortcut chord (`modifiers + keyCode`).
public enum HIDShortcutHoldPhase: Sendable, Equatable {
    case modifierPreHold
    case keyDown
    case modifierPostHold
}

/// Pure, deterministic composer that merges all concurrent physical keyboard input sources
/// (direct modifiers, token modifier holds, direct 6KRO keys, token key holds, quick-tap minimum-hold
/// releases, and active shortcut chords) into a single live 8-byte 6KRO `KeyboardReport`.
public struct HIDLiveKeyboardComposer: Sendable, Equatable {
    public struct KeyHoldEntry: Sendable, Equatable {
        public let token: UUID
        public let keyCode: HIDKeyCode

        public init(token: UUID, keyCode: HIDKeyCode) {
            self.token = token
            self.keyCode = keyCode
        }
    }

    public struct ModifierHoldEntry: Sendable, Equatable {
        public let token: UUID
        public let modifiers: KeyboardModifiers

        public init(token: UUID, modifiers: KeyboardModifiers) {
            self.token = token
            self.modifiers = modifiers
        }
    }

    public struct ShortcutHoldEntry: Sendable, Equatable {
        public let token: UUID
        public let keyCode: HIDKeyCode
        public let modifiers: KeyboardModifiers
        public var phase: HIDShortcutHoldPhase

        public init(
            token: UUID,
            keyCode: HIDKeyCode,
            modifiers: KeyboardModifiers,
            phase: HIDShortcutHoldPhase
        ) {
            self.token = token
            self.keyCode = keyCode
            self.modifiers = modifiers
            self.phase = phase
        }
    }

    public var directHeldModifiers: KeyboardModifiers = []
    public var lockedModifiers: KeyboardModifiers = []
    public var tokenModifierHolds: [ModifierHoldEntry] = []
    public var directPhysicalKeys: [HIDKeyCode] = []
    public var tokenKeyHolds: [KeyHoldEntry] = []
    public var minHoldReleasingKeys: [HIDKeyCode] = []
    public var shortcutHolds: [ShortcutHoldEntry] = []

    public init() {}

    /// All modifiers actively held by the user's physical modifier keys (excluding transient shortcut chords).
    public var activeHeldModifiers: KeyboardModifiers {
        var combined = directHeldModifiers
        for entry in tokenModifierHolds {
            combined.formUnion(entry.modifiers)
        }
        return combined
    }

    /// All Usage Page 0x07 single keys currently physically held by the user (ordered, 6KRO bounded).
    public var activePhysicalKeys: [HIDKeyCode] {
        var keys: [HIDKeyCode] = []
        for code in directPhysicalKeys {
            Self.appendKey(code, to: &keys)
        }
        for entry in tokenKeyHolds {
            Self.appendKey(entry.keyCode, to: &keys)
        }
        return keys
    }

    public func isSingleKeyHeld(_ keyCode: HIDKeyCode) -> Bool {
        directPhysicalKeys.contains(keyCode) || tokenKeyHolds.contains(where: { $0.keyCode == keyCode })
    }

    /// Computes the live 8-byte 6KRO HID Keyboard Report across all concurrent active sources.
    public func composedReport() -> KeyboardReport {
        var modifiers = activeHeldModifiers.union(lockedModifiers)
        var keys = activePhysicalKeys

        for code in minHoldReleasingKeys {
            Self.appendKey(code, to: &keys)
        }

        for shortcut in shortcutHolds {
            modifiers.formUnion(shortcut.modifiers)
            if shortcut.phase == .keyDown {
                Self.appendKey(shortcut.keyCode, to: &keys)
            }
        }

        return KeyboardReport(modifiers: modifiers, keyCodes: keys)
    }

    public mutating func resetAll() {
        directHeldModifiers = []
        lockedModifiers = []
        tokenModifierHolds.removeAll()
        directPhysicalKeys.removeAll()
        tokenKeyHolds.removeAll()
        minHoldReleasingKeys.removeAll()
        shortcutHolds.removeAll()
    }

    private static func appendKey(_ keyCode: HIDKeyCode, to keys: inout [HIDKeyCode]) {
        guard !keys.contains(keyCode) else { return }
        if keys.count >= KeyboardReport.maxSimultaneousKeys {
            keys.removeFirst()
        }
        keys.append(keyCode)
    }
}

// MARK: - Pure Keyboard / HID Hold Action Mappings

public extension ComboShortcutAction {
    /// Resolves this OS-adaptive shortcut into a physical `HIDHoldAction` (KeyDown on press, KeyUp on release).
    ///
    /// Returns `nil` only for `.appSwitch` on `.iPadOS`, which intentionally uses the stateful trackpad
    /// task-switcher mode (`triggerOrStepTaskSwitcher()`).
    func holdAction(for deviceType: HostDeviceType) -> HIDHoldAction? {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        let mod: KeyboardModifiers = apple ? .leftGUI : .leftControl
        let appSwitchMod: KeyboardModifiers = apple ? .leftGUI : .leftAlt
        switch self {
        case .selectAll:
            return .shortcut(keyCode: .a, modifiers: mod)
        case .copy:
            return .shortcut(keyCode: .c, modifiers: mod)
        case .paste:
            return .shortcut(keyCode: .v, modifiers: mod)
        case .pastePlainText:
            if apple {
                return .shortcut(keyCode: .v, modifiers: [.leftGUI, .leftAlt, .leftShift])
            } else {
                return .shortcut(keyCode: .v, modifiers: [.leftControl, .leftShift])
            }
        case .cut:
            return .shortcut(keyCode: .x, modifiers: mod)
        case .undo:
            return .shortcut(keyCode: .z, modifiers: mod)
        case .redo:
            if apple {
                return .shortcut(keyCode: .z, modifiers: [.leftGUI, .leftShift])
            } else {
                return .shortcut(keyCode: .y, modifiers: .leftControl)
            }
        case .save:
            return .shortcut(keyCode: .s, modifiers: mod)
        case .find:
            return .shortcut(keyCode: .f, modifiers: mod)
        case .zoomIn:
            return .shortcut(keyCode: .equal, modifiers: mod)
        case .zoomOut:
            return .shortcut(keyCode: .minus, modifiers: mod)
        case .zoomReset:
            return .shortcut(keyCode: .digit0, modifiers: mod)
        case .newTab:
            return .shortcut(keyCode: .t, modifiers: mod)
        case .closeTab:
            return .shortcut(keyCode: .w, modifiers: mod)
        case .reopenClosedTab:
            return .shortcut(keyCode: .t, modifiers: [mod, .leftShift])
        case .previousTab:
            return .shortcut(keyCode: .tab, modifiers: [.leftControl, .leftShift])
        case .nextTab:
            return .shortcut(keyCode: .tab, modifiers: .leftControl)
        case .refresh:
            return .shortcut(keyCode: .r, modifiers: mod)
        case .addressBar:
            return .shortcut(keyCode: .l, modifiers: mod)
        case .navigateBack:
            if deviceType == .androidTablet || deviceType == .androidTV {
                return .consumer(.acBack)
            } else if apple {
                return .shortcut(keyCode: .leftBracket, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .leftArrow, modifiers: .leftAlt)
            }
        case .navigateForward:
            if apple {
                return .shortcut(keyCode: .rightBracket, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .rightArrow, modifiers: .leftAlt)
            }
        case .newWindow:
            return .shortcut(keyCode: .n, modifiers: mod)
        case .appSwitch:
            switch deviceType {
            case .iPadOS:
                return nil
            case .androidTablet:
                return .shortcut(keyCode: .tab, modifiers: .leftGUI)
            case .androidTV:
                return .shortcut(keyCode: .tab, modifiers: .leftAlt)
            case .macOS, .windows:
                return .shortcut(keyCode: .tab, modifiers: appSwitchMod)
            }
        case .missionControl:
            switch deviceType {
            case .macOS:
                return .shortcut(keyCode: .upArrow, modifiers: .leftControl)
            case .windows, .iPadOS, .androidTablet:
                return .shortcut(keyCode: .tab, modifiers: .leftGUI)
            case .androidTV:
                return .shortcut(keyCode: .tab, modifiers: .leftAlt)
            }
        case .previousSpace:
            switch deviceType {
            case .macOS:
                return .shortcut(keyCode: .leftArrow, modifiers: .leftControl)
            case .windows:
                return .shortcut(keyCode: .leftArrow, modifiers: [.leftControl, .leftGUI])
            case .iPadOS:
                return .shortcut(keyCode: .leftBracket, modifiers: .leftGUI)
            case .androidTablet, .androidTV:
                return .shortcut(keyCode: .leftArrow, modifiers: .leftAlt)
            }
        case .nextSpace:
            switch deviceType {
            case .macOS:
                return .shortcut(keyCode: .rightArrow, modifiers: .leftControl)
            case .windows:
                return .shortcut(keyCode: .rightArrow, modifiers: [.leftControl, .leftGUI])
            case .iPadOS:
                return .shortcut(keyCode: .rightBracket, modifiers: .leftGUI)
            case .androidTablet, .androidTV:
                return .shortcut(keyCode: .rightArrow, modifiers: .leftAlt)
            }
        case .showDesktop:
            switch deviceType {
            case .macOS:
                return .key(.f11)
            case .iPadOS:
                return .shortcut(keyCode: .h, modifiers: .leftGUI)
            case .windows:
                return .shortcut(keyCode: .d, modifiers: .leftGUI)
            case .androidTablet, .androidTV:
                return .consumer(.acHome)
            }
        case .home:
            if deviceType == .androidTablet || deviceType == .androidTV {
                return .consumer(.acHome)
            } else {
                return .shortcut(keyCode: .h, modifiers: .leftGUI)
            }
        case .spotlight:
            if apple {
                return .shortcut(keyCode: .space, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .s, modifiers: .leftGUI)
            }
        case .switchInputMethod:
            if apple {
                return .shortcut(keyCode: .space, modifiers: .leftControl)
            } else {
                return .shortcut(keyCode: .space, modifiers: .leftGUI)
            }
        case .emojiPicker:
            if apple {
                return .shortcut(keyCode: .space, modifiers: [.leftControl, .leftGUI])
            } else {
                return .shortcut(keyCode: .period, modifiers: .leftGUI)
            }
        case .screenshot:
            if apple {
                return .shortcut(keyCode: .digit4, modifiers: [.leftGUI, .leftShift])
            } else {
                return .shortcut(keyCode: .s, modifiers: [.leftGUI, .leftShift])
            }
        case .screenshotToClipboard:
            if apple {
                return .shortcut(keyCode: .digit4, modifiers: [.leftControl, .leftGUI, .leftShift])
            } else {
                return .shortcut(keyCode: .s, modifiers: [.leftGUI, .leftShift])
            }
        case .toggleFullscreen:
            if apple {
                return .shortcut(keyCode: .f, modifiers: [.leftControl, .leftGUI])
            } else {
                return .key(.f11)
            }
        case .minimizeWindow:
            if apple {
                return .shortcut(keyCode: .m, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .downArrow, modifiers: .leftGUI)
            }
        case .quitApp:
            if apple {
                return .shortcut(keyCode: .q, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .f4, modifiers: .leftAlt)
            }
        case .taskManager:
            if apple {
                return .shortcut(keyCode: .escape, modifiers: [.leftGUI, .leftAlt])
            } else {
                return .shortcut(keyCode: .escape, modifiers: [.leftControl, .leftShift])
            }
        case .openSettings:
            if apple {
                return .shortcut(keyCode: .comma, modifiers: .leftGUI)
            } else {
                return .shortcut(keyCode: .i, modifiers: .leftGUI)
            }
        case .lockScreen:
            if apple {
                return .shortcut(keyCode: .q, modifiers: [.leftControl, .leftGUI])
            } else {
                return .shortcut(keyCode: .l, modifiers: .leftGUI)
            }
        }
    }

    func feedbackLabel(for deviceType: HostDeviceType) -> String {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        let modLabel = apple ? "⌘" : "Ctrl+"
        switch self {
        case .selectAll: return "\(modLabel)A · 全选"
        case .copy: return "\(modLabel)C · 复制"
        case .paste: return "\(modLabel)V · 粘贴"
        case .pastePlainText: return apple ? "⌘⌥⇧V · 无格式粘贴" : "Ctrl+⇧V · 无格式粘贴"
        case .cut: return "\(modLabel)X · 剪切"
        case .undo: return "\(modLabel)Z · 撤销"
        case .redo: return apple ? "⌘⇧Z · 重做" : "Ctrl+Y · 重做"
        case .save: return "\(modLabel)S · 保存"
        case .find: return "\(modLabel)F · 查找"
        case .zoomIn: return apple ? "⌘+ · 放大" : "Ctrl++ · 放大"
        case .zoomOut: return apple ? "⌘- · 缩小" : "Ctrl+- · 缩小"
        case .zoomReset: return "\(modLabel)0 · 重置缩放"
        case .newTab: return "\(modLabel)T · 新标签"
        case .closeTab: return "\(modLabel)W · 关闭标签"
        case .reopenClosedTab: return apple ? "⌘⇧T · 恢复标签" : "Ctrl+⇧T · 恢复标签"
        case .previousTab: return apple ? "⌃⇧Tab · 上个标签" : "Ctrl+⇧Tab · 上个标签"
        case .nextTab: return apple ? "⌃Tab · 下个标签" : "Ctrl+Tab · 下个标签"
        case .refresh: return "\(modLabel)R · 刷新"
        case .addressBar: return "\(modLabel)L · 地址栏"
        case .navigateBack:
            if deviceType == .androidTablet || deviceType == .androidTV { return "← 返回" }
            return apple ? "⌘[ · 后退" : "Alt+← · 后退"
        case .navigateForward:
            return apple ? "⌘] · 前进" : "Alt+→ · 前进"
        case .newWindow: return "\(modLabel)N · 新窗口"
        case .appSwitch:
            switch deviceType {
            case .iPadOS: return "⌘Tab · 多任务列表"
            case .androidTablet: return "❖Tab · 多任务"
            case .androidTV: return "Alt+Tab · 切应用"
            case .macOS: return "⌘Tab · 切应用"
            case .windows: return "Alt+Tab · 切应用"
            }
        case .missionControl:
            switch deviceType {
            case .macOS: return "⌃↑ · 调度中心"
            case .windows: return "Win+Tab · 任务视图"
            case .iPadOS: return "⌘Tab · 总览"
            case .androidTablet: return "❖Tab · 多任务"
            case .androidTV: return "Alt+Tab · 多任务"
            }
        case .previousSpace:
            switch deviceType {
            case .macOS: return "⌃← · 上一桌面"
            case .windows: return "Ctrl+Win+← · 上一桌面"
            case .iPadOS: return "⌘[ · 上一页"
            case .androidTablet, .androidTV: return "Alt+← · 上一桌面"
            }
        case .nextSpace:
            switch deviceType {
            case .macOS: return "⌃→ · 下一桌面"
            case .windows: return "Ctrl+Win+→ · 下一桌面"
            case .iPadOS: return "⌘] · 下一页"
            case .androidTablet, .androidTV: return "Alt+→ · 下一桌面"
            }
        case .showDesktop:
            switch deviceType {
            case .macOS: return "F11 · 显示桌面"
            case .iPadOS: return "⌘H · 主屏幕"
            case .windows: return "Win+D · 显示桌面"
            case .androidTablet, .androidTV: return "⌂ · 主页"
            }
        case .home:
            if deviceType == .androidTablet || deviceType == .androidTV { return "⌂ 主页" }
            return "⌘H · 主页"
        case .spotlight: return apple ? "⌘Space · 聚焦搜索" : "Win+S · 搜索"
        case .switchInputMethod:
            return apple ? "⌃Space · 切换输入法" : "Win+Space · 切换输入法"
        case .emojiPicker:
            return apple ? "⌃⌘Space · 表情面板" : "Win+. · 表情面板"
        case .screenshot: return apple ? "⌘⇧4 · 截屏" : "Win+⇧S · 截屏"
        case .screenshotToClipboard: return apple ? "⌃⌘⇧4 · 截图到剪贴板" : "Win+⇧S · 截图到剪贴板"
        case .toggleFullscreen: return apple ? "⌃⌘F · 全屏切换" : "F11 · 全屏切换"
        case .minimizeWindow: return apple ? "⌘M · 最小化" : "Win+↓ · 最小化"
        case .quitApp: return apple ? "⌘Q · 退出应用" : "Alt+F4 · 关闭窗口"
        case .taskManager: return apple ? "⌘⌥Esc · 强制退出" : "Ctrl+⇧Esc · 任务管理器"
        case .openSettings: return apple ? "⌘, · 系统设置" : "Win+I · 系统设置"
        case .lockScreen:
            switch deviceType {
            case .macOS: return "⌃⌘Q · 锁定 Mac"
            case .iPadOS: return "⌃⌘Q · 锁屏"
            case .windows, .androidTablet, .androidTV: return "Win+L · 锁屏"
            }
        }
    }
}

public extension ComboBarItem {
    /// Resolves any keyboard- or HID-mappable item into a physical `HIDHoldAction`.
    /// App-level feature modules (`.openKeyboard`, `.customModule`) and iPadOS's stateful `.appSwitch` return `nil`.
    func holdAction(for deviceType: HostDeviceType) -> HIDHoldAction? {
        switch self {
        case .plainKey(let raw):
            guard let key = HIDKeyCode(rawValue: raw) else { return nil }
            return .key(key)
        case .plainModifier(let raw):
            let mod = KeyboardModifiers(rawValue: raw)
            guard !mod.isEmpty else { return nil }
            return .modifier(mod)
        case .plainFn:
            return .consumer(.acKeyboardLayoutSelect)
        case .media(let mediaAction):
            return .consumer(mediaAction.consumerUsage)
        case .shortcut(let shortcutAction):
            return shortcutAction.holdAction(for: deviceType)
        case .openKeyboard, .customModule:
            return nil
        }
    }
}

public extension ModularPresenterAction {
    func holdAction(for deviceType: HostDeviceType) -> HIDHoldAction {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        switch self {
        case .previousSlide:
            return .key(.leftArrow)
        case .nextSlide:
            return .key(.rightArrow)
        case .startPresentation:
            if apple {
                return .shortcut(keyCode: .p, modifiers: [.leftGUI, .leftAlt])
            } else {
                return .key(.f5)
            }
        case .blackScreen:
            return .key(.b)
        case .exitPresentation:
            return .key(.escape)
        }
    }

    func feedbackLabel(for deviceType: HostDeviceType) -> String {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        switch self {
        case .previousSlide: return "← 上一页"
        case .nextSlide: return "→ 下一页"
        case .startPresentation: return apple ? "⌘⌥P · 开始放映" : "F5 · 开始放映"
        case .blackScreen: return "B · 黑屏/恢复"
        case .exitPresentation: return "Esc · 退出放映"
        }
    }
}

public extension ModularPanelItem {
    /// Resolves any keyboard- or HID-mappable modular panel item into a physical `HIDHoldAction`.
    /// Special app modules (`.module`), interactive widgets (`.interactive`), full-screen gamepads (`.gamepad`),
    /// and iPadOS's stateful `.appSwitch` return `nil`.
    func holdAction(for deviceType: HostDeviceType) -> HIDHoldAction? {
        switch self {
        case .plainKey(let raw):
            guard let key = HIDKeyCode(rawValue: raw) else { return nil }
            return .key(key)
        case .plainModifier(let raw):
            let mod = KeyboardModifiers(rawValue: raw)
            guard !mod.isEmpty else { return nil }
            return .modifier(mod)
        case .plainFn:
            return .consumer(.acKeyboardLayoutSelect)
        case .media(let mediaAction):
            return .consumer(mediaAction.consumerUsage)
        case .shortcut(let shortcutAction):
            return shortcutAction.holdAction(for: deviceType)
        case .presenter(let presenterAction):
            return presenterAction.holdAction(for: deviceType)
        case .interactive, .module, .gamepad, .subpanel:
            return nil
        }
    }
}
