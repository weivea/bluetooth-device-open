import Foundation

/// High-level semantic group for OS-adaptive keyboard shortcuts.
public enum ComboShortcutGroup: String, CaseIterable, Identifiable, Sendable {
    case editing
    case browser
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .editing: return CoreL10n.tr("编辑缩放")
        case .browser: return CoreL10n.tr("浏览标签")
        case .system: return CoreL10n.tr("系统窗口")
        }
    }
}

/// OS-adaptive composite shortcut actions available across modular panels, custom grids, and the quick drawer.
public enum ComboShortcutAction: String, CaseIterable, Codable, Hashable, Sendable {
    // Editing & zoom
    case selectAll
    case copy
    case paste
    case pastePlainText
    case cut
    case undo
    case redo
    case save
    case find
    case zoomIn
    case zoomOut
    case zoomReset

    // Browser & tabs
    case newTab
    case closeTab
    case reopenClosedTab
    case previousTab
    case nextTab
    case refresh
    case addressBar
    case navigateBack
    case navigateForward
    case newWindow

    // System, spaces & windows
    case appSwitch
    case missionControl
    case previousSpace
    case nextSpace
    case showDesktop
    case home
    case spotlight
    case switchInputMethod
    case emojiPicker
    case screenshot
    case screenshotToClipboard
    case toggleFullscreen
    case minimizeWindow
    case quitApp
    case taskManager
    case openSettings
    case lockScreen

    public var group: ComboShortcutGroup {
        switch self {
        case .selectAll, .copy, .paste, .pastePlainText, .cut, .undo, .redo,
             .save, .find, .zoomIn, .zoomOut, .zoomReset:
            return .editing
        case .newTab, .closeTab, .reopenClosedTab, .previousTab, .nextTab,
             .refresh, .addressBar, .navigateBack, .navigateForward, .newWindow:
            return .browser
        case .appSwitch, .missionControl, .previousSpace, .nextSpace, .showDesktop,
             .home, .spotlight, .switchInputMethod, .emojiPicker, .screenshot,
             .screenshotToClipboard, .toggleFullscreen, .minimizeWindow,
             .quitApp, .taskManager, .openSettings, .lockScreen:
            return .system
        }
    }

    public static func actions(in group: ComboShortcutGroup) -> [ComboShortcutAction] {
        allCases.filter { $0.group == group }
    }
}

/// Consumer / media control actions available across modular panels, custom grids, and the quick drawer.
public enum ComboMediaAction: String, CaseIterable, Codable, Hashable, Sendable {
    case playPause
    case previousTrack
    case nextTrack
    case rewind
    case fastForward
    case mute
    case volumeDown
    case volumeUp
    case brightnessDown
    case brightnessUp

    public var consumerUsage: ConsumerUsage {
        switch self {
        case .playPause: return .playPause
        case .previousTrack: return .scanPreviousTrack
        case .nextTrack: return .scanNextTrack
        case .rewind: return .rewind
        case .fastForward: return .fastForward
        case .mute: return .mute
        case .volumeDown: return .volumeDown
        case .volumeUp: return .volumeUp
        case .brightnessDown: return .brightnessDown
        case .brightnessUp: return .brightnessUp
        }
    }
}

/// App-level feature modules assignable as one-tap buttons inside the customizable blueprint grid.
public enum ComboCustomModule: String, CaseIterable, Codable, Hashable, Sendable {
    case openDevices
}

/// Category tabs inside the blueprint candidate picker (swipeable left/right).
public enum ComboBarCategory: String, CaseIterable, Identifiable, Sendable {
    case customModules
    case editingShortcuts
    case browserShortcuts
    case systemShortcuts
    case mediaControls
    case controlAndFunctionKeys
    case lettersAndSymbols

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .customModules: return CoreL10n.tr("功能模块")
        case .editingShortcuts: return CoreL10n.tr("编辑缩放")
        case .browserShortcuts: return CoreL10n.tr("浏览标签")
        case .systemShortcuts: return CoreL10n.tr("系统窗口")
        case .mediaControls: return CoreL10n.tr("媒体控制")
        case .controlAndFunctionKeys: return CoreL10n.tr("控制与F键")
        case .lettersAndSymbols: return CoreL10n.tr("字母符号")
        }
    }
}

