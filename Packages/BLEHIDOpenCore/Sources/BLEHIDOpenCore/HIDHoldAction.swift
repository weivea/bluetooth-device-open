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
        case .selectAll: return CoreL10n.tr("%@A · 全选", modLabel)
        case .copy: return CoreL10n.tr("%@C · 复制", modLabel)
        case .paste: return CoreL10n.tr("%@V · 粘贴", modLabel)
        case .pastePlainText: return apple ? CoreL10n.tr("⌘⌥⇧V · 无格式粘贴") : CoreL10n.tr("Ctrl+⇧V · 无格式粘贴")
        case .cut: return CoreL10n.tr("%@X · 剪切", modLabel)
        case .undo: return CoreL10n.tr("%@Z · 撤销", modLabel)
        case .redo: return apple ? CoreL10n.tr("⌘⇧Z · 重做") : CoreL10n.tr("Ctrl+Y · 重做")
        case .save: return CoreL10n.tr("%@S · 保存", modLabel)
        case .find: return CoreL10n.tr("%@F · 查找", modLabel)
        case .zoomIn: return apple ? CoreL10n.tr("⌘+ · 放大") : CoreL10n.tr("Ctrl++ · 放大")
        case .zoomOut: return apple ? CoreL10n.tr("⌘- · 缩小") : CoreL10n.tr("Ctrl+- · 缩小")
        case .zoomReset: return CoreL10n.tr("%@0 · 重置缩放", modLabel)
        case .newTab: return CoreL10n.tr("%@T · 新标签", modLabel)
        case .closeTab: return CoreL10n.tr("%@W · 关闭标签", modLabel)
        case .reopenClosedTab: return apple ? CoreL10n.tr("⌘⇧T · 恢复标签") : CoreL10n.tr("Ctrl+⇧T · 恢复标签")
        case .previousTab: return apple ? CoreL10n.tr("⌃⇧Tab · 上个标签") : CoreL10n.tr("Ctrl+⇧Tab · 上个标签")
        case .nextTab: return apple ? CoreL10n.tr("⌃Tab · 下个标签") : CoreL10n.tr("Ctrl+Tab · 下个标签")
        case .refresh: return CoreL10n.tr("%@R · 刷新", modLabel)
        case .addressBar: return CoreL10n.tr("%@L · 地址栏", modLabel)
        case .navigateBack:
            if deviceType == .androidTablet || deviceType == .androidTV { return CoreL10n.tr("← 返回") }
            return apple ? CoreL10n.tr("⌘[ · 后退") : CoreL10n.tr("Alt+← · 后退")
        case .navigateForward:
            return apple ? CoreL10n.tr("⌘] · 前进") : CoreL10n.tr("Alt+→ · 前进")
        case .newWindow: return CoreL10n.tr("%@N · 新窗口", modLabel)
        case .appSwitch:
            switch deviceType {
            case .iPadOS: return CoreL10n.tr("⌘Tab · 多任务列表")
            case .androidTablet: return CoreL10n.tr("❖Tab · 多任务")
            case .androidTV: return CoreL10n.tr("Alt+Tab · 切应用")
            case .macOS: return CoreL10n.tr("⌘Tab · 切应用")
            case .windows: return CoreL10n.tr("Alt+Tab · 切应用")
            }
        case .missionControl:
            switch deviceType {
            case .macOS: return CoreL10n.tr("⌃↑ · 调度中心")
            case .windows: return CoreL10n.tr("Win+Tab · 任务视图")
            case .iPadOS: return CoreL10n.tr("⌘Tab · 总览")
            case .androidTablet: return CoreL10n.tr("❖Tab · 多任务")
            case .androidTV: return CoreL10n.tr("Alt+Tab · 多任务")
            }
        case .previousSpace:
            switch deviceType {
            case .macOS: return CoreL10n.tr("⌃← · 上一桌面")
            case .windows: return CoreL10n.tr("Ctrl+Win+← · 上一桌面")
            case .iPadOS: return CoreL10n.tr("⌘[ · 上一页")
            case .androidTablet, .androidTV: return CoreL10n.tr("Alt+← · 上一桌面")
            }
        case .nextSpace:
            switch deviceType {
            case .macOS: return CoreL10n.tr("⌃→ · 下一桌面")
            case .windows: return CoreL10n.tr("Ctrl+Win+→ · 下一桌面")
            case .iPadOS: return CoreL10n.tr("⌘] · 下一页")
            case .androidTablet, .androidTV: return CoreL10n.tr("Alt+→ · 下一桌面")
            }
        case .showDesktop:
            switch deviceType {
            case .macOS: return CoreL10n.tr("F11 · 显示桌面")
            case .iPadOS: return CoreL10n.tr("⌘H · 主屏幕")
            case .windows: return CoreL10n.tr("Win+D · 显示桌面")
            case .androidTablet, .androidTV: return CoreL10n.tr("⌂ · 主页")
            }
        case .home:
            if deviceType == .androidTablet || deviceType == .androidTV { return CoreL10n.tr("⌂ 主页") }
            return CoreL10n.tr("⌘H · 主页")
        case .spotlight: return apple ? CoreL10n.tr("⌘Space · 聚焦搜索") : CoreL10n.tr("Win+S · 搜索")
        case .switchInputMethod:
            return apple ? CoreL10n.tr("⌃Space · 切换输入法") : CoreL10n.tr("Win+Space · 切换输入法")
        case .emojiPicker:
            return apple ? CoreL10n.tr("⌃⌘Space · 表情面板") : CoreL10n.tr("Win+. · 表情面板")
        case .screenshot: return apple ? CoreL10n.tr("⌘⇧4 · 截屏") : CoreL10n.tr("Win+⇧S · 截屏")
        case .screenshotToClipboard: return apple ? CoreL10n.tr("⌃⌘⇧4 · 截图到剪贴板") : CoreL10n.tr("Win+⇧S · 截图到剪贴板")
        case .toggleFullscreen: return apple ? CoreL10n.tr("⌃⌘F · 全屏切换") : CoreL10n.tr("F11 · 全屏切换")
        case .minimizeWindow: return apple ? CoreL10n.tr("⌘M · 最小化") : CoreL10n.tr("Win+↓ · 最小化")
        case .quitApp: return apple ? CoreL10n.tr("⌘Q · 退出应用") : CoreL10n.tr("Alt+F4 · 关闭窗口")
        case .taskManager: return apple ? CoreL10n.tr("⌘⌥Esc · 强制退出") : CoreL10n.tr("Ctrl+⇧Esc · 任务管理器")
        case .openSettings: return apple ? CoreL10n.tr("⌘, · 系统设置") : CoreL10n.tr("Win+I · 系统设置")
        case .lockScreen:
            switch deviceType {
            case .macOS: return CoreL10n.tr("⌃⌘Q · 锁定 Mac")
            case .iPadOS: return CoreL10n.tr("⌃⌘Q · 锁屏")
            case .windows, .androidTablet, .androidTV: return CoreL10n.tr("Win+L · 锁屏")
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
        case .previousSlide: return CoreL10n.tr("← 上一页")
        case .nextSlide: return CoreL10n.tr("→ 下一页")
        case .startPresentation: return apple ? CoreL10n.tr("⌘⌥P · 开始放映") : CoreL10n.tr("F5 · 开始放映")
        case .blackScreen: return CoreL10n.tr("B · 黑屏/恢复")
        case .exitPresentation: return CoreL10n.tr("Esc · 退出放映")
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