/// Named subsection inside a candidate picker tab so dense key groups stay scannable.
public struct ComboBarSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let items: [ComboBarItem]

    public init(id: String, title: String, items: [ComboBarItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// A single customizable button assignable to any cell inside the blueprint custom button grid.
public enum ComboBarItem: Codable, Hashable, Identifiable, Sendable {
    case shortcut(ComboShortcutAction)
    case media(ComboMediaAction)
    /// Raw USB HID keycode (`HIDKeyCode.rawValue`): pure physical KeyDown on press, KeyUp on release.
    case plainKey(UInt8)
    /// Raw USB HID modifier bit (`KeyboardModifiers.rawValue`): pure physical Modifier Down/Up.
    case plainModifier(UInt8)
    /// Apple Globe / Fn physical key (Consumer Page 0x0C, Usage 0x029D): pure physical Down/Up.
    case plainFn
    /// Opens the full-function keyboard overlay (`FullKeyboardOverlayView`).
    case openKeyboard
    /// Triggers a built-in app feature module (Audio Bridge, Camera/OCR, Clipboard, Devices, etc.).
    case customModule(ComboCustomModule)

    public var id: String {
        switch self {
        case .shortcut(let action): return "shortcut:\(action.rawValue)"
        case .media(let action): return "media:\(action.rawValue)"
        case .plainKey(let code): return "key:\(code)"
        case .plainModifier(let mod): return "mod:\(mod)"
        case .plainFn: return "fn:globe"
        case .openKeyboard: return "ui:keyboard"
        case .customModule(let module): return "module:\(module.rawValue)"
        }
    }

    public init?(storageID: String) {
        if storageID == "ui:keyboard" {
            self = .openKeyboard
            return
        }
        if storageID == "fn:globe" {
            self = .plainFn
            return
        }
        let parts = storageID.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let kind = String(parts[0])
        let value = String(parts[1])
        switch kind {
        case "shortcut":
            guard let action = ComboShortcutAction(rawValue: value) else { return nil }
            self = .shortcut(action)
        case "media":
            guard let action = ComboMediaAction(rawValue: value) else { return nil }
            self = .media(action)
        case "key":
            guard let raw = UInt8(value), HIDKeyCode(rawValue: raw) != nil else { return nil }
            self = .plainKey(raw)
        case "mod":
            guard let raw = UInt8(value), raw != 0 else { return nil }
            self = .plainModifier(raw)
        case "module":
            guard let module = ComboCustomModule(rawValue: value) else { return nil }
            self = .customModule(module)
        default:
            return nil
        }
    }

    /// True for plain physical keyboard keys and modifiers where touch-down sends KeyDown
    /// and touch-up sends KeyUp with zero extra synthetic signals or long-press hijacking.
    public var isPlainPhysicalKey: Bool {
        switch self {
        case .plainKey, .plainModifier, .plainFn:
            return true
        case .shortcut, .media, .openKeyboard, .customModule:
            return false
        }
    }

    /// True for app-level feature module buttons (Full Keyboard, Devices, etc.).
    public var isCustomModuleItem: Bool {
        switch self {
        case .openKeyboard, .customModule:
            return true
        case .shortcut, .media, .plainKey, .plainModifier, .plainFn:
            return false
        }
    }

    public var keyCode: HIDKeyCode? {
        if case .plainKey(let raw) = self {
            return HIDKeyCode(rawValue: raw)
        }
        return nil
    }

    public var modifier: KeyboardModifiers? {
        if case .plainModifier(let raw) = self {
            return KeyboardModifiers(rawValue: raw)
        }
        return nil
    }

    public func title(for deviceType: HostDeviceType) -> String {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        switch self {
        case .shortcut(let action):
            switch action {
            case .selectAll: return CoreL10n.tr("全选")
            case .copy: return CoreL10n.tr("复制")
            case .paste: return CoreL10n.tr("粘贴")
            case .pastePlainText: return CoreL10n.tr("无格式贴")
            case .cut: return CoreL10n.tr("剪切")
            case .undo: return CoreL10n.tr("撤销")
            case .redo: return CoreL10n.tr("重做")
            case .save: return CoreL10n.tr("保存")
            case .find: return CoreL10n.tr("查找")
            case .zoomIn: return CoreL10n.tr("放大")
            case .zoomOut: return CoreL10n.tr("缩小")
            case .zoomReset: return CoreL10n.tr("重置缩放")
            case .newTab: return CoreL10n.tr("新标签")
            case .closeTab: return CoreL10n.tr("关标签")
            case .reopenClosedTab: return CoreL10n.tr("恢复标签")
            case .previousTab: return CoreL10n.tr("上个标签")
            case .nextTab: return CoreL10n.tr("下个标签")
            case .refresh: return CoreL10n.tr("刷新")
            case .addressBar: return CoreL10n.tr("地址栏")
            case .navigateBack: return CoreL10n.tr("返回")
            case .navigateForward: return CoreL10n.tr("前进")
            case .newWindow: return CoreL10n.tr("新窗口")
            case .appSwitch:
                return (deviceType == .iPadOS || deviceType == .androidTablet) ? CoreL10n.tr("多任务") : CoreL10n.tr("切应用")
            case .missionControl:
                return deviceType == .macOS ? CoreL10n.tr("调度中心") : (deviceType == .windows ? CoreL10n.tr("任务视图") : CoreL10n.tr("总览"))
            case .previousSpace: return CoreL10n.tr("上一桌面")
            case .nextSpace: return CoreL10n.tr("下一桌面")
            case .showDesktop: return CoreL10n.tr("桌面")
            case .home: return CoreL10n.tr("主页")
            case .spotlight: return apple ? CoreL10n.tr("聚焦") : CoreL10n.tr("搜索")
            case .switchInputMethod: return CoreL10n.tr("输入法")
            case .emojiPicker: return CoreL10n.tr("表情面板")
            case .screenshot: return CoreL10n.tr("截屏")
            case .screenshotToClipboard: return CoreL10n.tr("截图剪贴")
            case .toggleFullscreen: return CoreL10n.tr("全屏切换")
            case .minimizeWindow: return CoreL10n.tr("最小化")
            case .quitApp: return CoreL10n.tr("退出应用")
            case .taskManager: return apple ? CoreL10n.tr("强制退出") : CoreL10n.tr("任务管理")
            case .openSettings: return CoreL10n.tr("系统设置")
            case .lockScreen: return CoreL10n.tr("锁屏")
            }

        case .media(let action):
            switch action {
            case .playPause: return CoreL10n.tr("播放")
            case .previousTrack: return CoreL10n.tr("上一曲")
            case .nextTrack: return CoreL10n.tr("下一曲")
            case .rewind: return CoreL10n.tr("快退")
            case .fastForward: return CoreL10n.tr("快进")
            case .mute: return CoreL10n.tr("静音")
            case .volumeDown: return CoreL10n.tr("音量-")
            case .volumeUp: return CoreL10n.tr("音量+")
            case .brightnessDown: return CoreL10n.tr("亮度-")
            case .brightnessUp: return CoreL10n.tr("亮度+")
            }

        case .plainModifier(let raw):
            let mod = KeyboardModifiers(rawValue: raw)
            if mod == .leftGUI || mod == .rightGUI { return apple ? "⌘ Cmd" : "❖ Win" }
            if mod == .leftControl || mod == .rightControl { return apple ? "⌃ Ctrl" : "Ctrl" }
            if mod == .leftAlt || mod == .rightAlt { return apple ? "⌥ Opt" : "Alt" }
            if mod == .leftShift || mod == .rightShift { return "⇧ Shift" }
            return "Mod"

        case .plainKey(let raw):
            guard let key = HIDKeyCode(rawValue: raw) else { return "Key" }
            return Self.plainKeyTitle(key)

        case .plainFn:
            return "Fn"

        case .openKeyboard:
            return CoreL10n.tr("全功能键盘")

        case .customModule(let module):
            switch module {
            case .openDevices: return CoreL10n.tr("设备连接")
            }
        }
    }

    public func subtitle(for deviceType: HostDeviceType) -> String {
        let apple = (deviceType == .macOS || deviceType == .iPadOS)
        let mod = apple ? "⌘" : "Ctrl+"
        switch self {
        case .shortcut(let action):
            switch action {
            case .selectAll: return "\(mod)A"
            case .copy: return "\(mod)C"
            case .paste: return "\(mod)V"
            case .pastePlainText: return apple ? "⌘⌥⇧V" : "Ctrl+⇧V"
            case .cut: return "\(mod)X"
            case .undo: return "\(mod)Z"
            case .redo: return apple ? "⌘⇧Z" : "Ctrl+Y"
            case .save: return "\(mod)S"
            case .find: return "\(mod)F"
            case .zoomIn: return apple ? "⌘+" : "Ctrl++"
            case .zoomOut: return apple ? "⌘-" : "Ctrl+-"
            case .zoomReset: return "\(mod)0"
            case .newTab: return "\(mod)T"
            case .closeTab: return "\(mod)W"
            case .reopenClosedTab: return apple ? "⌘⇧T" : "Ctrl+⇧T"
            case .previousTab: return apple ? "⌃⇧Tab" : "Ctrl+⇧Tab"
            case .nextTab: return apple ? "⌃Tab" : "Ctrl+Tab"
            case .refresh: return "\(mod)R"
            case .addressBar: return "\(mod)L"
            case .navigateBack:
                if deviceType == .androidTablet || deviceType == .androidTV { return "Back" }
                return apple ? "⌘[" : "Alt+←"
            case .navigateForward: return apple ? "⌘]" : "Alt+→"
            case .newWindow: return "\(mod)N"
            case .appSwitch:
                if deviceType == .androidTablet { return "❖Tab" }
                return apple ? "⌘Tab" : "Alt+Tab"
            case .missionControl:
                switch deviceType {
                case .macOS: return "⌃↑"
                case .windows: return "Win+Tab"
                case .iPadOS: return "⌘Tab"
                case .androidTablet: return "❖Tab"
                case .androidTV: return "Alt+Tab"
                }
            case .previousSpace:
                switch deviceType {
                case .macOS: return "⌃←"
                case .windows: return "Ctrl+Win+←"
                case .iPadOS: return "⌘["
                case .androidTablet, .androidTV: return "Alt+←"
                }
            case .nextSpace:
                switch deviceType {
                case .macOS: return "⌃→"
                case .windows: return "Ctrl+Win+→"
                case .iPadOS: return "⌘]"
                case .androidTablet, .androidTV: return "Alt+→"
                }
            case .showDesktop:
                switch deviceType {
                case .macOS: return "F11"
                case .iPadOS: return "⌘H"
                case .windows: return "Win+D"
                case .androidTablet, .androidTV: return "Home"
                }
            case .home:
                return (deviceType == .androidTablet || deviceType == .androidTV) ? "Home" : "⌘H"
            case .spotlight: return apple ? "⌘Space" : "Win+S"
            case .switchInputMethod: return apple ? "⌃Space" : "Win+Space"
            case .emojiPicker: return apple ? "⌃⌘Space" : "Win+."
            case .screenshot: return apple ? "⌘⇧4" : "Win+⇧S"
            case .screenshotToClipboard: return apple ? "⌃⌘⇧4" : "Win+⇧S"
            case .toggleFullscreen: return apple ? "⌃⌘F" : "F11"
            case .minimizeWindow: return apple ? "⌘M" : "Win+↓"
            case .quitApp: return apple ? "⌘Q" : "Alt+F4"
            case .taskManager: return apple ? "⌘⌥Esc" : "Ctrl+⇧Esc"
            case .openSettings: return apple ? "⌘," : "Win+I"
            case .lockScreen: return apple ? "⌃⌘Q" : "Win+L"
            }

        case .media:
            return CoreL10n.tr("媒体键")

        case .plainKey, .plainModifier, .plainFn:
            return CoreL10n.tr("普通键")

        case .openKeyboard:
            return CoreL10n.tr("功能模块")

        case .customModule(let module):
            switch module {
            case .openDevices: return CoreL10n.tr("管理主机")
            }
        }
    }

    public func systemImage(for deviceType: HostDeviceType) -> String {
        switch self {
        case .shortcut(let action):
            switch action {
            case .selectAll: return "selection.pin.in.out"
            case .copy: return "doc.on.doc"
            case .paste: return "doc.on.clipboard"
            case .pastePlainText: return "doc.plaintext"
            case .cut: return "scissors"
            case .undo: return "arrow.uturn.backward"
            case .redo: return "arrow.uturn.forward"
            case .save: return "square.and.arrow.down"
            case .find: return "magnifyingglass"
            case .zoomIn: return "plus.magnifyingglass"
            case .zoomOut: return "minus.magnifyingglass"
            case .zoomReset: return "1.magnifyingglass"
            case .newTab: return "plus.square"
            case .closeTab: return "xmark.square"
            case .reopenClosedTab: return "arrow.uturn.up.square"
            case .previousTab: return "chevron.left.square"
            case .nextTab: return "chevron.right.square"
            case .refresh: return "arrow.clockwise"
            case .addressBar: return "link"
            case .navigateBack: return "chevron.backward"
            case .navigateForward: return "chevron.forward"
            case .newWindow: return "macwindow.badge.plus"
            case .appSwitch:
                return (deviceType == .iPadOS || deviceType == .androidTablet) ? "square.stack" : "square.on.square"
            case .missionControl: return "rectangle.3.group"
            case .previousSpace: return "arrow.left.to.line"
            case .nextSpace: return "arrow.right.to.line"
            case .showDesktop: return "macwindow"
            case .home: return "house"
            case .spotlight: return "sparkle.magnifyingglass"
            case .switchInputMethod: return "globe"
            case .emojiPicker: return "face.smiling"
            case .screenshot: return "camera.viewfinder"
            case .screenshotToClipboard: return "photo.on.rectangle.angled"
            case .toggleFullscreen: return "arrow.up.left.and.arrow.down.right"
            case .minimizeWindow: return "minus.rectangle"
            case .quitApp: return "power"
            case .taskManager: return "exclamationmark.triangle"
            case .openSettings: return "gearshape"
            case .lockScreen: return "lock.fill"
            }

        case .media(let action):
            switch action {
            case .playPause: return "playpause"
            case .previousTrack: return "backward.fill"
            case .nextTrack: return "forward.fill"
            case .rewind: return "gobackward"
            case .fastForward: return "goforward"
            case .mute: return "speaker.slash"
            case .volumeDown: return "speaker.wave.1"
            case .volumeUp: return "speaker.wave.3"
            case .brightnessDown: return "sun.min"
            case .brightnessUp: return "sun.max"
            }

        case .plainModifier(let raw):
            let mod = KeyboardModifiers(rawValue: raw)
            if mod == .leftGUI || mod == .rightGUI { return "command" }
            if mod == .leftControl || mod == .rightControl { return "control" }
            if mod == .leftAlt || mod == .rightAlt { return "option" }
            if mod == .leftShift || mod == .rightShift { return "shift" }
            return "keyboard"

        case .plainKey(let raw):
            guard let key = HIDKeyCode(rawValue: raw) else { return "keyboard" }
            switch key {
            case .escape: return "escape"
            case .return: return "return"
            case .backspace: return "delete.left"
            case .forwardDelete: return "delete.right"
            case .tab: return "arrow.right.to.line"
            case .space: return "space"
            case .capsLock: return "capslock"
            case .upArrow: return "arrow.up"
            case .downArrow: return "arrow.down"
            case .leftArrow: return "arrow.left"
            case .rightArrow: return "arrow.right"
            default: return ""
            }

        case .plainFn:
            return "globe"

        case .openKeyboard:
            return "keyboard"

        case .customModule(let module):
            switch module {
            case .openDevices: return "dot.radiowaves.left.and.right"
            }
        }
    }

    private static func plainKeyTitle(_ key: HIDKeyCode) -> String {
        switch key {
        case .a: return "A"
        case .b: return "B"
        case .c: return "C"
        case .d: return "D"
        case .e: return "E"
        case .f: return "F"
        case .g: return "G"
        case .h: return "H"
        case .i: return "I"
        case .j: return "J"
        case .k: return "K"
        case .l: return "L"
        case .m: return "M"
        case .n: return "N"
        case .o: return "O"
        case .p: return "P"
        case .q: return "Q"
        case .r: return "R"
        case .s: return "S"
        case .t: return "T"
        case .u: return "U"
        case .v: return "V"
        case .w: return "W"
        case .x: return "X"
        case .y: return "Y"
        case .z: return "Z"
        case .digit1: return "1"
        case .digit2: return "2"
        case .digit3: return "3"
        case .digit4: return "4"
        case .digit5: return "5"
        case .digit6: return "6"
        case .digit7: return "7"
        case .digit8: return "8"
        case .digit9: return "9"
        case .digit0: return "0"
        case .return: return CoreL10n.tr("回车")
        case .escape: return "Esc"
        case .backspace: return CoreL10n.tr("回删")
        case .tab: return "Tab"
        case .space: return CoreL10n.tr("空格")
        case .minus: return "-"
        case .equal: return "="
        case .leftBracket: return "["
        case .rightBracket: return "]"
        case .backslash: return "\\"
        case .semicolon: return ";"
        case .quote: return "'"
        case .grave: return "`"
        case .comma: return ","
        case .period: return "."
        case .slash: return "/"
        case .capsLock: return "Caps"
        case .f1: return "F1"
        case .f2: return "F2"
        case .f3: return "F3"
        case .f4: return "F4"
        case .f5: return "F5"
        case .f6: return "F6"
        case .f7: return "F7"
        case .f8: return "F8"
        case .f9: return "F9"
        case .f10: return "F10"
        case .f11: return "F11"
        case .f12: return "F12"
        case .printScreen: return "PrtSc"
        case .scrollLock: return "ScrLk"
        case .pause: return "Pause"
        case .insert: return "Ins"
        case .home: return "Home"
        case .pageUp: return "PgUp"
        case .forwardDelete: return "Del"
        case .end: return "End"
        case .pageDown: return "PgDn"
        case .rightArrow: return "→"
        case .leftArrow: return "←"
        case .downArrow: return "↓"
        case .upArrow: return "↑"
        }
    }
}

/// Complete catalog of candidate shortcuts, media keys, plain physical keys, and default layouts.
public enum ComboBarCatalog {
    public static let slotCount = 10
    public static let slotsPerRow = 5

    public static let modifierKeys: [ComboBarItem] = [
        .plainFn,
        .plainModifier(KeyboardModifiers.leftGUI.rawValue),
        .plainModifier(KeyboardModifiers.leftControl.rawValue),
        .plainModifier(KeyboardModifiers.leftAlt.rawValue),
        .plainModifier(KeyboardModifiers.leftShift.rawValue)
    ]

    public static let editingAndNavigationKeys: [ComboBarItem] = [
        .plainKey(HIDKeyCode.escape.rawValue),
        .plainKey(HIDKeyCode.tab.rawValue),
        .plainKey(HIDKeyCode.capsLock.rawValue),
        .plainKey(HIDKeyCode.space.rawValue),
        .plainKey(HIDKeyCode.return.rawValue),
        .plainKey(HIDKeyCode.backspace.rawValue),
        .plainKey(HIDKeyCode.forwardDelete.rawValue),
        .plainKey(HIDKeyCode.upArrow.rawValue),
        .plainKey(HIDKeyCode.downArrow.rawValue),
        .plainKey(HIDKeyCode.leftArrow.rawValue),
        .plainKey(HIDKeyCode.rightArrow.rawValue),
        .plainKey(HIDKeyCode.home.rawValue),
        .plainKey(HIDKeyCode.end.rawValue),
        .plainKey(HIDKeyCode.pageUp.rawValue),
        .plainKey(HIDKeyCode.pageDown.rawValue),
        .plainKey(HIDKeyCode.insert.rawValue),
        .plainKey(HIDKeyCode.printScreen.rawValue),
        .plainKey(HIDKeyCode.pause.rawValue)
    ]

    public static let functionKeys: [ComboBarItem] = ([
        .f1, .f2, .f3, .f4, .f5, .f6,
        .f7, .f8, .f9, .f10, .f11, .f12
    ] as [HIDKeyCode]).map { .plainKey($0.rawValue) }

    public static let letterKeys: [ComboBarItem] = ([
        .a, .b, .c, .d, .e, .f, .g, .h, .i, .j, .k, .l, .m,
        .n, .o, .p, .q, .r, .s, .t, .u, .v, .w, .x, .y, .z
    ] as [HIDKeyCode]).map { .plainKey($0.rawValue) }

    public static let digitKeys: [ComboBarItem] = ([
        .digit1, .digit2, .digit3, .digit4, .digit5,
        .digit6, .digit7, .digit8, .digit9, .digit0
    ] as [HIDKeyCode]).map { .plainKey($0.rawValue) }

    public static let symbolKeys: [ComboBarItem] = ([
        .grave, .minus, .equal, .leftBracket, .rightBracket,
        .backslash, .semicolon, .quote, .comma, .period, .slash
    ] as [HIDKeyCode]).map { .plainKey($0.rawValue) }

    public static func sections(in category: ComboBarCategory) -> [ComboBarSection] {
        switch category {
        case .customModules:
            return [
                ComboBarSection(
                    id: "modules",
                    title: CoreL10n.tr("功能模块"),
                    items: [.openKeyboard] + ComboCustomModule.allCases.map { .customModule($0) }
                )
            ]

        case .editingShortcuts:
            return [
                ComboBarSection(
                    id: "editing",
                    title: CoreL10n.tr("编辑与缩放"),
                    items: ComboShortcutAction.actions(in: .editing).map { .shortcut($0) }
                )
            ]

        case .browserShortcuts:
            return [
                ComboBarSection(
                    id: "browser",
                    title: CoreL10n.tr("浏览与标签"),
                    items: ComboShortcutAction.actions(in: .browser).map { .shortcut($0) }
                )
            ]

        case .systemShortcuts:
            return [
                ComboBarSection(
                    id: "system",
                    title: CoreL10n.tr("系统与窗口"),
                    items: ComboShortcutAction.actions(in: .system).map { .shortcut($0) }
                )
            ]

        case .mediaControls:
            return [
                ComboBarSection(
                    id: "media",
                    title: CoreL10n.tr("影音与亮度控制"),
                    items: ComboMediaAction.allCases.map { .media($0) }
                )
            ]

        case .controlAndFunctionKeys:
            return [
                ComboBarSection(id: "modifiers", title: CoreL10n.tr("修饰键（支持长按组合）"), items: modifierKeys),
                ComboBarSection(id: "controlNav", title: CoreL10n.tr("常用控制与导航键"), items: editingAndNavigationKeys),
                ComboBarSection(id: "fkeys", title: CoreL10n.tr("F 功能键（F1 – F12）"), items: functionKeys)
            ]

        case .lettersAndSymbols:
            return [
                ComboBarSection(id: "letters", title: CoreL10n.tr("字母 A – Z"), items: letterKeys),
                ComboBarSection(id: "digits", title: CoreL10n.tr("数字 1 – 0"), items: digitKeys),
                ComboBarSection(id: "symbols", title: CoreL10n.tr("常用符号"), items: symbolKeys)
            ]
        }
    }

    public static func items(in category: ComboBarCategory) -> [ComboBarItem] {
        sections(in: category).flatMap(\.items)
    }

    public static func defaultSlots(for deviceType: HostDeviceType) -> [ComboBarItem] {
        switch deviceType {
        case .androidTablet:
            return [
                .shortcut(.navigateBack),
                .shortcut(.home),
                .shortcut(.copy),
                .shortcut(.paste),
                .shortcut(.appSwitch),
                .plainKey(HIDKeyCode.escape.rawValue),
                .media(.mute),
                .plainKey(HIDKeyCode.return.rawValue),
                .plainKey(HIDKeyCode.backspace.rawValue),
                .shortcut(.undo)
            ]

        case .androidTV:
            return [
                .shortcut(.navigateBack),
                .shortcut(.home),
                .media(.playPause),
                .media(.volumeDown),
                .media(.volumeUp),
                .plainKey(HIDKeyCode.escape.rawValue),
                .media(.mute),
                .plainKey(HIDKeyCode.return.rawValue),
                .plainKey(HIDKeyCode.backspace.rawValue),
                .plainKey(HIDKeyCode.upArrow.rawValue)
            ]

        case .macOS, .iPadOS, .windows:
            return [
                .shortcut(.selectAll),
                .shortcut(.copy),
                .shortcut(.paste),
                .shortcut(.cut),
                .plainKey(HIDKeyCode.return.rawValue),
                .plainKey(HIDKeyCode.escape.rawValue),
                .shortcut(.appSwitch),
                .shortcut(.screenshot),
                .plainKey(HIDKeyCode.backspace.rawValue),
                .shortcut(.undo)
            ]
        }
    }
}

/// A single customizable button placed inside the 4-row × 5-column bottom shortcut grid.
/// Supports arbitrary rectangular spans (`colSpan: 1...5`, `rowSpan: 1...4`) while never
/// overlapping the fixed 1×1 bottom-right Customize button at `(row: 3, col: 4)`.
public struct ComboGridButton: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var item: ComboBarItem
    public var row: Int
    public var col: Int
    public var colSpan: Int
    public var rowSpan: Int

    public init(
        id: UUID = UUID(),
        item: ComboBarItem,
        row: Int,
        col: Int,
        colSpan: Int = 1,
        rowSpan: Int = 1
    ) {
        self.id = id
        self.item = item
        self.row = row
        self.col = col
        self.colSpan = max(1, colSpan)
        self.rowSpan = max(1, rowSpan)
    }

    public func occupies(row r: Int, col c: Int) -> Bool {
        r >= row && r < row + rowSpan && c >= col && c < col + colSpan
    }

    public func overlaps(_ other: ComboGridButton) -> Bool {
        let rowOverlap = row < other.row + other.rowSpan && other.row < row + rowSpan
        let colOverlap = col < other.col + other.colSpan && other.col < col + colSpan
        return rowOverlap && colOverlap
    }

    public var sizeLabel: String {
        "\(colSpan)×\(rowSpan)"
    }
}

/// Pure, deterministic 4-row × 5-column grid layout engine where cell `(3, 4)` is permanently
/// reserved as a fixed 1×1 bottom-right Customize/Done button and every other cell can hold
/// user-customized shortcuts or plain physical keys of arbitrary width `A` (1...5) and height `B` (1...4).
public struct ComboGridLayout: Codable, Hashable, Sendable {
    public static let rows = 4
    public static let columns = 5
    public static let customizeRow = 3
    public static let customizeCol = 4

    public var buttons: [ComboGridButton]

    public init(buttons: [ComboGridButton]) {
        self.buttons = Self.sanitized(buttons)
    }

    public static func isReservedCell(row: Int, col: Int) -> Bool {
        row == customizeRow && col == customizeCol
    }

    public static func isValidRect(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
        guard colSpan >= 1, rowSpan >= 1,
              row >= 0, col >= 0,
              row + rowSpan <= rows,
              col + colSpan <= columns else {
            return false
        }
        let hitsCustomize = (customizeRow >= row && customizeRow < row + rowSpan)
            && (customizeCol >= col && customizeCol < col + colSpan)
        return !hitsCustomize
    }

    public func button(atRow row: Int, col: Int) -> ComboGridButton? {
        buttons.first { $0.occupies(row: row, col: col) }
    }

    public func button(withID id: UUID) -> ComboGridButton? {
        buttons.first { $0.id == id }
    }

    public func emptyCells() -> [(row: Int, col: Int)] {
        var result: [(row: Int, col: Int)] = []
        for r in 0..<Self.rows {
            for c in 0..<Self.columns {
                if Self.isReservedCell(row: r, col: c) { continue }
                if button(atRow: r, col: c) == nil {
                    result.append((r, c))
                }
            }
        }
        return result
    }

    /// Replaces an existing button's item while keeping its exact custom size & position.
    @discardableResult
    public mutating func replaceItem(of buttonID: UUID, with item: ComboBarItem) -> Bool {
        guard let idx = buttons.firstIndex(where: { $0.id == buttonID }) else { return false }
        buttons[idx].item = item
        return true
    }

    /// Places a new 1×1 button at an empty cell, or replaces the button occupying that cell.
    @discardableResult
    public mutating func assign(_ item: ComboBarItem, atRow row: Int, col: Int) -> UUID? {
        guard !Self.isReservedCell(row: row, col: col),
              row >= 0, row < Self.rows, col >= 0, col < Self.columns else {
            return nil
        }
        if let existing = button(atRow: row, col: col),
           let idx = buttons.firstIndex(where: { $0.id == existing.id }) {
            buttons[idx].item = item
            return existing.id
        }
        let created = ComboGridButton(item: item, row: row, col: col, colSpan: 1, rowSpan: 1)
        buttons = Self.sanitized(buttons + [created])
        return created.id
    }

    /// Removes a button from the grid, freeing all of its cells as empty slots.
    public mutating func removeButton(id: UUID) {
        buttons.removeAll { $0.id == id }
    }

    /// Resolves the exact valid `(row, col, colSpan, rowSpan)` rectangle a button would land on
    /// when resized to `(newColSpan, newRowSpan)` (used for live drag-resize ghost previews).
    public func resolvedResizeRect(
        id: UUID,
        colSpan newColSpan: Int,
        rowSpan newRowSpan: Int
    ) -> (row: Int, col: Int, colSpan: Int, rowSpan: Int)? {
        guard let current = button(withID: id) else { return nil }
        let targetColSpan = max(1, min(Self.columns, newColSpan))
        let targetRowSpan = max(1, min(Self.rows, newRowSpan))
        if current.colSpan == targetColSpan && current.rowSpan == targetRowSpan {
            return (current.row, current.col, targetColSpan, targetRowSpan)
        }

        let maxStartRow = Self.rows - targetRowSpan
        let maxStartCol = Self.columns - targetColSpan
        let preferredRow = min(current.row, maxStartRow)
        let preferredCol = min(current.col, maxStartCol)

        var candidateOrigins: [(Int, Int)] = [(preferredRow, preferredCol)]
        for r in stride(from: preferredRow, through: 0, by: -1) {
            for c in stride(from: preferredCol, through: 0, by: -1) {
                if !candidateOrigins.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidateOrigins.append((r, c))
                }
            }
        }
        for r in 0...maxStartRow {
            for c in 0...maxStartCol {
                if !candidateOrigins.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidateOrigins.append((r, c))
                }
            }
        }

        for (candR, candC) in candidateOrigins {
            if Self.isValidRect(row: candR, col: candC, colSpan: targetColSpan, rowSpan: targetRowSpan) {
                return (candR, candC, targetColSpan, targetRowSpan)
            }
        }
        return nil
    }

    /// Resizes a button to `(targetColSpan, targetRowSpan)`.
    /// Automatically shifts left/up if hitting the right/bottom boundary or the reserved `(3, 4)` cell,
    /// and relocates displaced neighbors into available empty cells when possible.
    @discardableResult
    public mutating func resizeButton(id: UUID, colSpan newColSpan: Int, rowSpan newRowSpan: Int) -> Bool {
        guard let idx = buttons.firstIndex(where: { $0.id == id }),
              let rect = resolvedResizeRect(id: id, colSpan: newColSpan, rowSpan: newRowSpan) else {
            return false
        }
        let current = buttons[idx]
        if current.row == rect.row && current.col == rect.col &&
            current.colSpan == rect.colSpan && current.rowSpan == rect.rowSpan {
            return true
        }

        var resized = current
        resized.row = rect.row
        resized.col = rect.col
        resized.colSpan = rect.colSpan
        resized.rowSpan = rect.rowSpan

        let others = buttons.filter { $0.id != id }
        let colliding = others.filter { $0.overlaps(resized) }
        if colliding.isEmpty {
            buttons[idx] = resized
            buttons = Self.sanitized(buttons)
            return true
        }

        // Relocate colliding buttons into remaining free cells (keeping them intact when space exists;
        // if the grid is completely full, displace colliding items so the user's explicit resize always succeeds).
        var nextButtons = others.filter { !$0.overlaps(resized) }
        nextButtons.append(resized)
        for displaced in colliding {
            if let spot = Self.firstFitOrigin(
                colSpan: displaced.colSpan,
                rowSpan: displaced.rowSpan,
                in: nextButtons
            ) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                nextButtons.append(moved)
            } else if (displaced.colSpan > 1 || displaced.rowSpan > 1),
                      let smallSpot = Self.firstFitOrigin(colSpan: 1, rowSpan: 1, in: nextButtons) {
                var shrunk = displaced
                shrunk.row = smallSpot.row
                shrunk.col = smallSpot.col
                shrunk.colSpan = 1
                shrunk.rowSpan = 1
                nextButtons.append(shrunk)
            }
        }
        buttons = Self.sanitized(nextButtons)
        return true
    }

    /// Moves a button to a target cell `(row, col)`.
    /// - Dropping onto another button swaps their items cleanly (preserving both buttons' custom sizes).
    /// - Dropping onto an empty cell moves the button there (relocating or fitting cleanly).
    @discardableResult
    public mutating func moveOrSwapButton(id: UUID, toRow targetRow: Int, toCol targetCol: Int) -> Bool {
        guard !Self.isReservedCell(row: targetRow, col: targetCol),
              targetRow >= 0, targetRow < Self.rows,
              targetCol >= 0, targetCol < Self.columns,
              let srcIdx = buttons.firstIndex(where: { $0.id == id }) else {
            return false
        }

        if let targetBtn = button(atRow: targetRow, col: targetCol) {
            if targetBtn.id == id { return false }
            if let dstIdx = buttons.firstIndex(where: { $0.id == targetBtn.id }) {
                let tmpItem = buttons[srcIdx].item
                buttons[srcIdx].item = buttons[dstIdx].item
                buttons[dstIdx].item = tmpItem
                return true
            }
        }

        // Dropped onto an empty cell: place the button there (clamping origin inside bounds if multi-cell).
        let moving = buttons[srcIdx]
        let clampedRow = min(targetRow, Self.rows - moving.rowSpan)
        let clampedCol = min(targetCol, Self.columns - moving.colSpan)

        var candidate = moving
        if Self.isValidRect(row: clampedRow, col: clampedCol, colSpan: moving.colSpan, rowSpan: moving.rowSpan) {
            candidate.row = clampedRow
            candidate.col = clampedCol
        } else if Self.isValidRect(row: targetRow, col: targetCol, colSpan: 1, rowSpan: 1) {
            candidate.row = targetRow
            candidate.col = targetCol
            candidate.colSpan = 1
            candidate.rowSpan = 1
        } else {
            return false
        }

        let others = buttons.filter { $0.id != id }
        let colliding = others.filter { $0.overlaps(candidate) }
        var nextButtons = others.filter { !$0.overlaps(candidate) }
        nextButtons.append(candidate)

        for displaced in colliding {
            if let spot = Self.firstFitOrigin(
                colSpan: displaced.colSpan,
                rowSpan: displaced.rowSpan,
                in: nextButtons
            ) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                nextButtons.append(moved)
            } else if let smallSpot = Self.firstFitOrigin(colSpan: 1, rowSpan: 1, in: nextButtons) {
                var shrunk = displaced
                shrunk.row = smallSpot.row
                shrunk.col = smallSpot.col
                shrunk.colSpan = 1
                shrunk.rowSpan = 1
                nextButtons.append(shrunk)
            }
        }
        buttons = Self.sanitized(nextButtons)
        return true
    }

    public func canResize(id: UUID, colSpan: Int, rowSpan: Int) -> Bool {
        guard colSpan >= 1, colSpan <= Self.columns,
              rowSpan >= 1, rowSpan <= Self.rows,
              button(withID: id) != nil else {
            return false
        }
        // Any rectangle that doesn't cover the entire 3x5 grid (which would hit reserved (2,4)) can be placed.
        return !(colSpan == Self.columns && rowSpan == Self.rows)
    }

    private static func firstFitOrigin(
        colSpan: Int,
        rowSpan: Int,
        in existing: [ComboGridButton]
    ) -> (row: Int, col: Int)? {
        guard colSpan >= 1, rowSpan >= 1, colSpan <= columns, rowSpan <= rows else { return nil }
        for r in 0...(rows - rowSpan) {
            for c in 0...(columns - colSpan) {
                guard isValidRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan) else { continue }
                let probe = ComboGridButton(item: .openKeyboard, row: r, col: c, colSpan: colSpan, rowSpan: rowSpan)
                if !existing.contains(where: { $0.overlaps(probe) }) {
                    return (r, c)
                }
            }
        }
        return nil
    }

    private static func sanitized(_ raw: [ComboGridButton]) -> [ComboGridButton] {
        var accepted: [ComboGridButton] = []
        for btn in raw {
            guard isValidRect(row: btn.row, col: btn.col, colSpan: btn.colSpan, rowSpan: btn.rowSpan) else {
                continue
            }
            if !accepted.contains(where: { $0.overlaps(btn) }) {
                accepted.append(btn)
            }
        }
        return accepted.sorted {
            if $0.row != $1.row { return $0.row < $1.row }
            return $0.col < $1.col
        }
    }

    private static func defaultButton(
        _ item: ComboBarItem,
        row: Int,
        col: Int,
        colSpan: Int = 1,
        rowSpan: Int = 1
    ) -> ComboGridButton {
        let hex = String(format: "00000000-0000-4000-8000-00000000%02X%02X", row, col)
        let stableID = UUID(uuidString: hex) ?? UUID()
        return ComboGridButton(id: stableID, item: item, row: row, col: col, colSpan: colSpan, rowSpan: rowSpan)
    }

    public static func defaultLayout(for deviceType: HostDeviceType) -> ComboGridLayout {
        switch deviceType {
        case .androidTablet:
            return ComboGridLayout(buttons: [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.navigateBack), row: 0, col: 2),
                defaultButton(.shortcut(.home), row: 0, col: 3),
                defaultButton(.shortcut(.appSwitch), row: 0, col: 4),

                defaultButton(.shortcut(.selectAll), row: 1, col: 0),
                defaultButton(.shortcut(.copy), row: 1, col: 1),
                defaultButton(.shortcut(.paste), row: 1, col: 2),
                defaultButton(.shortcut(.undo), row: 1, col: 3),
                defaultButton(.shortcut(.redo), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.media(.mute), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.plainKey(HIDKeyCode.space.rawValue), row: 3, col: 0),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3)
            ])

        case .androidTV:
            return ComboGridLayout(buttons: [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.navigateBack), row: 0, col: 2),
                defaultButton(.shortcut(.home), row: 0, col: 3),
                defaultButton(.media(.playPause), row: 0, col: 4),

                defaultButton(.media(.previousTrack), row: 1, col: 0),
                defaultButton(.media(.nextTrack), row: 1, col: 1),
                defaultButton(.media(.volumeDown), row: 1, col: 2),
                defaultButton(.media(.mute), row: 1, col: 3),
                defaultButton(.media(.volumeUp), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.plainKey(HIDKeyCode.space.rawValue), row: 3, col: 0),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3)
            ])

        case .macOS, .iPadOS, .windows:
            return ComboGridLayout(buttons: [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.selectAll), row: 0, col: 2),
                defaultButton(.shortcut(.copy), row: 0, col: 3),
                defaultButton(.shortcut(.paste), row: 0, col: 4),

                defaultButton(.shortcut(.cut), row: 1, col: 0),
                defaultButton(.shortcut(.undo), row: 1, col: 1),
                defaultButton(.shortcut(.redo), row: 1, col: 2),
                defaultButton(.shortcut(.appSwitch), row: 1, col: 3),
                defaultButton(.shortcut(.screenshot), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.plainFn, row: 3, col: 0),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3)
            ])
        }
    }
}

/// Persists customizable 4-row × 5-column freeform shortcut layouts per `HostDeviceType`.
@MainActor
public final class ComboGridLayoutStore: ObservableObject {
    @Published public private(set) var version: Int = 0

    private let defaults: UserDefaults
    private let keyPrefix: String

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = "settings.comboGridLayout.v3."
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    public func layout(for deviceType: HostDeviceType) -> ComboGridLayout {
        guard let data = defaults.data(forKey: storageKey(for: deviceType)),
              let decoded = try? JSONDecoder().decode(ComboGridLayout.self, from: data) else {
            return ComboGridLayout.defaultLayout(for: deviceType)
        }
        return ComboGridLayout(buttons: decoded.buttons)
    }

    public func updateLayout(for deviceType: HostDeviceType, mutate: (inout ComboGridLayout) -> Void) {
        var current = layout(for: deviceType)
        mutate(&current)
        save(current, for: deviceType)
    }

    public func resetToDefault(for deviceType: HostDeviceType) {
        defaults.removeObject(forKey: storageKey(for: deviceType))
        version &+= 1
    }

    private func save(_ layout: ComboGridLayout, for deviceType: HostDeviceType) {
        if let data = try? JSONEncoder().encode(layout) {
            defaults.set(data, forKey: storageKey(for: deviceType))
        }
        version &+= 1
    }

    private func storageKey(for deviceType: HostDeviceType) -> String {
        keyPrefix + deviceType.rawValue
    }
}

/// Distinguishes the two customizable surfaces so each preserves its own canvas/mouse proportions
/// and custom button layout per host OS, while supporting one-tap copy between them.
public enum SurfaceBlueprintKind: String, CaseIterable, Codable, Hashable, Sendable {
    case combo
    case airMouse

    public var displayName: String {
        switch self {
        case .combo: return CoreL10n.tr("键鼠一体")
        case .airMouse: return CoreL10n.tr("飞行键鼠")
        }
    }

    public var other: SurfaceBlueprintKind {
        self == .combo ? .airMouse : .combo
    }

    /// Total portrait blueprint grid rows (width is always 5 columns).
    /// Combo occupies all 12 screen rows (`6 + 1 + 5`); Air Mouse reserves ~2 rows at top for its
    /// mode/clutch bar and allocates 10 blueprint rows (`3 + 2 + 5`), yielding identical ~56-60pt cell height.
    public var totalRows: Int {
        switch self {
        case .combo: return 12
        case .airMouse: return 10
        }
    }

    public var minCanvasRows: Int {
        switch self {
        case .combo: return 3
        case .airMouse: return 2
        }
    }

    public var minMouseRows: Int { 1 }

    public var maxMouseRows: Int {
        switch self {
        case .combo: return 3
        case .airMouse: return 4
        }
    }

    public var minCustomRows: Int { 2 }

    public var defaultCanvasRows: Int {
        switch self {
        case .combo: return 6
        case .airMouse: return 3
        }
    }

    public var defaultMouseRows: Int {
        switch self {
        case .combo: return 1
        case .airMouse: return 2
        }
    }
}

/// Four cardinal single-finger swipe directions on the Air Mouse radar pad.
public enum RadarSwipeDirection: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case up
    case down
    case left
    case right

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .up: return CoreL10n.tr("向上滑")
        case .down: return CoreL10n.tr("向下滑")
        case .left: return CoreL10n.tr("向左滑")
        case .right: return CoreL10n.tr("向右滑")
        }
    }

    public var arrowSymbol: String {
        switch self {
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        }
    }
}

public enum RadarTouchAction: Equatable, Sendable {
    case leftClick
    case rightClick
    case swipe(RadarSwipeDirection)
}

public struct RadarTouchGestureState {
    private var startPoints: [Int: CGPoint] = [:]
    private var activeTouches: Set<Int> = []
    private var startTime: TimeInterval = 0
    private var exceededTapMovement = false
    private var didSwipe = false
    private var isCancelled = false

    public init() {}

    public mutating func begin(id: Int, at point: CGPoint, timestamp: TimeInterval) {
        guard startPoints[id] == nil else { return }
        if activeTouches.isEmpty {
            reset()
            startTime = timestamp
        }
        startPoints[id] = point
        activeTouches.insert(id)
    }

    public mutating func move(id: Int, to point: CGPoint) -> RadarTouchAction? {
        guard !isCancelled, activeTouches.contains(id), let start = startPoints[id] else { return nil }
        let dx = point.x - start.x
        let dy = point.y - start.y
        if dx * dx + dy * dy > 18 * 18 {
            exceededTapMovement = true
        }
        guard startPoints.count == 1, !didSwipe, max(abs(dx), abs(dy)) >= 34 else { return nil }
        didSwipe = true
        if abs(dx) >= abs(dy) {
            return .swipe(dx < 0 ? .left : .right)
        }
        return .swipe(dy < 0 ? .up : .down)
    }

    public mutating func end(id: Int, at point: CGPoint, timestamp: TimeInterval) -> RadarTouchAction? {
        guard activeTouches.contains(id) else { return nil }
        let swipe = move(id: id, to: point)
        activeTouches.remove(id)
        guard activeTouches.isEmpty else { return swipe }
        defer { reset() }
        if let swipe { return swipe }
        guard !isCancelled, !didSwipe, !exceededTapMovement,
              timestamp >= startTime, timestamp - startTime <= 0.35 else { return nil }
        switch startPoints.count {
        case 1: return .leftClick
        case 2: return .rightClick
        default: return nil
        }
    }

    public mutating func cancel() {
        isCancelled = true
    }

    public mutating func reset() {
        startPoints.removeAll()
        activeTouches.removeAll()
        startTime = 0
        exceededTapMovement = false
        didSwipe = false
        isCancelled = false
    }
}

/// Customizable actions assignable to any of the 4 Air Mouse radar swipe directions.
public enum RadarSwipeAction: Codable, Hashable, Identifiable, Sendable {
    case none
    case previousSpace
    case nextSpace
    case missionControl
    case appExpose
    case recenterAirMouse
    case shortcut(ComboShortcutAction)
    case media(ComboMediaAction)
    case openKeyboard

    public var id: String {
        switch self {
        case .none: return "none"
        case .previousSpace: return "space:prev"
        case .nextSpace: return "space:next"
        case .missionControl: return "sys:missionControl"
        case .appExpose: return "sys:appExpose"
        case .recenterAirMouse: return "air:recenter"
        case .shortcut(let s): return "shortcut:\(s.rawValue)"
        case .media(let m): return "media:\(m.rawValue)"
        case .openKeyboard: return "ui:keyboard"
        }
    }

    public func title(for deviceType: HostDeviceType) -> String {
        switch self {
        case .none:
            return CoreL10n.tr("无")
        case .previousSpace:
            switch deviceType {
            case .macOS, .windows: return CoreL10n.tr("上一屏幕")
            case .iPadOS: return CoreL10n.tr("后退")
            case .androidTablet, .androidTV: return CoreL10n.tr("返回")
            }
        case .nextSpace:
            switch deviceType {
            case .macOS, .windows: return CoreL10n.tr("下一屏幕")
            case .iPadOS: return CoreL10n.tr("前进")
            case .androidTablet: return CoreL10n.tr("多任务")
            case .androidTV: return CoreL10n.tr("右切换")
            }
        case .missionControl:
            switch deviceType {
            case .macOS: return CoreL10n.tr("调度中心")
            case .windows: return CoreL10n.tr("任务视图")
            case .iPadOS, .androidTablet, .androidTV: return CoreL10n.tr("多任务")
            }
        case .appExpose:
            switch deviceType {
            case .macOS: return CoreL10n.tr("应用窗口")
            case .windows: return CoreL10n.tr("显示桌面")
            case .iPadOS, .androidTablet, .androidTV: return CoreL10n.tr("主屏幕")
            }
        case .recenterAirMouse:
            return CoreL10n.tr("回中校准")
        case .shortcut(let s):
            return ComboBarItem.shortcut(s).title(for: deviceType)
        case .media(let m):
            return ComboBarItem.media(m).title(for: deviceType)
        case .openKeyboard:
            return CoreL10n.tr("全功能键盘")
        }
    }

    public func subtitle(for deviceType: HostDeviceType) -> String {
        switch self {
        case .none: return CoreL10n.tr("禁用")
        case .previousSpace:
            switch deviceType {
            case .macOS: return "⌃←"
            case .windows: return "Ctrl+Win+←"
            case .iPadOS: return "⌘["
            case .androidTablet, .androidTV: return "Back"
            }
        case .nextSpace:
            switch deviceType {
            case .macOS: return "⌃→"
            case .windows: return "Ctrl+Win+→"
            case .iPadOS: return "⌘]"
            case .androidTablet: return "❖Tab"
            case .androidTV: return "→"
            }
        case .missionControl:
            switch deviceType {
            case .macOS: return "⌃↑"
            case .windows: return "Win+Tab"
            case .iPadOS: return "⌘Tab"
            case .androidTablet: return "❖Tab"
            case .androidTV: return "Alt+Tab"
            }
        case .appExpose:
            switch deviceType {
            case .macOS: return "⌃↓"
            case .windows: return "Win+D"
            case .iPadOS: return "⌘H"
            case .androidTablet, .androidTV: return "Home"
            }
        case .recenterAirMouse: return CoreL10n.tr("校准空鼠")
        case .shortcut(let s): return ComboBarItem.shortcut(s).subtitle(for: deviceType)
        case .media: return CoreL10n.tr("媒体控制")
        case .openKeyboard: return CoreL10n.tr("弹出键盘")
        }
    }

    public func systemImage(for deviceType: HostDeviceType) -> String {
        switch self {
        case .none: return "slash.circle"
        case .previousSpace: return "rectangle.lefthalf.inset.filled.arrow.left"
        case .nextSpace: return "rectangle.righthalf.inset.filled.arrow.right"
        case .missionControl: return "square.stack.3d.up"
        case .appExpose: return "macwindow.on.rectangle"
        case .recenterAirMouse: return "scope"
        case .shortcut(let s): return ComboBarItem.shortcut(s).systemImage(for: deviceType)
        case .media(let m): return ComboBarItem.media(m).systemImage(for: deviceType)
        case .openKeyboard: return "keyboard"
        }
    }

    public static let systemCandidates: [RadarSwipeAction] = [
        .previousSpace,
        .nextSpace,
        .missionControl,
        .appExpose,
        .shortcut(.showDesktop),
        .shortcut(.spotlight),
        .shortcut(.appSwitch),
        .recenterAirMouse,
        .none
    ]

    public static let shortcutCandidates: [RadarSwipeAction] = ComboShortcutAction.allCases
        .filter { $0 != .showDesktop && $0 != .spotlight && $0 != .appSwitch }
        .map { .shortcut($0) }

    public static let mediaAndUICandidates: [RadarSwipeAction] = [.openKeyboard]
        + ComboMediaAction.allCases.map { .media($0) }
}

/// Customizable 4-direction single-finger swipe mapping for the Air Mouse radar pad.
public struct RadarSwipeMapping: Codable, Hashable, Sendable {
    public var up: RadarSwipeAction
    public var down: RadarSwipeAction
    public var left: RadarSwipeAction
    public var right: RadarSwipeAction

    public init(
        up: RadarSwipeAction = .missionControl,
        down: RadarSwipeAction = .appExpose,
        left: RadarSwipeAction = .nextSpace,
        right: RadarSwipeAction = .previousSpace
    ) {
        self.up = up
        self.down = down
        self.left = left
        self.right = right
    }

    public subscript(_ direction: RadarSwipeDirection) -> RadarSwipeAction {
        get {
            switch direction {
            case .up: return up
            case .down: return down
            case .left: return left
            case .right: return right
            }
        }
        set {
            switch direction {
            case .up: up = newValue
            case .down: down = newValue
            case .left: left = newValue
            case .right: right = newValue
            }
        }
    }

    public static let `default` = RadarSwipeMapping()
}

/// Full-screen 5-column unified blueprint layout governing:
/// 1. Full-width Trackpad / Radar canvas (`canvasRows`)
/// 2. Full-width Mouse button deck (`mouseRows`)
/// 3. Remaining freeform `customRows × 5` custom button grid with a permanently fixed 1×1
///    Customize/Done button at the bottom-right corner `(row: customRows - 1, col: 4)`.
///
/// Shrinking `customRows` temporarily hides overflowing buttons without deleting them so
/// expanding `customRows` back restores the user's layout losslessly.
public struct SurfaceBlueprintLayout: Codable, Hashable, Sendable {
    public static let columns = 5

    public var kind: SurfaceBlueprintKind
    public var canvasRows: Int
    public var mouseRows: Int
    public var buttons: [ComboGridButton]
    public var radarSwipes: RadarSwipeMapping?

    public var effectiveRadarSwipes: RadarSwipeMapping {
        radarSwipes ?? .default
    }

    public var totalRows: Int { kind.totalRows }
    public var customRows: Int { max(kind.minCustomRows, totalRows - canvasRows - mouseRows) }
    public var customizeRow: Int { customRows - 1 }
    public var customizeCol: Int { Self.columns - 1 }

    public init(
        kind: SurfaceBlueprintKind,
        canvasRows: Int,
        mouseRows: Int,
        buttons: [ComboGridButton],
        radarSwipes: RadarSwipeMapping? = nil
    ) {
        self.kind = kind
        let clampedMouse = max(kind.minMouseRows, min(kind.maxMouseRows, mouseRows))
        let maxCanvas = max(kind.minCanvasRows, kind.totalRows - kind.minCustomRows - clampedMouse)
        let clampedCanvas = max(kind.minCanvasRows, min(maxCanvas, canvasRows))
        self.canvasRows = clampedCanvas
        self.mouseRows = clampedMouse
        self.buttons = Self.deduplicateOverlaps(buttons)
        self.radarSwipes = radarSwipes
    }

    public mutating func setRadarSwipe(_ action: RadarSwipeAction, for direction: RadarSwipeDirection) {
        var mapping = effectiveRadarSwipes
        mapping[direction] = action
        radarSwipes = mapping
    }

    public func isReservedCustomizeCell(row: Int, col: Int) -> Bool {
        row == customizeRow && col == customizeCol
    }

    public func isValidVisibleRect(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
        guard colSpan >= 1, rowSpan >= 1,
              row >= 0, col >= 0,
              row + rowSpan <= customRows,
              col + colSpan <= Self.columns else {
            return false
        }
        let hitsCustomize = (customizeRow >= row && customizeRow < row + rowSpan)
            && (customizeCol >= col && customizeCol < col + colSpan)
        return !hitsCustomize
    }

    /// Buttons that fit cleanly within the current `customRows × 5` region without hitting `(customizeRow, 4)`.
    public var visibleButtons: [ComboGridButton] {
        buttons.filter {
            isValidVisibleRect(row: $0.row, col: $0.col, colSpan: $0.colSpan, rowSpan: $0.rowSpan)
        }
    }

    /// Count of saved buttons temporarily hidden because the user enlarged canvas/mouse height.
    public var hiddenOverflowCount: Int {
        max(0, buttons.count - visibleButtons.count)
    }

    public func visibleButton(atRow row: Int, col: Int) -> ComboGridButton? {
        visibleButtons.first { $0.occupies(row: row, col: col) }
    }

    public func visibleButton(withID id: UUID) -> ComboGridButton? {
        visibleButtons.first { $0.id == id }
    }

    public func emptyVisibleCells() -> [(row: Int, col: Int)] {
        var result: [(row: Int, col: Int)] = []
        for r in 0..<customRows {
            for c in 0..<Self.columns {
                if isReservedCustomizeCell(row: r, col: c) { continue }
                if visibleButton(atRow: r, col: c) == nil {
                    result.append((r, c))
                }
            }
        }
        return result
    }

    /// Adjusts Trackpad/Radar height (`canvasRows`) while preserving `minCustomRows` & `minMouseRows`.
    @discardableResult
    public mutating func setCanvasRows(_ desired: Int) -> Bool {
        let maxAllowed = totalRows - kind.minCustomRows - kind.minMouseRows
        let clamped = max(kind.minCanvasRows, min(maxAllowed, desired))
        let maxMouseForClamped = totalRows - kind.minCustomRows - clamped
        let nextMouse = min(mouseRows, max(kind.minMouseRows, maxMouseForClamped))
        guard clamped != canvasRows || nextMouse != mouseRows else { return false }
        canvasRows = clamped
        mouseRows = nextMouse
        return true
    }

    /// Adjusts Mouse button height (`mouseRows`) while borrowing from `customRows` first, then `canvasRows`.
    @discardableResult
    public mutating func setMouseRows(_ desired: Int) -> Bool {
        let maxPossible = min(kind.maxMouseRows, totalRows - kind.minCanvasRows - kind.minCustomRows)
        let clampedMouse = max(kind.minMouseRows, min(maxPossible, desired))
        let maxCanvasForMouse = totalRows - kind.minCustomRows - clampedMouse
        let nextCanvas = min(canvasRows, max(kind.minCanvasRows, maxCanvasForMouse))
        guard clampedMouse != mouseRows || nextCanvas != canvasRows else { return false }
        mouseRows = clampedMouse
        canvasRows = nextCanvas
        return true
    }

    @discardableResult
    public mutating func replaceItem(of buttonID: UUID, with item: ComboBarItem) -> Bool {
        guard let idx = buttons.firstIndex(where: { $0.id == buttonID }) else { return false }
        buttons[idx].item = item
        return true
    }

    /// Assigns an item into a visible cell `(row, col)` (creating a 1×1 button on an empty cell or replacing existing).
    @discardableResult
    public mutating func assign(_ item: ComboBarItem, atRow row: Int, col: Int) -> UUID? {
        guard isValidVisibleRect(row: row, col: col, colSpan: 1, rowSpan: 1) else { return nil }
        if let existing = visibleButton(atRow: row, col: col),
           let idx = buttons.firstIndex(where: { $0.id == existing.id }) {
            buttons[idx].item = item
            return existing.id
        }
        // Clear any hidden overflow button occupying that exact cell so it doesn't collide if expanded later.
        let created = ComboGridButton(item: item, row: row, col: col, colSpan: 1, rowSpan: 1)
        buttons.removeAll { $0.overlaps(created) }
        buttons = Self.deduplicateOverlaps(buttons + [created])
        return created.id
    }

    public mutating func removeButton(id: UUID) {
        buttons.removeAll { $0.id == id }
    }

    /// Computes the exact snapped `(row, col, colSpan, rowSpan)` rectangle when dragging a button's
    /// resize handle toward `(newColSpan, newRowSpan)`, automatically avoiding the fixed 1×1 `(customizeRow, 4)` cell.
    public func resolvedResizeRect(
        id: UUID,
        colSpan newColSpan: Int,
        rowSpan newRowSpan: Int
    ) -> (row: Int, col: Int, colSpan: Int, rowSpan: Int)? {
        guard let current = visibleButton(withID: id) else { return nil }
        let targetColSpan = max(1, min(Self.columns, newColSpan))
        let targetRowSpan = max(1, min(customRows, newRowSpan))
        if current.colSpan == targetColSpan && current.rowSpan == targetRowSpan {
            return (current.row, current.col, targetColSpan, targetRowSpan)
        }

        let maxStartRow = customRows - targetRowSpan
        let maxStartCol = Self.columns - targetColSpan
        let preferredRow = min(current.row, maxStartRow)
        let preferredCol = min(current.col, maxStartCol)

        var candidates: [(Int, Int)] = [(preferredRow, preferredCol)]
        for r in stride(from: preferredRow, through: 0, by: -1) {
            for c in stride(from: preferredCol, through: 0, by: -1) {
                if !candidates.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidates.append((r, c))
                }
            }
        }
        for r in 0...maxStartRow {
            for c in 0...maxStartCol {
                if !candidates.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidates.append((r, c))
                }
            }
        }

        for (r, c) in candidates {
            if isValidVisibleRect(row: r, col: c, colSpan: targetColSpan, rowSpan: targetRowSpan) {
                return (r, c, targetColSpan, targetRowSpan)
            }
        }
        return nil
    }

    @discardableResult
    public mutating func resizeButton(id: UUID, colSpan newColSpan: Int, rowSpan newRowSpan: Int) -> Bool {
        guard let idx = buttons.firstIndex(where: { $0.id == id }),
              let rect = resolvedResizeRect(id: id, colSpan: newColSpan, rowSpan: newRowSpan) else {
            return false
        }
        let current = buttons[idx]
        if current.row == rect.row && current.col == rect.col &&
            current.colSpan == rect.colSpan && current.rowSpan == rect.rowSpan {
            return true
        }

        var resized = current
        resized.row = rect.row
        resized.col = rect.col
        resized.colSpan = rect.colSpan
        resized.rowSpan = rect.rowSpan

        let hidden = buttons.filter { !isValidVisibleRect(row: $0.row, col: $0.col, colSpan: $0.colSpan, rowSpan: $0.rowSpan) }
        let visibleOthers = visibleButtons.filter { $0.id != id }
        let colliding = visibleOthers.filter { $0.overlaps(resized) }

        var nextVisible = visibleOthers.filter { !$0.overlaps(resized) }
        nextVisible.append(resized)

        for displaced in colliding {
            if let spot = firstFitVisibleOrigin(
                colSpan: displaced.colSpan,
                rowSpan: displaced.rowSpan,
                in: nextVisible
            ) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                nextVisible.append(moved)
            } else if (displaced.colSpan > 1 || displaced.rowSpan > 1),
                      let smallSpot = firstFitVisibleOrigin(colSpan: 1, rowSpan: 1, in: nextVisible) {
                var shrunk = displaced
                shrunk.row = smallSpot.row
                shrunk.col = smallSpot.col
                shrunk.colSpan = 1
                shrunk.rowSpan = 1
                nextVisible.append(shrunk)
            }
        }
        buttons = Self.deduplicateOverlaps(nextVisible + hidden)
        return true
    }

    @discardableResult
    public mutating func moveOrSwapButton(id: UUID, toRow targetRow: Int, toCol targetCol: Int) -> Bool {
        guard isValidVisibleRect(row: targetRow, col: targetCol, colSpan: 1, rowSpan: 1),
              let srcIdx = buttons.firstIndex(where: { $0.id == id }),
              let moving = visibleButton(withID: id) else {
            return false
        }

        if let targetBtn = visibleButton(atRow: targetRow, col: targetCol) {
            if targetBtn.id == id { return false }
            if let dstIdx = buttons.firstIndex(where: { $0.id == targetBtn.id }) {
                let tmpItem = buttons[srcIdx].item
                buttons[srcIdx].item = buttons[dstIdx].item
                buttons[dstIdx].item = tmpItem
                return true
            }
        }

        let clampedRow = min(targetRow, customRows - moving.rowSpan)
        let clampedCol = min(targetCol, Self.columns - moving.colSpan)

        var candidate = moving
        if isValidVisibleRect(row: clampedRow, col: clampedCol, colSpan: moving.colSpan, rowSpan: moving.rowSpan) {
            candidate.row = clampedRow
            candidate.col = clampedCol
        } else if isValidVisibleRect(row: targetRow, col: targetCol, colSpan: 1, rowSpan: 1) {
            candidate.row = targetRow
            candidate.col = targetCol
            candidate.colSpan = 1
            candidate.rowSpan = 1
        } else {
            return false
        }

        let hidden = buttons.filter { !isValidVisibleRect(row: $0.row, col: $0.col, colSpan: $0.colSpan, rowSpan: $0.rowSpan) }
        let visibleOthers = visibleButtons.filter { $0.id != id }
        let colliding = visibleOthers.filter { $0.overlaps(candidate) }
        var nextVisible = visibleOthers.filter { !$0.overlaps(candidate) }
        nextVisible.append(candidate)

        for displaced in colliding {
            if let spot = firstFitVisibleOrigin(
                colSpan: displaced.colSpan,
                rowSpan: displaced.rowSpan,
                in: nextVisible
            ) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                nextVisible.append(moved)
            } else if let smallSpot = firstFitVisibleOrigin(colSpan: 1, rowSpan: 1, in: nextVisible) {
                var shrunk = displaced
                shrunk.row = smallSpot.row
                shrunk.col = smallSpot.col
                shrunk.colSpan = 1
                shrunk.rowSpan = 1
                nextVisible.append(shrunk)
            }
        }
        buttons = Self.deduplicateOverlaps(nextVisible + hidden)
        return true
    }

    /// Copies custom button arrangement from another surface blueprint while preserving this surface's heights.
    public mutating func copyCustomButtons(from source: SurfaceBlueprintLayout) {
        buttons = Self.deduplicateOverlaps(source.buttons)
    }

    private func firstFitVisibleOrigin(
        colSpan: Int,
        rowSpan: Int,
        in existing: [ComboGridButton]
    ) -> (row: Int, col: Int)? {
        guard colSpan >= 1, rowSpan >= 1, colSpan <= Self.columns, rowSpan <= customRows else { return nil }
        for r in 0...(customRows - rowSpan) {
            for c in 0...(Self.columns - colSpan) {
                guard isValidVisibleRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan) else { continue }
                let probe = ComboGridButton(item: .openKeyboard, row: r, col: c, colSpan: colSpan, rowSpan: rowSpan)
                if !existing.contains(where: { $0.overlaps(probe) }) {
                    return (r, c)
                }
            }
        }
        return nil
    }

    private static func deduplicateOverlaps(_ raw: [ComboGridButton]) -> [ComboGridButton] {
        var accepted: [ComboGridButton] = []
        for btn in raw {
            guard btn.row >= 0, btn.col >= 0,
                  btn.colSpan >= 1, btn.rowSpan >= 1,
                  btn.col + btn.colSpan <= Self.columns else {
                continue
            }
            if !accepted.contains(where: { $0.overlaps(btn) }) {
                accepted.append(btn)
            }
        }
        return accepted.sorted {
            if $0.row != $1.row { return $0.row < $1.row }
            return $0.col < $1.col
        }
    }

    private static func defaultButton(
        _ item: ComboBarItem,
        row: Int,
        col: Int,
        colSpan: Int = 1,
        rowSpan: Int = 1
    ) -> ComboGridButton {
        let hex = String(format: "00000000-0000-4000-9000-00000000%02X%02X", row, col)
        let stableID = UUID(uuidString: hex) ?? UUID()
        return ComboGridButton(id: stableID, item: item, row: row, col: col, colSpan: colSpan, rowSpan: rowSpan)
    }

    public static func defaultLayout(
        kind: SurfaceBlueprintKind,
        deviceType: HostDeviceType
    ) -> SurfaceBlueprintLayout {
        let defaultButtons: [ComboGridButton]
        switch deviceType {
        case .androidTablet:
            defaultButtons = [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.navigateBack), row: 0, col: 2),
                defaultButton(.shortcut(.home), row: 0, col: 3),
                defaultButton(.shortcut(.appSwitch), row: 0, col: 4),

                defaultButton(.shortcut(.selectAll), row: 1, col: 0),
                defaultButton(.shortcut(.copy), row: 1, col: 1),
                defaultButton(.shortcut(.paste), row: 1, col: 2),
                defaultButton(.shortcut(.undo), row: 1, col: 3),
                defaultButton(.shortcut(.redo), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.media(.mute), row: 3, col: 0),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3),
                defaultButton(.media(.playPause), row: 3, col: 4),

                defaultButton(.plainKey(HIDKeyCode.space.rawValue), row: 4, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.media(.volumeDown), row: 4, col: 2),
                defaultButton(.media(.volumeUp), row: 4, col: 3)
            ]

        case .androidTV:
            defaultButtons = [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.navigateBack), row: 0, col: 2),
                defaultButton(.shortcut(.home), row: 0, col: 3),
                defaultButton(.media(.playPause), row: 0, col: 4),

                defaultButton(.media(.previousTrack), row: 1, col: 0),
                defaultButton(.media(.nextTrack), row: 1, col: 1),
                defaultButton(.media(.volumeDown), row: 1, col: 2),
                defaultButton(.media(.mute), row: 1, col: 3),
                defaultButton(.media(.volumeUp), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.plainKey(HIDKeyCode.space.rawValue), row: 3, col: 0),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3),
                defaultButton(.shortcut(.appSwitch), row: 3, col: 4)
            ]

        case .macOS, .iPadOS, .windows:
            defaultButtons = [
                defaultButton(.openKeyboard, row: 0, col: 0, colSpan: 2, rowSpan: 1),
                defaultButton(.shortcut(.selectAll), row: 0, col: 2),
                defaultButton(.shortcut(.copy), row: 0, col: 3),
                defaultButton(.shortcut(.paste), row: 0, col: 4),

                defaultButton(.shortcut(.cut), row: 1, col: 0),
                defaultButton(.shortcut(.undo), row: 1, col: 1),
                defaultButton(.shortcut(.redo), row: 1, col: 2),
                defaultButton(.shortcut(.appSwitch), row: 1, col: 3),
                defaultButton(.shortcut(.screenshot), row: 1, col: 4),

                defaultButton(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 0),
                defaultButton(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 1),
                defaultButton(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 2),
                defaultButton(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 3),
                defaultButton(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 4),

                defaultButton(.plainFn, row: 3, col: 0, colSpan: 1, rowSpan: 2),
                defaultButton(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 1),
                defaultButton(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 2),
                defaultButton(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 3),
                defaultButton(.media(.mute), row: 3, col: 4),

                defaultButton(.plainKey(HIDKeyCode.space.rawValue), row: 4, col: 1, colSpan: 2, rowSpan: 1),
                defaultButton(
                    .plainModifier((deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue),
                    row: 4,
                    col: 3
                )
            ]
        }

        return SurfaceBlueprintLayout(
            kind: kind,
            canvasRows: kind.defaultCanvasRows,
            mouseRows: kind.defaultMouseRows,
            buttons: defaultButtons
        )
    }
}

/// Persists independent full-screen blueprint layouts per `(SurfaceBlueprintKind, HostDeviceType)`.
@MainActor
public final class SurfaceBlueprintStore: ObservableObject {
    @Published public private(set) var version: Int = 0

    private let defaults: UserDefaults
    private let keyPrefix: String

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = "settings.surfaceBlueprint.v1."
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    public func layout(for kind: SurfaceBlueprintKind, deviceType: HostDeviceType) -> SurfaceBlueprintLayout {
        guard let data = defaults.data(forKey: storageKey(kind: kind, deviceType: deviceType)),
              let decoded = try? JSONDecoder().decode(SurfaceBlueprintLayout.self, from: data) else {
            return SurfaceBlueprintLayout.defaultLayout(kind: kind, deviceType: deviceType)
        }
        return SurfaceBlueprintLayout(
            kind: kind,
            canvasRows: decoded.canvasRows,
            mouseRows: decoded.mouseRows,
            buttons: decoded.buttons,
            radarSwipes: decoded.radarSwipes
        )
    }

    public func updateLayout(
        for kind: SurfaceBlueprintKind,
        deviceType: HostDeviceType,
        mutate: (inout SurfaceBlueprintLayout) -> Void
    ) {
        var current = layout(for: kind, deviceType: deviceType)
        mutate(&current)
        save(current, kind: kind, deviceType: deviceType)
    }

    public func copyButtons(
        from sourceKind: SurfaceBlueprintKind,
        to targetKind: SurfaceBlueprintKind,
        deviceType: HostDeviceType
    ) {
        let source = layout(for: sourceKind, deviceType: deviceType)
        updateLayout(for: targetKind, deviceType: deviceType) { target in
            target.copyCustomButtons(from: source)
        }
    }

    public func resetToDefault(for kind: SurfaceBlueprintKind, deviceType: HostDeviceType) {
        defaults.removeObject(forKey: storageKey(kind: kind, deviceType: deviceType))
        version &+= 1
    }

    private func save(_ layout: SurfaceBlueprintLayout, kind: SurfaceBlueprintKind, deviceType: HostDeviceType) {
        if let data = try? JSONEncoder().encode(layout) {
            defaults.set(data, forKey: storageKey(kind: kind, deviceType: deviceType))
        }
        version &+= 1
    }

    private func storageKey(kind: SurfaceBlueprintKind, deviceType: HostDeviceType) -> String {
        keyPrefix + kind.rawValue + "." + deviceType.rawValue
    }
}

/// Legacy 10-slot store retained for compatibility.
@MainActor
public final class ComboBarLayoutStore: ObservableObject {
    @Published public private(set) var version: Int = 0

    private let defaults: UserDefaults
    private let keyPrefix: String

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = "settings.comboBarSlots.v1."
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    public func slots(for deviceType: HostDeviceType) -> [ComboBarItem] {
        let fallback = ComboBarCatalog.defaultSlots(for: deviceType)
        guard let ids = defaults.stringArray(forKey: storageKey(for: deviceType)),
              ids.count == ComboBarCatalog.slotCount else {
            return fallback
        }
        let decoded = ids.compactMap { ComboBarItem(storageID: $0) }
        return decoded.count == ComboBarCatalog.slotCount ? decoded : fallback
    }

    public func assign(_ item: ComboBarItem, toSlot index: Int, for deviceType: HostDeviceType) {
        guard index >= 0 && index < ComboBarCatalog.slotCount else { return }
        var current = slots(for: deviceType)
        current[index] = item
        save(current, for: deviceType)
    }

    public func swapSlots(_ firstIndex: Int, _ secondIndex: Int, for deviceType: HostDeviceType) {
        guard firstIndex != secondIndex,
              firstIndex >= 0 && firstIndex < ComboBarCatalog.slotCount,
              secondIndex >= 0 && secondIndex < ComboBarCatalog.slotCount else {
            return
        }
        var current = slots(for: deviceType)
        current.swapAt(firstIndex, secondIndex)
        save(current, for: deviceType)
    }

    public func resetToDefault(for deviceType: HostDeviceType) {
        defaults.removeObject(forKey: storageKey(for: deviceType))
        version &+= 1
    }

    private func save(_ items: [ComboBarItem], for deviceType: HostDeviceType) {
        defaults.set(items.map(\.id), forKey: storageKey(for: deviceType))
        version &+= 1
    }

    private func storageKey(for deviceType: HostDeviceType) -> String {
        keyPrefix + deviceType.rawValue
    }
}
