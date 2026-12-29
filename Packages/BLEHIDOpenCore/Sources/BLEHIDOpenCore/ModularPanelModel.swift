import Foundation

// MARK: - Modular Panel Component Catalog (Everything Is a Placeable, Resizable A×B Widget)

/// Large / core interactive hardware widgets that can be freely placed & resized on the 5×12 canvas.
public enum ModularInteractiveWidget: String, CaseIterable, Codable, Hashable, Sendable {
    case trackpad
    case airMouseRadar
    case tapticDial
    case mouseLeft
    case mouseMiddleWheel
    case mouseRight

    public var minColSpan: Int {
        switch self {
        case .trackpad, .airMouseRadar: return 3
        case .tapticDial: return 2
        default: return 1
        }
    }

    public var minRowSpan: Int {
        switch self {
        case .trackpad, .tapticDial: return 2
        case .airMouseRadar: return 3
        default: return 1
        }
    }

    public var defaultColSpan: Int {
        switch self {
        case .trackpad, .airMouseRadar: return 5
        case .tapticDial, .mouseLeft, .mouseRight: return 2
        default: return 1
        }
    }

    public var defaultRowSpan: Int {
        switch self {
        case .trackpad: return 5
        case .airMouseRadar: return 4
        case .tapticDial: return 2
        case .mouseLeft, .mouseMiddleWheel, .mouseRight: return 1
        }
    }

    public var title: String {
        switch self {
        case .trackpad: return CoreL10n.tr("多指触控板")
        case .airMouseRadar: return CoreL10n.tr("空中飞鼠")
        case .tapticDial: return CoreL10n.tr("Taptic 旋钮")
        case .mouseLeft: return CoreL10n.tr("鼠标左键")
        case .mouseMiddleWheel: return CoreL10n.tr("中键滚轮")
        case .mouseRight: return CoreL10n.tr("鼠标右键")
        }
    }

    public var subtitle: String {
        switch self {
        case .trackpad: return CoreL10n.tr("滚动/缩放/手势")
        case .airMouseRadar: return CoreL10n.tr("陀螺仪+四向滑板+控制栏")
        case .tapticDial: return CoreL10n.tr("机械棘轮 · 滚动/音量/缩放/帧进")
        case .mouseLeft: return CoreL10n.tr("纯物理按下/抬起")
        case .mouseMiddleWheel: return CoreL10n.tr("惯性滚轮+中键")
        case .mouseRight: return CoreL10n.tr("纯物理按下/抬起")
        }
    }

    public var systemImage: String {
        switch self {
        case .trackpad: return "hand.point.up.left.and.text"
        case .airMouseRadar: return "scope"
        case .tapticDial: return "dial.high.fill"
        case .mouseLeft: return "cursorarrow.click"
        case .mouseMiddleWheel: return "scroll"
        case .mouseRight: return "cursorarrow.click.2"
        }
    }

    public var requiresAirMouseSensor: Bool {
        self == .airMouseRadar
    }
}

/// App feature modules assignable to any grid slot (pure BLE edition).
public enum ModularFeatureModule: String, CaseIterable, Codable, Hashable, Sendable {
    case fullKeyboard
    case quickShortcutsMenu
    case openDevices

    public var title: String {
        switch self {
        case .fullKeyboard: return CoreL10n.tr("全功能键盘")
        case .quickShortcutsMenu: return CoreL10n.tr("闪电快捷")
        case .openDevices: return CoreL10n.tr("设备连接")
        }
    }

    public var subtitle: String {
        switch self {
        case .fullKeyboard: return CoreL10n.tr("物理键盘 / 系统直输")
        case .quickShortcutsMenu: return CoreL10n.tr("全部功能抽屉")
        case .openDevices: return CoreL10n.tr("主机与配对")
        }
    }

    public var systemImage: String {
        switch self {
        case .fullKeyboard: return "keyboard"
        case .quickShortcutsMenu: return "bolt.fill"
        case .openDevices: return "dot.radiowaves.left.and.right"
        }
    }

    public var defaultColSpan: Int {
        self == .fullKeyboard ? 2 : 1
    }
}

/// Presentation clicker actions (PPT / Keynote / Google Slides) assignable as standalone modular tiles.
public enum ModularPresenterAction: String, CaseIterable, Codable, Hashable, Sendable {
    case previousSlide
    case nextSlide
    case startPresentation
    case blackScreen
    case exitPresentation

    public var title: String {
        switch self {
        case .previousSlide: return CoreL10n.tr("上一页")
        case .nextSlide: return CoreL10n.tr("下一页")
        case .startPresentation: return CoreL10n.tr("开始放映")
        case .blackScreen: return CoreL10n.tr("黑屏")
        case .exitPresentation: return CoreL10n.tr("退出放映")
        }
    }

    public var subtitle: String {
        switch self {
        case .previousSlide: return CoreL10n.tr("← 翻页")
        case .nextSlide: return CoreL10n.tr("→ 翻页")
        case .startPresentation: return "PPT / Keynote"
        case .blackScreen: return CoreL10n.tr("B 键黑屏")
        case .exitPresentation: return CoreL10n.tr("Esc 结束")
        }
    }

    public var systemImage: String {
        switch self {
        case .previousSlide: return "chevron.left"
        case .nextSlide: return "chevron.right"
        case .startPresentation: return "play.rectangle.fill"
        case .blackScreen: return "moon.fill"
        case .exitPresentation: return "xmark.rectangle.fill"
        }
    }

    public var defaultColSpan: Int {
        switch self {
        case .previousSlide: return 2
        case .nextSlide: return 3
        case .startPresentation, .blackScreen: return 2
        case .exitPresentation: return 1
        }
    }

    public var defaultRowSpan: Int {
        switch self {
        case .previousSlide, .nextSlide: return 3
        default: return 1
        }
    }
}

/// Full-screen landscape-only console gamepad components (each occupies the entire panel as a complete physical controller).
public enum ModularGamepadWidget: String, CaseIterable, Codable, Hashable, Sendable {
    case xboxController
    case switchJoyConController
    case joyConLeftController
    case joyConRightController
    case pspController

    public var minColSpan: Int { ModularPanelPreset.columns }
    public var minRowSpan: Int { ModularPanelPreset.rows }
    public var defaultColSpan: Int { ModularPanelPreset.columns }
    public var defaultRowSpan: Int { ModularPanelPreset.rows }

    public var title: String {
        switch self {
        case .xboxController: return "Xbox 手柄"
        case .switchJoyConController: return "Switch 手柄"
        case .joyConLeftController: return "Joy-Con L"
        case .joyConRightController: return "Joy-Con R"
        case .pspController: return "PSP-3000"
        }
    }

    public var subtitle: String {
        switch self {
        case .xboxController: return CoreL10n.tr("全屏横屏 · Xbox Series X|S")
        case .switchJoyConController: return CoreL10n.tr("全屏横屏 · 双 Joy-Con")
        case .joyConLeftController: return CoreL10n.tr("横竖双态 · 左单柄（电光蓝）")
        case .joyConRightController: return CoreL10n.tr("横竖双态 · 右单柄（电光红）")
        case .pspController: return CoreL10n.tr("全屏横屏 · PSP 经典掌机")
        }
    }

    public var supportsBothOrientations: Bool {
        switch self {
        case .joyConLeftController, .joyConRightController:
            return true
        case .xboxController, .switchJoyConController, .pspController:
            return false
        }
    }

    public var systemImage: String {
        switch self {
        case .xboxController: return "gamecontroller.fill"
        case .switchJoyConController: return "gamecontroller.fill"
        case .joyConLeftController: return "l.joystick.tilt.left.fill"
        case .joyConRightController: return "r.joystick.tilt.right.fill"
        case .pspController: return "gamecontroller"
        }
    }
}

/// Top-level categories inside the Modular Component Picker sheet (swipeable left/right).
public enum ModularComponentCategory: String, CaseIterable, Identifiable, Sendable {
    case interactive
    case customModules
    case editingShortcuts
    case browserShortcuts
    case systemShortcuts
    case mediaAndPresenter
    case controlAndFunctionKeys
    case lettersAndSymbols
    case gamepad

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .interactive: return CoreL10n.tr("核心交互")
        case .customModules: return CoreL10n.tr("功能模块")
        case .editingShortcuts: return CoreL10n.tr("编辑缩放")
        case .browserShortcuts: return CoreL10n.tr("浏览标签")
        case .systemShortcuts: return CoreL10n.tr("系统窗口")
        case .mediaAndPresenter: return CoreL10n.tr("媒体演示")
        case .controlAndFunctionKeys: return CoreL10n.tr("控制与F键")
        case .lettersAndSymbols: return CoreL10n.tr("字母符号")
        case .gamepad: return CoreL10n.tr("游戏手柄")
        }
    }
}

/// Named subsection inside a modular component picker tab.
public struct ModularComponentSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let items: [ModularPanelItem]

    public init(id: String, title: String, items: [ModularPanelItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// Any widget that can live on the unified 5×12 modular canvas.
public enum ModularPanelItem: Codable, Hashable, Identifiable, Sendable {
    case interactive(ModularInteractiveWidget)
    case module(ModularFeatureModule)
    case presenter(ModularPresenterAction)
    case gamepad(ModularGamepadWidget)
    case subpanel(ModularSubpanelDefinition)
    case shortcut(ComboShortcutAction)
    case media(ComboMediaAction)
    case plainKey(UInt8)
    case plainModifier(UInt8)
    case plainFn

    public var id: String {
        switch self {
        case .interactive(let w): return "interactive:\(w.rawValue)"
        case .module(let m): return "module:\(m.rawValue)"
        case .presenter(let p): return "presenter:\(p.rawValue)"
        case .gamepad(let g): return "gamepad:\(g.rawValue)"
        case .subpanel(let def): return "subpanel:\(def.title):\(def.gridColumns)x\(def.gridRows):\(def.widgets.count)"
        case .shortcut(let s): return "shortcut:\(s.rawValue)"
        case .media(let m): return "media:\(m.rawValue)"
        case .plainKey(let code): return "key:\(code)"
        case .plainModifier(let mod): return "mod:\(mod)"
        case .plainFn: return "fn:globe"
        }
    }

    public var minColSpan: Int {
        switch self {
        case .interactive(let w): return w.minColSpan
        case .gamepad(let g): return g.minColSpan
        default: return 1
        }
    }

    public var minRowSpan: Int {
        switch self {
        case .interactive(let w): return w.minRowSpan
        case .gamepad(let g): return g.minRowSpan
        default: return 1
        }
    }

    public var defaultColSpan: Int {
        switch self {
        case .interactive(let w): return w.defaultColSpan
        case .module(let m): return m.defaultColSpan
        case .presenter(let p): return p.defaultColSpan
        case .gamepad(let g): return g.defaultColSpan
        default: return 1
        }
    }

    public var defaultRowSpan: Int {
        switch self {
        case .interactive(let w): return w.defaultRowSpan
        case .presenter(let p): return p.defaultRowSpan
        case .gamepad(let g): return g.defaultRowSpan
        default: return 1
        }
    }

    public var isPlainPhysicalKey: Bool {
        switch self {
        case .plainKey, .plainModifier, .plainFn: return true
        default: return false
        }
    }

    public var isInteractiveWidget: Bool {
        if case .interactive = self { return true }
        return false
    }

    public var isCustomModuleItem: Bool {
        if case .module = self { return true }
        return false
    }

    public var isPresenterItem: Bool {
        if case .presenter = self { return true }
        return false
    }

    public var isGamepadWidget: Bool {
        if case .gamepad = self { return true }
        return false
    }

    public var isSubpanel: Bool {
        if case .subpanel = self { return true }
        return false
    }

    public var requiresAirMouseSensor: Bool {
        switch self {
        case .interactive(let w): return w.requiresAirMouseSensor
        case .subpanel(let def): return def.widgets.contains { $0.item.requiresAirMouseSensor }
        default: return false
        }
    }

    public var requiresGamepadCapability: Bool {
        isGamepadWidget
    }

    public var keyCode: HIDKeyCode? {
        if case .plainKey(let raw) = self { return HIDKeyCode(rawValue: raw) }
        return nil
    }

    public var modifier: KeyboardModifiers? {
        if case .plainModifier(let raw) = self { return KeyboardModifiers(rawValue: raw) }
        return nil
    }

    public func title(for deviceType: HostDeviceType) -> String {
        switch self {
        case .interactive(let w): return w.title
        case .module(let m): return m.title
        case .presenter(let p): return p.title
        case .gamepad(let g): return g.title
        case .subpanel(let def): return def.localizedTitle
        case .shortcut(let s): return ComboBarItem.shortcut(s).title(for: deviceType)
        case .media(let m): return ComboBarItem.media(m).title(for: deviceType)
        case .plainKey(let k): return ComboBarItem.plainKey(k).title(for: deviceType)
        case .plainModifier(let m): return ComboBarItem.plainModifier(m).title(for: deviceType)
        case .plainFn: return "Fn"
        }
    }

    public func subtitle(for deviceType: HostDeviceType) -> String {
        switch self {
        case .interactive(let w): return w.subtitle
        case .module(let m): return m.subtitle
        case .presenter(let p): return p.subtitle
        case .gamepad(let g): return g.subtitle
        case .subpanel(let def): return CoreL10n.tr("子面板 %lld×%lld", Int64(def.gridColumns), Int64(def.gridRows))
        case .shortcut(let s): return ComboBarItem.shortcut(s).subtitle(for: deviceType)
        case .media(let m): return ComboBarItem.media(m).subtitle(for: deviceType)
        case .plainKey, .plainModifier, .plainFn: return CoreL10n.tr("普通键")
        }
    }

    public func systemImage(for deviceType: HostDeviceType) -> String {
        switch self {
        case .interactive(let w): return w.systemImage
        case .module(let m): return m.systemImage
        case .presenter(let p): return p.systemImage
        case .gamepad(let g): return g.systemImage
        case .subpanel: return "square.grid.2x2.fill"
        case .shortcut(let s): return ComboBarItem.shortcut(s).systemImage(for: deviceType)
        case .media(let m): return ComboBarItem.media(m).systemImage(for: deviceType)
        case .plainKey(let k): return ComboBarItem.plainKey(k).systemImage(for: deviceType)
        case .plainModifier(let m): return ComboBarItem.plainModifier(m).systemImage(for: deviceType)
        case .plainFn: return "globe"
        }
    }

    public var asLegacyComboBarItem: ComboBarItem? {
        switch self {
        case .shortcut(let s): return .shortcut(s)
        case .media(let m): return .media(m)
        case .plainKey(let k): return .plainKey(k)
        case .plainModifier(let m): return .plainModifier(m)
        case .plainFn: return .plainFn
        case .module(.fullKeyboard): return .openKeyboard
        default: return nil
        }
    }
}

public enum ModularComponentCatalog {
    public static func sections(in category: ModularComponentCategory) -> [ModularComponentSection] {
        switch category {
        case .interactive:
            return [
                ModularComponentSection(
                    id: "interactive",
                    title: "核心交互组件",
                    items: ModularInteractiveWidget.allCases.map { .interactive($0) }
                )
            ]

        case .customModules:
            return [
                ModularComponentSection(
                    id: "modules-subpanels",
                    title: "可配置子面板（一层嵌套）",
                    items: [
                        .subpanel(ModularSubpanelDefinition.defaultQuickToolsSubpanel()),
                        .subpanel(ModularSubpanelDefinition(title: "空白子面板", gridColumns: 4, gridRows: 3, autoDismiss: false, widgets: []))
                    ]
                ),
                ModularComponentSection(
                    id: "modules-core",
                    title: "功能模块",
                    items: ModularFeatureModule.allCases
                        .filter { $0 != .quickShortcutsMenu }
                        .map { .module($0) }
                )
            ]

        case .editingShortcuts:
            return [
                ModularComponentSection(
                    id: "editing",
                    title: "编辑与缩放",
                    items: ComboShortcutAction.actions(in: .editing).map { .shortcut($0) }
                )
            ]

        case .browserShortcuts:
            return [
                ModularComponentSection(
                    id: "browser",
                    title: "浏览与标签",
                    items: ComboShortcutAction.actions(in: .browser).map { .shortcut($0) }
                )
            ]

        case .systemShortcuts:
            return [
                ModularComponentSection(
                    id: "system",
                    title: "系统与窗口",
                    items: ComboShortcutAction.actions(in: .system).map { .shortcut($0) }
                )
            ]

        case .mediaAndPresenter:
            return [
                ModularComponentSection(
                    id: "media",
                    title: "影音与亮度控制",
                    items: ComboMediaAction.allCases.map { .media($0) }
                ),
                ModularComponentSection(
                    id: "presenter",
                    title: "PPT / Keynote 演示翻页",
                    items: ModularPresenterAction.allCases.map { .presenter($0) }
                )
            ]

        case .controlAndFunctionKeys:
            return ComboBarCatalog.sections(in: .controlAndFunctionKeys).map { sec in
                ModularComponentSection(
                    id: sec.id,
                    title: sec.title,
                    items: sec.items.compactMap { Self.fromLegacy($0) }
                )
            }

        case .lettersAndSymbols:
            return ComboBarCatalog.sections(in: .lettersAndSymbols).map { sec in
                ModularComponentSection(
                    id: sec.id,
                    title: sec.title,
                    items: sec.items.compactMap { Self.fromLegacy($0) }
                )
            }

        case .gamepad:
            return [
                ModularComponentSection(
                    id: "gamepad",
                    title: "全屏游戏手柄（横屏）",
                    items: ModularGamepadWidget.allCases.map { .gamepad($0) }
                )
            ]
        }
    }

    public static func items(in category: ModularComponentCategory) -> [ModularPanelItem] {
        sections(in: category).flatMap(\.items)
    }

    private static func fromLegacy(_ item: ComboBarItem) -> ModularPanelItem? {
        switch item {
        case .shortcut(let s): return .shortcut(s)
        case .media(let m): return .media(m)
        case .plainKey(let k): return .plainKey(k)
        case .plainModifier(let m): return .plainModifier(m)
        case .plainFn: return .plainFn
        case .openKeyboard: return .module(.fullKeyboard)
        case .customModule: return nil
        }
    }
}

// MARK: - Unified 5×12 Modular Panel Grid Engine

/// A single placed widget inside a 5-column × 12-row modular panel.
public struct ModularWidgetPlacement: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var item: ModularPanelItem
    public var row: Int
    public var col: Int
    public var colSpan: Int
    public var rowSpan: Int

    public init(
        id: UUID = UUID(),
        item: ModularPanelItem,
        row: Int,
        col: Int,
        colSpan: Int? = nil,
        rowSpan: Int? = nil
    ) {
        self.id = id
        self.item = item
        self.row = row
        self.col = col
        self.colSpan = max(item.minColSpan, colSpan ?? item.defaultColSpan)
        self.rowSpan = max(item.minRowSpan, rowSpan ?? item.defaultRowSpan)
    }

    public func occupies(row r: Int, col c: Int) -> Bool {
        r >= row && r < row + rowSpan && c >= col && c < col + colSpan
    }

    public func overlaps(_ other: ModularWidgetPlacement) -> Bool {
        let rowOverlap = row < other.row + other.rowSpan && other.row < row + rowSpan
        let colOverlap = col < other.col + other.colSpan && other.col < col + colSpan
        return rowOverlap && colOverlap
    }

    public var sizeLabel: String {
        "\(colSpan)×\(rowSpan)"
    }
}

/// Fixed screen orientation for user-created custom panels (chosen at creation time and immutable).
public enum ModularPanelOrientation: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case portrait
    case landscape

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .portrait: return CoreL10n.tr("竖屏")
        case .landscape: return CoreL10n.tr("横屏")
        }
    }

    public var systemImage: String {
        switch self {
        case .portrait: return "rectangle.portrait"
        case .landscape: return "rectangle"
        }
    }
}

/// Display form-factor class driving responsive built-in layouts:
/// - `.compact`: standard iPhone & iPhone Duo folded cover screen (`shortSide < 520pt`, 5×12 / 12×5)
/// - `.expanded`: iPhone Duo unfolded inner display (`669×951 pt`) & iPad (`shortSide >= 520pt`, 8×10 / 10×7)
public enum ModularScreenClass: String, CaseIterable, Codable, Hashable, Sendable {
    case compact
    case expanded

    public static func classify(canvasWidth: Double, canvasHeight: Double) -> ModularScreenClass {
        let shortSide = min(canvasWidth, canvasHeight)
        return shortSide >= 520.0 ? .expanded : .compact
    }

    public func defaultDimensions(for orientation: ModularPanelOrientation) -> ModularPanelGridDimensions {
        switch (self, orientation) {
        case (.compact, .portrait):
            return ModularPanelGridDimensions(columns: 5, rows: 12)
        case (.compact, .landscape):
            return ModularPanelGridDimensions(columns: 12, rows: 5)
        case (.expanded, .portrait):
            return ModularPanelGridDimensions(columns: 8, rows: 10)
        case (.expanded, .landscape):
            return ModularPanelGridDimensions(columns: 10, rows: 7)
        }
    }
}

/// Adaptive grid dimensions (`columns × rows`) for any device screen size & orientation
/// (e.g. iPhone portrait `5×12`, iPhone landscape `12×5`, iPad portrait `9×12`, iPad landscape `13×8`).
public struct ModularPanelGridDimensions: Codable, Hashable, Sendable {
    public let columns: Int
    public let rows: Int

    public static let defaultPortrait = ModularPanelGridDimensions(columns: 5, rows: 12)
    public static let defaultLandscape = ModularPanelGridDimensions(columns: 12, rows: 5)

    public init(columns: Int, rows: Int) {
        self.columns = max(4, min(16, columns))
        self.rows = max(4, min(16, rows))
    }

    public var label: String {
        "\(columns)×\(rows)"
    }

    /// Computes touch-friendly `(columns × rows)` adapted to the current device's canvas dimensions and target orientation.
    public static func recommended(
        canvasWidth: Double,
        canvasHeight: Double,
        orientation: ModularPanelOrientation
    ) -> ModularPanelGridDimensions {
        let shortSide = min(canvasWidth, canvasHeight)
        let longSide = max(canvasWidth, canvasHeight)
        guard shortSide > 100, longSide > 100 else {
            return orientation == .landscape ? .defaultLandscape : .defaultPortrait
        }

        let targetW = (orientation == .landscape) ? longSide : shortSide
        let targetH = (orientation == .landscape) ? shortSide : longSide

        // Phone form factor (short side < 520pt): symmetric short/long axis cell pitch yields exact 5×12 (portrait)
        // and 12×5 (landscape) regardless of which orientation the user is holding the phone when creating the panel.
        if shortSide < 520 {
            let shortCount = max(5, min(14, Int((shortSide / 72.0).rounded())))
            let longCount = max(5, min(14, Int((longSide / 60.0).rounded())))
            return (orientation == .landscape)
                ? ModularPanelGridDimensions(columns: longCount, rows: shortCount)
                : ModularPanelGridDimensions(columns: shortCount, rows: longCount)
        }

        // Tablet / iPad / Duo form factor (short side >= 520pt): balanced ~88pt cells across both axes.
        let tabletCell: Double = 88.0
        let cols = max(6, min(14, Int((targetW / tabletCell).rounded())))
        let rows = max(6, min(14, Int((targetH / tabletCell).rounded())))
        return ModularPanelGridDimensions(columns: cols, rows: rows)
    }
}

/// Complete user-customizable modular panel preset (built-in Combo, built-in Air Mouse, or user-created).
/// Every cell in the `gridColumns × gridRows` grid is free except the bottom-right cell
/// `(customizeRow, customizeCol)` which is permanently reserved for the 1×1 Customize/Done button.
public struct ModularPanelPreset: Identifiable, Codable, Hashable, Sendable {
    public static let columns = 5
    public static let rows = 12
    public static let customizeRow = 11
    public static let customizeCol = 4

    public static let systemBuiltInGroup = "系统自带"
    public static let defaultCustomGroup = "自定义"
    public static let reservedGroupNames: Set<String> = ["全部", "已置顶", "系统自带"]

    public static let defaultCategoryKeyboardMouse = "键鼠与演示"
    public static let defaultCategoryTabletTV = "平板与电视"
    public static let defaultCategoryGamepad = "游戏手柄"
    public static let defaultCategoryCustom = "自定义"

    public static let comboBuiltInID = "builtin.combo"
    public static let comboLandscapeBuiltInID = "builtin.combo.landscape"
    public static let airMouseBuiltInID = "builtin.airMouse"
    public static let airMouseLandscapeBuiltInID = "builtin.airMouse.landscape"
    public static let mediaPresenterBuiltInID = "builtin.mediaPresenter"
    public static let creativeDialBuiltInID = "builtin.creativeDial"
    public static let iPadBuiltInID = "builtin.ipad"
    public static let androidTabletBuiltInID = "builtin.androidTablet"
    public static let androidTVBuiltInID = "builtin.androidTV"
    public static let xboxGamepadBuiltInID = "builtin.gamepad.xbox"
    public static let switchGamepadBuiltInID = "builtin.gamepad.switch"
    public static let joyConLeftGamepadBuiltInID = "builtin.gamepad.joycon.left"
    public static let joyConRightGamepadBuiltInID = "builtin.gamepad.joycon.right"
    public static let pspGamepadBuiltInID = "builtin.gamepad.psp"

    /// Returns the dedicated built-in preset recommended when first connecting to a given host OS.
    public static func recommendedBuiltInPresetID(for deviceType: HostDeviceType) -> String {
        switch deviceType {
        case .iPadOS:
            return iPadBuiltInID
        case .androidTablet:
            return androidTabletBuiltInID
        case .androidTV:
            return androidTVBuiltInID
        case .macOS, .windows:
            return comboBuiltInID
        }
    }

    public var id: String
    public var name: String
    public var systemImage: String
    public var isBuiltIn: Bool
    /// Level-1 panel group (e.g. "系统自带", "自定义", or user-defined group).
    public var group: String?
    /// Optional Level-2 subgroup inside `group`.
    public var subgroup: String?
    /// When true, pinned at top of its group/subgroup and aggregated in "已置顶" under "全部".
    public var isPinned: Bool?
    /// Optional OS scope tag for custom panels (`nil`/empty = universal across all OSes).
    public var compatibleDeviceTypes: [HostDeviceType]?
    /// Immutable orientation lock for this panel.
    public let lockedOrientation: ModularPanelOrientation?
    /// Immutable grid column count chosen for this panel's screen size & orientation (e.g. 5 on iPhone portrait, 12 on iPhone landscape).
    public let gridColumns: Int
    /// Immutable grid row count chosen for this panel's screen size & orientation (e.g. 12 on iPhone portrait, 5 on iPhone landscape).
    public let gridRows: Int
    public var widgets: [ModularWidgetPlacement]
    public var radarSwipes: RadarSwipeMapping

    public var pinned: Bool { isPinned == true }

    public var resolvedGroup: String {
        if isBuiltIn { return Self.systemBuiltInGroup }
        if let trimmed = group?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmed.isEmpty,
           !Self.reservedGroupNames.contains(trimmed) {
            return trimmed
        }
        return Self.defaultCustomGroup
    }

    public var resolvedSubgroup: String? {
        if isBuiltIn {
            if fullScreenGamepadConsole != nil { return Self.defaultCategoryGamepad }
            switch id {
            case Self.iPadBuiltInID, Self.androidTabletBuiltInID, Self.androidTVBuiltInID:
                return Self.defaultCategoryTabletTV
            default:
                return Self.defaultCategoryKeyboardMouse
            }
        }
        if let trimmed = subgroup?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            return trimmed
        }
        return nil
    }

    public static func normalizeCompatibleDeviceTypes(_ types: [HostDeviceType]?) -> [HostDeviceType]? {
        guard let types, !types.isEmpty else { return nil }
        var seen = Set<HostDeviceType>()
        let unique = HostDeviceType.allCases.filter { types.contains($0) && seen.insert($0).inserted }
        if unique.isEmpty || unique.count == HostDeviceType.allCases.count {
            return nil
        }
        return unique
    }

    public var resolvedCompatibleDeviceTypes: [HostDeviceType]? {
        guard !isBuiltIn else { return nil }
        return Self.normalizeCompatibleDeviceTypes(compatibleDeviceTypes)
    }

    public var isUniversalCompatibility: Bool {
        resolvedCompatibleDeviceTypes == nil
    }

    public func isCompatible(with deviceType: HostDeviceType) -> Bool {
        guard let restricted = resolvedCompatibleDeviceTypes else { return true }
        return restricted.contains(deviceType)
    }

    /// Display name localized for built-in presets while preserving user-created custom panel names verbatim.
    public var localizedName: String {
        isBuiltIn ? CoreL10n.tr(name) : name
    }

    public var compatibilityBadgeTitle: String? {
        guard let restricted = resolvedCompatibleDeviceTypes else { return nil }
        if restricted == [.macOS] { return CoreL10n.tr("Mac 专用") }
        if restricted == [.windows] { return CoreL10n.tr("Windows 专用") }
        if restricted == [.iPadOS] { return CoreL10n.tr("iPad 专用") }
        if restricted == [.androidTablet] { return CoreL10n.tr("Android 平板专用") }
        if restricted == [.androidTV] { return CoreL10n.tr("Android TV 专用") }
        if Set(restricted) == Set([.androidTablet, .androidTV]) { return CoreL10n.tr("Android 专用") }
        let labels = restricted.map { dt -> String in
            switch dt {
            case .macOS: return "Mac"
            case .windows: return "Win"
            case .iPadOS: return "iPad"
            case .androidTablet: return "Android"
            case .androidTV: return "TV"
            }
        }
        return CoreL10n.tr("%@ 专用", labels.joined(separator: " · "))
    }

    public var compatibilityBadgeIcon: String? {
        guard let restricted = resolvedCompatibleDeviceTypes else { return nil }
        if restricted == [.macOS] { return "laptopcomputer" }
        if restricted == [.windows] { return "pc" }
        if restricted == [.iPadOS] { return "ipad" }
        if restricted == [.androidTV] { return "tv" }
        if Set(restricted).isSubset(of: [.androidTablet, .androidTV]) { return "tablet.landscape" }
        return "desktopcomputer"
    }

    public var gridDimensions: ModularPanelGridDimensions {
        ModularPanelGridDimensions(columns: gridColumns, rows: gridRows)
    }

    public var customizeRow: Int { gridRows - 1 }
    public var customizeCol: Int { gridColumns - 1 }

    public init(
        id: String,
        name: String,
        systemImage: String = "square.grid.3x3.topleft.filled",
        isBuiltIn: Bool = false,
        group: String? = nil,
        subgroup: String? = nil,
        isPinned: Bool? = nil,
        compatibleDeviceTypes: [HostDeviceType]? = nil,
        lockedOrientation: ModularPanelOrientation? = nil,
        gridColumns: Int? = nil,
        gridRows: Int? = nil,
        widgets: [ModularWidgetPlacement],
        radarSwipes: RadarSwipeMapping = .default
    ) {
        self.id = id
        self.name = name
        self.systemImage = systemImage
        self.isBuiltIn = isBuiltIn
        let trimmedGroup = group?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.group = (trimmedGroup?.isEmpty == false) ? trimmedGroup : nil
        let trimmedSub = subgroup?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.subgroup = (trimmedSub?.isEmpty == false) ? trimmedSub : nil
        self.isPinned = (isPinned == true) ? true : nil
        self.compatibleDeviceTypes = isBuiltIn ? nil : Self.normalizeCompatibleDeviceTypes(compatibleDeviceTypes)
        let hasConsole = widgets.contains {
            if case .gamepad = $0.item { return true }
            return false
        }
        let resolvedOrientation: ModularPanelOrientation = hasConsole ? .landscape : (lockedOrientation ?? .portrait)
        self.lockedOrientation = resolvedOrientation

        let defaultDims: ModularPanelGridDimensions = (resolvedOrientation == .landscape && !hasConsole)
            ? .defaultLandscape
            : .defaultPortrait
        let cols = max(4, min(16, gridColumns ?? defaultDims.columns))
        let rows = max(4, min(16, gridRows ?? defaultDims.rows))
        self.gridColumns = cols
        self.gridRows = rows
        self.widgets = Self.sanitized(widgets, columns: cols, rows: rows)
        self.radarSwipes = radarSwipes
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case systemImage
        case isBuiltIn
        case group
        case subgroup
        case isPinned
        case compatibleDeviceTypes
        case lockedOrientation
        case gridColumns
        case gridRows
        case widgets
        case radarSwipes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let name = try container.decode(String.self, forKey: .name)
        let systemImage = try container.decodeIfPresent(String.self, forKey: .systemImage) ?? "square.grid.3x3.topleft.filled"
        let isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        let group = try container.decodeIfPresent(String.self, forKey: .group)
        let subgroup = try container.decodeIfPresent(String.self, forKey: .subgroup)
        let isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned)
        let compatTypes = try container.decodeIfPresent([HostDeviceType].self, forKey: .compatibleDeviceTypes)
        let decodedOrientation = try container.decodeIfPresent(ModularPanelOrientation.self, forKey: .lockedOrientation)
        let decodedColumns = try container.decodeIfPresent(Int.self, forKey: .gridColumns)
        let decodedRows = try container.decodeIfPresent(Int.self, forKey: .gridRows)
        let widgets = try container.decode([ModularWidgetPlacement].self, forKey: .widgets)
        let radarSwipes = try container.decodeIfPresent(RadarSwipeMapping.self, forKey: .radarSwipes) ?? .default

        let hasConsole = widgets.contains {
            if case .gamepad = $0.item { return true }
            return false
        }
        let resolvedOrientation: ModularPanelOrientation = hasConsole ? .landscape : (decodedOrientation ?? .portrait)
        let resolvedCols: Int
        let resolvedRows: Int
        let resolvedWidgets: [ModularWidgetPlacement]
        if let decodedColumns, let decodedRows {
            resolvedCols = decodedColumns
            resolvedRows = decodedRows
            resolvedWidgets = widgets
        } else if !isBuiltIn && resolvedOrientation == .landscape && !hasConsole {
            resolvedCols = ModularPanelGridDimensions.defaultLandscape.columns
            resolvedRows = ModularPanelGridDimensions.defaultLandscape.rows
            resolvedWidgets = Self.repacked(widgets, intoColumns: resolvedCols, rows: resolvedRows)
        } else {
            resolvedCols = Self.columns
            resolvedRows = Self.rows
            resolvedWidgets = widgets
        }
        self.init(
            id: id,
            name: name,
            systemImage: systemImage,
            isBuiltIn: isBuiltIn,
            group: group,
            subgroup: subgroup,
            isPinned: isPinned,
            compatibleDeviceTypes: compatTypes,
            lockedOrientation: resolvedOrientation,
            gridColumns: resolvedCols,
            gridRows: resolvedRows,
            widgets: resolvedWidgets,
            radarSwipes: radarSwipes
        )
    }

    public var requiresAirMouseSensor: Bool {
        widgets.contains { $0.item.requiresAirMouseSensor }
    }

    public var fullScreenGamepadConsole: ModularGamepadWidget? {
        for widget in widgets {
            if case .gamepad(let console) = widget.item {
                return console
            }
        }
        return nil
    }

    public var requiresGamepadCapability: Bool {
        fullScreenGamepadConsole != nil
    }

    public var supportsFlexibleOrientation: Bool {
        fullScreenGamepadConsole?.supportsBothOrientations ?? false
    }

    public var effectiveOrientationLock: ModularPanelOrientation {
        if fullScreenGamepadConsole != nil {
            return .landscape
        }
        return lockedOrientation ?? .portrait
    }

    public var enforcedOrientationLock: ModularPanelOrientation? {
        supportsFlexibleOrientation ? nil : effectiveOrientationLock
    }

    public var requiresLandscapeOnly: Bool {
        enforcedOrientationLock == .landscape
    }

    public var hasTrackpadWidget: Bool {
        widgets.contains { $0.item == .interactive(.trackpad) }
    }

    public static func isReservedCustomizeCell(row: Int, col: Int) -> Bool {
        isReservedCustomizeCell(row: row, col: col, columns: columns, rows: rows)
    }

    public static func isReservedCustomizeCell(row: Int, col: Int, columns: Int, rows: Int) -> Bool {
        row == rows - 1 && col == columns - 1
    }

    public func isReservedCustomizeCell(row: Int, col: Int) -> Bool {
        Self.isReservedCustomizeCell(row: row, col: col, columns: gridColumns, rows: gridRows)
    }

    public static func isValidRect(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
        isValidRect(row: row, col: col, colSpan: colSpan, rowSpan: rowSpan, columns: columns, rows: rows)
    }

    public static func isValidRect(
        row: Int,
        col: Int,
        colSpan: Int,
        rowSpan: Int,
        columns: Int,
        rows: Int
    ) -> Bool {
        guard colSpan >= 1, rowSpan >= 1,
              row >= 0, col >= 0,
              row + rowSpan <= rows,
              col + colSpan <= columns else {
            return false
        }
        let resRow = rows - 1
        let resCol = columns - 1
        let hitsCustomize = (resRow >= row && resRow < row + rowSpan)
            && (resCol >= col && resCol < col + colSpan)
        return !hitsCustomize
    }

    public func isValidRect(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
        Self.isValidRect(
            row: row,
            col: col,
            colSpan: colSpan,
            rowSpan: rowSpan,
            columns: gridColumns,
            rows: gridRows
        )
    }

    public func widget(atRow row: Int, col: Int) -> ModularWidgetPlacement? {
        widgets.first { $0.occupies(row: row, col: col) }
    }

    public func widget(withID id: UUID) -> ModularWidgetPlacement? {
        widgets.first { $0.id == id }
    }

    public func emptyCells() -> [(row: Int, col: Int)] {
        var out: [(Int, Int)] = []
        for r in 0..<gridRows {
            for c in 0..<gridColumns {
                if isReservedCustomizeCell(row: r, col: c) { continue }
                if widget(atRow: r, col: c) == nil {
                    out.append((r, c))
                }
            }
        }
        return out
    }

    /// Inserts a new widget at `(row, col)` (using its default size when it fits, or minimum size),
    /// relocating any colliding neighbors cleanly.
    @discardableResult
    public mutating func insert(_ item: ModularPanelItem, atRow row: Int, col: Int) -> UUID? {
        if item.isGamepadWidget {
            let full = ModularWidgetPlacement(
                item: item,
                row: 0,
                col: 0,
                colSpan: gridColumns,
                rowSpan: gridRows
            )
            widgets = [full]
            return full.id
        }

        guard !isReservedCustomizeCell(row: row, col: col),
              row >= 0, row < gridRows, col >= 0, col < gridColumns else {
            return nil
        }

        let desiredW = min(gridColumns, max(item.minColSpan, item.defaultColSpan))
        let desiredH = min(gridRows, max(item.minRowSpan, item.defaultRowSpan))
        let minW = min(gridColumns, item.minColSpan)
        let minH = min(gridRows, item.minRowSpan)

        // Pick anchor starting at (row, col), shifting left/up if hitting edges or reserved bottom-right cell.
        guard let rect = Self.resolvePlacementRect(
            preferredRow: row,
            preferredCol: col,
            colSpan: desiredW,
            rowSpan: desiredH,
            columns: gridColumns,
            rows: gridRows
        ) ?? Self.resolvePlacementRect(
            preferredRow: row,
            preferredCol: col,
            colSpan: minW,
            rowSpan: minH,
            columns: gridColumns,
            rows: gridRows
        ) else {
            return nil
        }

        let placed = ModularWidgetPlacement(
            item: item,
            row: rect.row,
            col: rect.col,
            colSpan: rect.colSpan,
            rowSpan: rect.rowSpan
        )
        relocateAndCommit(placed, replacingID: nil)
        return placed.id
    }

    /// Replaces an existing widget's item while keeping its custom `A×B` size (expanding to min span if required).
    @discardableResult
    public mutating func replaceItem(of id: UUID, with item: ModularPanelItem) -> Bool {
        guard let existing = widget(withID: id) else { return false }
        if item.isGamepadWidget {
            let full = ModularWidgetPlacement(
                id: existing.id,
                item: item,
                row: 0,
                col: 0,
                colSpan: gridColumns,
                rowSpan: gridRows
            )
            widgets = [full]
            return true
        }
        let targetColSpan = min(gridColumns, max(item.minColSpan, existing.colSpan))
        let targetRowSpan = min(gridRows, max(item.minRowSpan, existing.rowSpan))
        guard let rect = Self.resolvePlacementRect(
            preferredRow: existing.row,
            preferredCol: existing.col,
            colSpan: targetColSpan,
            rowSpan: targetRowSpan,
            columns: gridColumns,
            rows: gridRows
        ) else {
            return false
        }
        let updated = ModularWidgetPlacement(
            id: existing.id,
            item: item,
            row: rect.row,
            col: rect.col,
            colSpan: rect.colSpan,
            rowSpan: rect.rowSpan
        )
        relocateAndCommit(updated, replacingID: existing.id)
        return true
    }

    public mutating func removeWidget(id: UUID) {
        widgets.removeAll { $0.id == id }
    }

    /// Computes exact snapped `(row, col, colSpan, rowSpan)` rectangle when dragging a widget's corner resize handle `⌟`.
    public func resolvedResizeRect(
        id: UUID,
        colSpan desiredColSpan: Int,
        rowSpan desiredRowSpan: Int
    ) -> (row: Int, col: Int, colSpan: Int, rowSpan: Int)? {
        guard let current = widget(withID: id) else { return nil }
        let clampedW = max(min(gridColumns, current.item.minColSpan), min(gridColumns, desiredColSpan))
        let clampedH = max(min(gridRows, current.item.minRowSpan), min(gridRows, desiredRowSpan))
        if current.colSpan == clampedW && current.rowSpan == clampedH {
            return (current.row, current.col, clampedW, clampedH)
        }
        return Self.resolvePlacementRect(
            preferredRow: current.row,
            preferredCol: current.col,
            colSpan: clampedW,
            rowSpan: clampedH,
            columns: gridColumns,
            rows: gridRows
        )
    }

    @discardableResult
    public mutating func resizeWidget(id: UUID, colSpan newColSpan: Int, rowSpan newRowSpan: Int) -> Bool {
        guard let current = widget(withID: id),
              let rect = resolvedResizeRect(id: id, colSpan: newColSpan, rowSpan: newRowSpan) else {
            return false
        }
        if current.row == rect.row && current.col == rect.col &&
            current.colSpan == rect.colSpan && current.rowSpan == rect.rowSpan {
            return true
        }
        let resized = ModularWidgetPlacement(
            id: current.id,
            item: current.item,
            row: rect.row,
            col: rect.col,
            colSpan: rect.colSpan,
            rowSpan: rect.rowSpan
        )
        relocateAndCommit(resized, replacingID: current.id)
        return true
    }

    /// Moves a widget to `(targetRow, targetCol)`.
    /// - Dropping onto another widget of compatible min-sizes swaps their items (preserving both widgets' sizes);
    ///   otherwise moves the dragged widget to the target coordinates and relocates displaced neighbors.
    @discardableResult
    public mutating func moveOrSwapWidget(id: UUID, toRow targetRow: Int, toCol targetCol: Int) -> Bool {
        guard !isReservedCustomizeCell(row: targetRow, col: targetCol),
              targetRow >= 0, targetRow < gridRows,
              targetCol >= 0, targetCol < gridColumns,
              let moving = widget(withID: id) else {
            return false
        }

        if let target = widget(atRow: targetRow, col: targetCol), target.id != id {
            let canSwapInPlace = target.colSpan >= moving.item.minColSpan &&
                target.rowSpan >= moving.item.minRowSpan &&
                moving.colSpan >= target.item.minColSpan &&
                moving.rowSpan >= target.item.minRowSpan
            if canSwapInPlace,
               let srcIdx = widgets.firstIndex(where: { $0.id == id }),
               let dstIdx = widgets.firstIndex(where: { $0.id == target.id }) {
                let tmp = widgets[srcIdx].item
                widgets[srcIdx].item = widgets[dstIdx].item
                widgets[dstIdx].item = tmp
                return true
            }
        }

        guard let rect = Self.resolvePlacementRect(
            preferredRow: targetRow,
            preferredCol: targetCol,
            colSpan: moving.colSpan,
            rowSpan: moving.rowSpan,
            columns: gridColumns,
            rows: gridRows
        ) else {
            return false
        }
        let moved = ModularWidgetPlacement(
            id: moving.id,
            item: moving.item,
            row: rect.row,
            col: rect.col,
            colSpan: rect.colSpan,
            rowSpan: rect.rowSpan
        )
        relocateAndCommit(moved, replacingID: moving.id)
        return true
    }

    private mutating func relocateAndCommit(_ placed: ModularWidgetPlacement, replacingID: UUID?) {
        let others = widgets.filter { $0.id != replacingID && $0.id != placed.id }
        let colliding = others.filter { $0.overlaps(placed) }
        var next = others.filter { !$0.overlaps(placed) }
        next.append(placed)

        for displaced in colliding {
            if let spot = Self.firstFitOrigin(
                colSpan: displaced.colSpan,
                rowSpan: displaced.rowSpan,
                columns: gridColumns,
                rows: gridRows,
                in: next
            ) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                next.append(moved)
            } else if (displaced.colSpan > displaced.item.minColSpan || displaced.rowSpan > displaced.item.minRowSpan),
                      let minSpot = Self.firstFitOrigin(
                        colSpan: min(gridColumns, displaced.item.minColSpan),
                        rowSpan: min(gridRows, displaced.item.minRowSpan),
                        columns: gridColumns,
                        rows: gridRows,
                        in: next
                      ) {
                var shrunk = displaced
                shrunk.row = minSpot.row
                shrunk.col = minSpot.col
                shrunk.colSpan = min(gridColumns, displaced.item.minColSpan)
                shrunk.rowSpan = min(gridRows, displaced.item.minRowSpan)
                next.append(shrunk)
            }
        }
        widgets = Self.sanitized(next, columns: gridColumns, rows: gridRows)
    }

    private static func resolvePlacementRect(
        preferredRow: Int,
        preferredCol: Int,
        colSpan: Int,
        rowSpan: Int,
        columns: Int,
        rows: Int
    ) -> (row: Int, col: Int, colSpan: Int, rowSpan: Int)? {
        guard colSpan >= 1, rowSpan >= 1, colSpan <= columns, rowSpan <= rows else { return nil }
        let maxR = rows - rowSpan
        let maxC = columns - colSpan
        let startR = max(0, min(preferredRow, maxR))
        let startC = max(0, min(preferredCol, maxC))

        var candidates: [(Int, Int)] = [(startR, startC)]
        for r in stride(from: startR, through: 0, by: -1) {
            for c in stride(from: startC, through: 0, by: -1) {
                if !candidates.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidates.append((r, c))
                }
            }
        }
        for r in 0...maxR {
            for c in 0...maxC {
                if !candidates.contains(where: { $0.0 == r && $0.1 == c }) {
                    candidates.append((r, c))
                }
            }
        }
        for (r, c) in candidates {
            if isValidRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan, columns: columns, rows: rows) {
                return (r, c, colSpan, rowSpan)
            }
        }
        return nil
    }

    private static func firstFitOrigin(
        colSpan: Int,
        rowSpan: Int,
        columns: Int,
        rows: Int,
        in existing: [ModularWidgetPlacement]
    ) -> (row: Int, col: Int)? {
        guard colSpan >= 1, rowSpan >= 1, colSpan <= columns, rowSpan <= rows else { return nil }
        for r in 0...(rows - rowSpan) {
            for c in 0...(columns - colSpan) {
                guard isValidRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan, columns: columns, rows: rows) else { continue }
                let probe = ModularWidgetPlacement(
                    item: .module(.fullKeyboard),
                    row: r,
                    col: c,
                    colSpan: colSpan,
                    rowSpan: rowSpan
                )
                if !existing.contains(where: { $0.overlaps(probe) }) {
                    return (r, c)
                }
            }
        }
        return nil
    }

    private static func sanitized(
        _ raw: [ModularWidgetPlacement],
        columns: Int,
        rows: Int
    ) -> [ModularWidgetPlacement] {
        if let fullConsole = raw.first(where: { $0.item.isGamepadWidget }) {
            return [
                ModularWidgetPlacement(
                    id: fullConsole.id,
                    item: fullConsole.item,
                    row: 0,
                    col: 0,
                    colSpan: columns,
                    rowSpan: rows
                )
            ]
        }
        var accepted: [ModularWidgetPlacement] = []
        for w in raw {
            guard isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan, columns: columns, rows: rows) else { continue }
            if !accepted.contains(where: { $0.overlaps(w) }) {
                accepted.append(w)
            }
        }
        return accepted.sorted {
            if $0.row != $1.row { return $0.row < $1.row }
            return $0.col < $1.col
        }
    }

    /// Cleanly repacks widgets from one grid size (e.g. `5×12` portrait) into another (e.g. `12×5` landscape or `13×8` iPad)
    /// without dropping controls or colliding with the bottom-right reserved Customize cell.
    public static func repacked(
        _ source: [ModularWidgetPlacement],
        intoColumns columns: Int,
        rows: Int
    ) -> [ModularWidgetPlacement] {
        if let fullConsole = source.first(where: { $0.item.isGamepadWidget }) {
            return [
                ModularWidgetPlacement(
                    id: UUID(),
                    item: fullConsole.item,
                    row: 0,
                    col: 0,
                    colSpan: columns,
                    rowSpan: rows
                )
            ]
        }
        var placed: [ModularWidgetPlacement] = []
        for w in source {
            let desiredW = min(columns, max(w.item.minColSpan, w.colSpan))
            let desiredH = min(rows, max(w.item.minRowSpan, w.rowSpan))
            let minW = min(columns, w.item.minColSpan)
            let minH = min(rows, w.item.minRowSpan)
            if let origin = firstFitOrigin(colSpan: desiredW, rowSpan: desiredH, columns: columns, rows: rows, in: placed) {
                placed.append(ModularWidgetPlacement(
                    id: UUID(),
                    item: w.item,
                    row: origin.row,
                    col: origin.col,
                    colSpan: desiredW,
                    rowSpan: desiredH
                ))
            } else if let origin = firstFitOrigin(colSpan: minW, rowSpan: minH, columns: columns, rows: rows, in: placed) {
                placed.append(ModularWidgetPlacement(
                    id: UUID(),
                    item: w.item,
                    row: origin.row,
                    col: origin.col,
                    colSpan: minW,
                    rowSpan: minH
                ))
            }
        }
        return sanitized(placed, columns: columns, rows: rows)
    }

    // MARK: - Default Built-In Panel Presets

    private static func stableWidget(
        _ item: ModularPanelItem,
        row: Int,
        col: Int,
        colSpan: Int? = nil,
        rowSpan: Int? = nil
    ) -> ModularWidgetPlacement {
        let hex = String(format: "00000000-0000-4000-A000-00000000%02X%02X", row, col)
        return ModularWidgetPlacement(
            id: UUID(uuidString: hex) ?? UUID(),
            item: item,
            row: row,
            col: col,
            colSpan: colSpan,
            rowSpan: rowSpan
        )
    }

    public static func defaultComboPreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedComboPreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..6 (5×7): Enlarged buttonless multi-touch Trackpad (tap/2-finger click/scroll directly on pad)
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 7),

            // Row 7: Full Keyboard (2×1) + Physical Fn + App Switch + Spotlight
            stableWidget(.module(.fullKeyboard), row: 7, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainFn, row: 7, col: 2),
            stableWidget(.shortcut(.appSwitch), row: 7, col: 3),
            stableWidget(.shortcut(.spotlight), row: 7, col: 4),

            // Row 8: Clean Editing Strip + Tall ISO-style Enter (1×2 spanning rows 8..9)
            stableWidget(.shortcut(.copy), row: 8, col: 0),
            stableWidget(.shortcut(.paste), row: 8, col: 1),
            stableWidget(.shortcut(.undo), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 8, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 8, col: 4, colSpan: 1, rowSpan: 2),

            // Row 9: Esc + Isolated Inverted-T Up Arrow (intentional empty shoulders at (9, 1) and (9, 3))
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 2),

            // Row 10: Tab + Inverted-T Left / Down / Right + Screenshot
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 10, col: 0),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 10, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 10, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 10, col: 3),
            stableWidget(.shortcut(.screenshot), row: 10, col: 4),

            // Row 11: Wide Space (2×1) + Input Method + Quick Tools Subpanel + Fixed Customize at (11, 4)
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 11, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.switchInputMethod), row: 11, col: 2),
            stableWidget(.subpanel(ModularSubpanelDefinition.defaultQuickToolsSubpanel(for: deviceType)), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.comboBuiltInID,
            name: "键鼠一体",
            systemImage: "rectangle.and.hand.point.up.left.filled",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultComboLandscapePreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedComboLandscapePreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Left 6×5 deck: Full-height buttonless Multi-Touch Trackpad (6×5)
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 6, rowSpan: 5),

            // Right 6×5 worker command deck (cols 6..11, reserved Customize at (4, 11)): Taptic Dial + Edit + Inverted-T
            stableWidget(.interactive(.tapticDial), row: 0, col: 6, colSpan: 2, rowSpan: 2),
            stableWidget(.module(.fullKeyboard), row: 0, col: 8, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.appSwitch), row: 0, col: 10),
            stableWidget(.shortcut(.spotlight), row: 0, col: 11),

            stableWidget(.shortcut(.copy), row: 1, col: 8),
            stableWidget(.shortcut(.paste), row: 1, col: 9),
            stableWidget(.shortcut(.undo), row: 1, col: 10),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 1, col: 11),

            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 6),
            stableWidget(.plainFn, row: 2, col: 7),
            stableWidget(.shortcut(.switchInputMethod), row: 2, col: 8),
            stableWidget(.media(.playPause), row: 2, col: 9),
            stableWidget(.media(.mute), row: 2, col: 10),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 11, colSpan: 1, rowSpan: 2),

            // Row 3..4: Isolated Inverted-T arrows with breathing shoulders at (3, 7) and (3, 9)
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 3, col: 6),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 3, col: 8),
            stableWidget(.subpanel(ModularSubpanelDefinition.defaultQuickToolsSubpanel(for: deviceType)), row: 3, col: 10),

            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 4, col: 6),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 4, col: 7),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 4, col: 8),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 4, col: 9),
            stableWidget(.shortcut(.screenshot), row: 4, col: 10)
        ]

        return ModularPanelPreset(
            id: Self.comboLandscapeBuiltInID,
            name: "键鼠一体 · 横屏",
            systemImage: "rectangle.and.hand.point.up.left.filled",
            isBuiltIn: true,
            lockedOrientation: .landscape,
            gridColumns: 12,
            gridRows: 5,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultAirMousePreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedAirMousePreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..3 (5×4): Unified Air Mouse Module (Laser Radar + 4-Dir Swipe Pad + Built-in Control Bar)
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 5, rowSpan: 4),

            // Row 4..5 (5×2): Comfortable thumb-sized Mouse Left (2×2) | Inertial Wheel (1×2) | Right (2×2)
            stableWidget(.interactive(.mouseLeft), row: 4, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 4, col: 2, colSpan: 1, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 4, col: 3, colSpan: 2, rowSpan: 2),

            // Rows 6..7: Pure-BLE 2×2 Taptic Dial on left + Keyboard / Edit / Tall Enter on right
            stableWidget(.interactive(.tapticDial), row: 6, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.module(.fullKeyboard), row: 6, col: 2, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 6, col: 4),

            stableWidget(.shortcut(.copy), row: 7, col: 2),
            stableWidget(.shortcut(.paste), row: 7, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 4, colSpan: 1, rowSpan: 2),

            // Row 8: Esc + breathing shoulder (8,1) + Up + breathing shoulder (8,3)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 2),

            // Row 9: App Switch + Inverted-T Left/Down/Right + Mute
            stableWidget(.shortcut(.appSwitch), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 3),
            stableWidget(.media(.mute), row: 9, col: 4),

            // Row 10: Couch / Media Playback deck
            stableWidget(.media(.previousTrack), row: 10, col: 0),
            stableWidget(.media(.playPause), row: 10, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.nextTrack), row: 10, col: 3),
            stableWidget(.media(.volumeUp), row: 10, col: 4),

            // Row 11: Back + Wide Space (2×1) + Lightning Drawer + Fixed Customize at (11, 4)
            stableWidget(.shortcut(.navigateBack), row: 11, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 11, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.airMouseBuiltInID,
            name: "飞行键鼠",
            systemImage: "scope",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultAirMouseLandscapePreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedAirMouseLandscapePreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Left 6×5 deck: Wide Air Mouse Laser Radar (6×3) + Big Left (2×2) | Tall Wheel (2×2) | Big Right (2×2)
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 6, rowSpan: 3),
            stableWidget(.interactive(.mouseLeft), row: 3, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 3, col: 2, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 3, col: 4, colSpan: 2, rowSpan: 2),

            // Right 6×5 command deck (cols 6..11, reserved Customize at (4, 11)): Taptic Dial + Edit + Media
            stableWidget(.interactive(.tapticDial), row: 0, col: 6, colSpan: 2, rowSpan: 2),
            stableWidget(.module(.fullKeyboard), row: 0, col: 8, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 0, col: 10),
            stableWidget(.shortcut(.appSwitch), row: 0, col: 11),

            stableWidget(.shortcut(.copy), row: 1, col: 8),
            stableWidget(.shortcut(.paste), row: 1, col: 9),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 1, col: 10),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 1, col: 11, colSpan: 1, rowSpan: 2),

            stableWidget(.media(.volumeDown), row: 2, col: 6),
            stableWidget(.media(.playPause), row: 2, col: 7, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 2, col: 9),
            stableWidget(.media(.mute), row: 2, col: 10),

            // Row 3..4: Isolated Up arrow with breathing shoulders + Inverted-T
            stableWidget(.shortcut(.navigateBack), row: 3, col: 6),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 3, col: 8),
            stableWidget(.module(.quickShortcutsMenu), row: 3, col: 10),

            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 4, col: 6),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 4, col: 7),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 4, col: 8),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 4, col: 9),
            stableWidget(.shortcut(.spotlight), row: 4, col: 10)
        ]

        return ModularPanelPreset(
            id: Self.airMouseLandscapeBuiltInID,
            name: "飞行键鼠 · 横屏",
            systemImage: "scope",
            isBuiltIn: true,
            lockedOrientation: .landscape,
            gridColumns: 12,
            gridRows: 5,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    // MARK: - Dedicated Device Presets (iPad / Android Tablet / Android TV)

    public static func defaultIPadPreset(
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedIPadPreset()
        }
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..6 (5×7): Enlarged buttonless iPadOS multi-touch Trackpad
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 7),

            // Row 7: Full Keyboard (2×1) + Fn + Spotlight + Home
            stableWidget(.module(.fullKeyboard), row: 7, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainFn, row: 7, col: 2),
            stableWidget(.shortcut(.spotlight), row: 7, col: 3),
            stableWidget(.shortcut(.home), row: 7, col: 4),

            // Row 8: iPadOS Multitasking + Screenshot + Copy/Paste + Tall 1×2 Return
            stableWidget(.shortcut(.appSwitch), row: 8, col: 0),
            stableWidget(.shortcut(.screenshot), row: 8, col: 1),
            stableWidget(.shortcut(.copy), row: 8, col: 2),
            stableWidget(.shortcut(.paste), row: 8, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 8, col: 4, colSpan: 1, rowSpan: 2),

            // Rows 9..10: Pure-BLE 2×2 Taptic Dial + breathing cell (9,2) + Backspace + Media/Volume
            stableWidget(.interactive(.tapticDial), row: 9, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 9, col: 3),
            stableWidget(.media(.volumeDown), row: 10, col: 2),
            stableWidget(.media(.playPause), row: 10, col: 3),
            stableWidget(.media(.volumeUp), row: 10, col: 4),

            // Row 11: Language switch + Mute + Brightness + Lightning Drawer + Fixed Customize at (11, 4)
            stableWidget(.shortcut(.switchInputMethod), row: 11, col: 0),
            stableWidget(.media(.mute), row: 11, col: 1),
            stableWidget(.media(.brightnessUp), row: 11, col: 2),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.iPadBuiltInID,
            name: "iPad 随行台",
            systemImage: "ipad.landscape",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultAndroidTabletPreset(
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedAndroidTabletPreset()
        }
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..6 (5×7): Enlarged buttonless Android Tablet Trackpad
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 7),

            // Row 7: Android System Navigation Bar — Big Back (2×1) + Home (1×1) + Big Multitask (2×1)
            stableWidget(.shortcut(.navigateBack), row: 7, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.home), row: 7, col: 2, colSpan: 1, rowSpan: 1),
            stableWidget(.shortcut(.appSwitch), row: 7, col: 3, colSpan: 2, rowSpan: 1),

            // Row 8: Full Keyboard (3×1) + Backspace + Tall 1×2 Return
            stableWidget(.module(.fullKeyboard), row: 8, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 8, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 8, col: 4, colSpan: 1, rowSpan: 2),

            // Rows 9..10: Pure-BLE 2×2 Taptic Dial + Copy/Paste + Media/Volume
            stableWidget(.interactive(.tapticDial), row: 9, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.shortcut(.copy), row: 9, col: 2),
            stableWidget(.shortcut(.paste), row: 9, col: 3),
            stableWidget(.media(.volumeDown), row: 10, col: 2),
            stableWidget(.media(.playPause), row: 10, col: 3),
            stableWidget(.media(.volumeUp), row: 10, col: 4),

            // Row 11: Mute + Screenshot + breathing cell (11,2) + Lightning Drawer + Fixed Customize at (11, 4)
            stableWidget(.media(.mute), row: 11, col: 0),
            stableWidget(.shortcut(.screenshot), row: 11, col: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.androidTabletBuiltInID,
            name: "Android 平板",
            systemImage: "apps.ipad.landscape",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultAndroidTVPreset(
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedAndroidTVPreset()
        }
        let widgets: [ModularWidgetPlacement] = [
            // Row 0: TV Search & Quick Text Input
            stableWidget(.module(.fullKeyboard), row: 0, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 0, col: 3, colSpan: 2, rowSpan: 1),

            // Rows 1..4: Floating Apple-TV-style Blind-Operable D-Pad (empty corners at (1,0), (1,4), (4,0), (4,4))
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 1, col: 1, colSpan: 3, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 2, col: 0, colSpan: 1, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 1, colSpan: 3, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 2, col: 4, colSpan: 1, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 4, col: 1, colSpan: 3, rowSpan: 1),

            // Row 5 intentionally empty: tactile breathing separator between D-Pad and Nav controls

            // Rows 6..7: Huge Back (2×2) + empty center divider (6..7, 2) + Huge Home (2×2)
            stableWidget(.shortcut(.navigateBack), row: 6, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.shortcut(.home), row: 6, col: 3, colSpan: 2, rowSpan: 2),

            // Rows 8..9: Big Play/Pause (3×2) on left + Vertical Right-Thumb Volume Rocker on right
            stableWidget(.media(.playPause), row: 8, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.volumeUp), row: 8, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeDown), row: 9, col: 3, colSpan: 2, rowSpan: 1),

            // Row 10: Track skip + breathing cell (10,2) + Wide Mute (2×1)
            stableWidget(.media(.previousTrack), row: 10, col: 0),
            stableWidget(.media(.nextTrack), row: 10, col: 1),
            stableWidget(.media(.mute), row: 10, col: 3, colSpan: 2, rowSpan: 1),

            // Row 11: Recent Apps (2×1) + Backspace + Lightning Drawer + Fixed Customize at (11, 4)
            stableWidget(.shortcut(.appSwitch), row: 11, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 11, col: 2),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.androidTVBuiltInID,
            name: "Android TV",
            systemImage: "tv.fill",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultMediaPresenterPreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedMediaPresenterPreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..1: Blind-operable PPT / Keynote Previous (2×2) & Next (3×2) Slide buttons
            stableWidget(.presenter(.previousSlide), row: 0, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.presenter(.nextSlide), row: 0, col: 2, colSpan: 3, rowSpan: 2),

            // Row 2: Presentation controls
            stableWidget(.presenter(.startPresentation), row: 2, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.presenter(.blackScreen), row: 2, col: 2, colSpan: 2, rowSpan: 1),
            stableWidget(.presenter(.exitPresentation), row: 2, col: 4, colSpan: 1, rowSpan: 1),

            // Rows 3..4: Playback cluster (Prev 1×2 | Big Play/Pause 3×2 | Next 1×2)
            stableWidget(.media(.previousTrack), row: 3, col: 0, colSpan: 1, rowSpan: 2),
            stableWidget(.media(.playPause), row: 3, col: 1, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.nextTrack), row: 3, col: 4, colSpan: 1, rowSpan: 2),

            // Rows 5..7: Hero 3×3 Pure-BLE Taptic Dial + Volume / Brightness / Mute controls
            stableWidget(.interactive(.tapticDial), row: 5, col: 0, colSpan: 3, rowSpan: 3),
            stableWidget(.media(.volumeDown), row: 5, col: 3),
            stableWidget(.media(.volumeUp), row: 5, col: 4),
            stableWidget(.media(.mute), row: 6, col: 3),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 4),
            stableWidget(.media(.brightnessDown), row: 7, col: 3),
            stableWidget(.media(.brightnessUp), row: 7, col: 4),

            // Row 8: Navigation & System Shortcuts
            stableWidget(.shortcut(.navigateBack), row: 8, col: 0),
            stableWidget(.shortcut(.home), row: 8, col: 1),
            stableWidget(.shortcut(.spotlight), row: 8, col: 2),
            stableWidget(.shortcut(.screenshot), row: 8, col: 3),
            stableWidget(.module(.openDevices), row: 8, col: 4),

            // Row 9: Keyboard + breathing cells
            stableWidget(.module(.fullKeyboard), row: 9, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.lockScreen), row: 9, col: 4),

            // Row 10..11: Quick utility keys + Lightning Drawer + Fixed 1×1 Customize at (11, 4)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 10, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 10, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 10, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 10, col: 4),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 11, col: 0),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 11, col: 1),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 11, col: 2),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.mediaPresenterBuiltInID,
            name: "影音演示",
            systemImage: "play.tv",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    /// Dedicated Pure-BLE Creative & Editing preset anchored by an oversized CoreHaptics Taptic Dial,
    /// precision mini trackpad, editing/zoom/tab shortcuts, and media transport.
    public static func defaultCreativeDialPreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedCreativeDialPreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..2: Oversized 3×3 Hero Taptic Dial + Undo/Redo, Zoom, and Tab controls
            stableWidget(.interactive(.tapticDial), row: 0, col: 0, colSpan: 3, rowSpan: 3),
            stableWidget(.shortcut(.undo), row: 0, col: 3),
            stableWidget(.shortcut(.redo), row: 0, col: 4),
            stableWidget(.shortcut(.zoomOut), row: 1, col: 3),
            stableWidget(.shortcut(.zoomIn), row: 1, col: 4),
            stableWidget(.shortcut(.previousTab), row: 2, col: 3),
            stableWidget(.shortcut(.nextTab), row: 2, col: 4),

            // Rows 3..5: Enlarged buttonless Precision Trackpad (5×3)
            stableWidget(.interactive(.trackpad), row: 3, col: 0, colSpan: 5, rowSpan: 3),

            // Row 6: Full Keyboard (2×1) + Pure-BLE Productivity Tabs & App Switch
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.newTab), row: 6, col: 2),
            stableWidget(.shortcut(.closeTab), row: 6, col: 3),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 4),

            // Row 7: Core Edit + Backspace + Tall ISO Return (1×2 spanning rows 7..8)
            stableWidget(.shortcut(.cut), row: 7, col: 0),
            stableWidget(.shortcut(.copy), row: 7, col: 1),
            stableWidget(.shortcut(.paste), row: 7, col: 2),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 4, colSpan: 1, rowSpan: 2),

            // Row 8: Save / Find + Up + breathing shoulder (8,3)
            stableWidget(.shortcut(.save), row: 8, col: 0),
            stableWidget(.shortcut(.find), row: 8, col: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 2),

            // Row 9: Space + Inverted-T Left/Down/Right + Screenshot
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 3),
            stableWidget(.shortcut(.screenshot), row: 9, col: 4),

            // Row 10: Timeline / Media Transport + Mute
            stableWidget(.media(.previousTrack), row: 10, col: 0),
            stableWidget(.media(.playPause), row: 10, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.nextTrack), row: 10, col: 3),
            stableWidget(.media(.mute), row: 10, col: 4),

            // Row 11: Esc / Select All / Spotlight / Lightning Drawer + Reserved Customize at (11,4)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 11, col: 0),
            stableWidget(.shortcut(.selectAll), row: 11, col: 1),
            stableWidget(.shortcut(.spotlight), row: 11, col: 2),
            stableWidget(.module(.quickShortcutsMenu), row: 11, col: 3)
        ]

        return ModularPanelPreset(
            id: Self.creativeDialBuiltInID,
            name: "创意旋钮",
            systemImage: "dial.high.fill",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 5,
            gridRows: 12,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    // MARK: - Expanded Form Factor Built-In Presets (iPhone Duo Unfolded 669×951 & iPad: 8×10 Portrait / 10×7 Landscape)

    private static func defaultExpandedComboPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..5 (8×6): Full-width buttonless spacious Trackpad
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 8, rowSpan: 6),

            // Row 6: Full Keyboard (2×1) + Fn + App Switch (2×1) + Spotlight (2×1) + Screenshot
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainFn, row: 6, col: 2),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 6, col: 5, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.screenshot), row: 6, col: 7),

            // Row 7: Clean Editing Strip + breathing gap (7,5) + Backspace + Tall 1×2 Enter
            stableWidget(.shortcut(.selectAll), row: 7, col: 0),
            stableWidget(.shortcut(.copy), row: 7, col: 1),
            stableWidget(.shortcut(.paste), row: 7, col: 2),
            stableWidget(.shortcut(.cut), row: 7, col: 3),
            stableWidget(.shortcut(.undo), row: 7, col: 4),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7, colSpan: 1, rowSpan: 2),

            // Row 8: Esc / Tab + Isolated Inverted-T Up (empty shoulders at (8,2) and (8,4)) + Play/Mute
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 8, col: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 3),
            stableWidget(.media(.playPause), row: 8, col: 5),
            stableWidget(.media(.mute), row: 8, col: 6),

            // Row 9: Wide Space (2×1) + Inverted-T Left/Down/Right + Input Method + Lightning + Fixed Customize at (9, 7)
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 4),
            stableWidget(.shortcut(.switchInputMethod), row: 9, col: 5),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.comboBuiltInID,
            name: "键鼠一体",
            systemImage: "rectangle.and.hand.point.up.left.filled",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedComboLandscapePreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Left 6×7: Full-height buttonless Trackpad (6×7)
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 6, rowSpan: 7),

            // Right 4×7 (cols 6..9, reserved Customize at (6, 9)): Keyboard + Edit + 2×2 Taptic Dial + Arrows
            stableWidget(.module(.fullKeyboard), row: 0, col: 6, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.appSwitch), row: 0, col: 8),
            stableWidget(.shortcut(.spotlight), row: 0, col: 9),

            stableWidget(.shortcut(.copy), row: 1, col: 6),
            stableWidget(.shortcut(.paste), row: 1, col: 7),
            stableWidget(.shortcut(.undo), row: 1, col: 8),
            stableWidget(.shortcut(.screenshot), row: 1, col: 9),

            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 6),
            stableWidget(.shortcut(.switchInputMethod), row: 2, col: 7),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 8),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 9, colSpan: 1, rowSpan: 2),

            stableWidget(.interactive(.tapticDial), row: 3, col: 6, colSpan: 2, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 3, col: 8),
            stableWidget(.media(.playPause), row: 4, col: 8),
            stableWidget(.module(.quickShortcutsMenu), row: 4, col: 9),

            // Row 5..6: Isolated Inverted-T arrows (empty shoulders at (5,6), (5,8))
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 5, col: 7),
            stableWidget(.media(.mute), row: 5, col: 9),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 6, col: 6),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 6, col: 7),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 6, col: 8)
        ]
        return ModularPanelPreset(
            id: Self.comboLandscapeBuiltInID,
            name: "键鼠一体 · 横屏",
            systemImage: "rectangle.and.hand.point.up.left.filled",
            isBuiltIn: true,
            lockedOrientation: .landscape,
            gridColumns: 10,
            gridRows: 7,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedAirMousePreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..3 (8×4): Spacious Air Mouse Laser Radar
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 8, rowSpan: 4),

            // Rows 4..5 (8×2): Comfortable thumb-sized Mouse Left (3×2) | Wheel (2×2) | Right (3×2)
            stableWidget(.interactive(.mouseLeft), row: 4, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 4, col: 3, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 4, col: 5, colSpan: 3, rowSpan: 2),

            // Rows 6..7: Pure-BLE 2×2 Taptic Dial on left + Keyboard / Edit / Return on right
            stableWidget(.interactive(.tapticDial), row: 6, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.module(.fullKeyboard), row: 6, col: 2, colSpan: 3, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 6, col: 5),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 6),
            stableWidget(.shortcut(.spotlight), row: 6, col: 7),

            stableWidget(.shortcut(.copy), row: 7, col: 2),
            stableWidget(.shortcut(.paste), row: 7, col: 3),
            stableWidget(.shortcut(.undo), row: 7, col: 4),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7, colSpan: 1, rowSpan: 2),

            // Row 8: Generous Media Playback
            stableWidget(.media(.previousTrack), row: 8, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.playPause), row: 8, col: 2, colSpan: 3, rowSpan: 1),
            stableWidget(.media(.nextTrack), row: 8, col: 5, colSpan: 2, rowSpan: 1),

            // Row 9: Generous Volume + Lightning + Fixed Customize at (9, 7)
            stableWidget(.media(.volumeDown), row: 9, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.mute), row: 9, col: 2, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 9, col: 4, colSpan: 2, rowSpan: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.airMouseBuiltInID,
            name: "飞行键鼠",
            systemImage: "scope",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedAirMouseLandscapePreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Left 6×7: Wide Air Mouse Radar (6×5) + Big Left (2×2) | Wheel (2×2) | Right (2×2)
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 6, rowSpan: 5),
            stableWidget(.interactive(.mouseLeft), row: 5, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 5, col: 2, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 5, col: 4, colSpan: 2, rowSpan: 2),

            // Right 4×7 (cols 6..9, reserved Customize at (6, 9)): Taptic Dial + Edit + Media
            stableWidget(.interactive(.tapticDial), row: 0, col: 6, colSpan: 2, rowSpan: 2),
            stableWidget(.module(.fullKeyboard), row: 0, col: 8, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 1, col: 8),
            stableWidget(.shortcut(.appSwitch), row: 1, col: 9),

            stableWidget(.shortcut(.copy), row: 2, col: 6),
            stableWidget(.shortcut(.paste), row: 2, col: 7),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 8),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 9, colSpan: 1, rowSpan: 2),

            stableWidget(.shortcut(.undo), row: 3, col: 6),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 3, col: 7, colSpan: 2, rowSpan: 1),

            stableWidget(.media(.volumeDown), row: 4, col: 6),
            stableWidget(.media(.mute), row: 4, col: 7, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 4, col: 9),

            stableWidget(.media(.previousTrack), row: 5, col: 6),
            stableWidget(.media(.playPause), row: 5, col: 7, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.nextTrack), row: 5, col: 9),

            stableWidget(.shortcut(.home), row: 6, col: 6, colSpan: 2, rowSpan: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 6, col: 8)
        ]
        return ModularPanelPreset(
            id: Self.airMouseLandscapeBuiltInID,
            name: "飞行键鼠 · 横屏",
            systemImage: "scope",
            isBuiltIn: true,
            lockedOrientation: .landscape,
            gridColumns: 10,
            gridRows: 7,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedIPadPreset() -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 8, rowSpan: 6),

            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainFn, row: 6, col: 2),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 6, col: 5, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.home), row: 6, col: 7),

            stableWidget(.shortcut(.copy), row: 7, col: 0),
            stableWidget(.shortcut(.paste), row: 7, col: 1),
            stableWidget(.shortcut(.undo), row: 7, col: 2),
            stableWidget(.shortcut(.screenshot), row: 7, col: 4),
            stableWidget(.shortcut(.switchInputMethod), row: 7, col: 5),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7, colSpan: 1, rowSpan: 2),

            // Rows 8..9: Pure-BLE 2×2 Taptic Dial + Media / Arrows
            stableWidget(.interactive(.tapticDial), row: 8, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.media(.volumeDown), row: 8, col: 2),
            stableWidget(.media(.playPause), row: 8, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 8, col: 5),
            stableWidget(.media(.mute), row: 8, col: 6),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 4),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 5),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.iPadBuiltInID,
            name: "iPad 随行台",
            systemImage: "ipad.landscape",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedAndroidTabletPreset() -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 8, rowSpan: 6),

            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.appSwitch), row: 6, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.navigateBack), row: 6, col: 5),
            stableWidget(.shortcut(.home), row: 6, col: 6),
            stableWidget(.shortcut(.screenshot), row: 6, col: 7),

            stableWidget(.shortcut(.copy), row: 7, col: 0),
            stableWidget(.shortcut(.paste), row: 7, col: 1),
            stableWidget(.shortcut(.undo), row: 7, col: 2),
            stableWidget(.shortcut(.switchInputMethod), row: 7, col: 4),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7, colSpan: 1, rowSpan: 2),

            // Rows 8..9: Pure-BLE 2×2 Taptic Dial + Media / Arrows
            stableWidget(.interactive(.tapticDial), row: 8, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.media(.volumeDown), row: 8, col: 2),
            stableWidget(.media(.playPause), row: 8, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 8, col: 5),
            stableWidget(.media(.mute), row: 8, col: 6),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 4),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 5),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.androidTabletBuiltInID,
            name: "Android 平板",
            systemImage: "apps.ipad.landscape",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedAndroidTVPreset() -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            stableWidget(.module(.fullKeyboard), row: 0, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 0, col: 5, colSpan: 2, rowSpan: 1),
            stableWidget(.module(.openDevices), row: 0, col: 7),

            // Giant floating D-Pad with empty corners
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 1, col: 2, colSpan: 4, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 2, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 2, colSpan: 4, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 2, col: 6, colSpan: 2, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 4, col: 2, colSpan: 4, rowSpan: 1),

            // Giant Back & Home flanking center breathing space
            stableWidget(.shortcut(.navigateBack), row: 5, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.shortcut(.home), row: 5, col: 5, colSpan: 3, rowSpan: 2),

            // Media Playback + Vertical Volume Rocker
            stableWidget(.media(.playPause), row: 7, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.previousTrack), row: 7, col: 3),
            stableWidget(.media(.nextTrack), row: 7, col: 4),
            stableWidget(.media(.mute), row: 8, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.volumeUp), row: 7, col: 5, colSpan: 3, rowSpan: 1),
            stableWidget(.media(.volumeDown), row: 8, col: 5, colSpan: 3, rowSpan: 1),

            // Bottom utility bar + Fixed Customize at (9, 7)
            stableWidget(.shortcut(.appSwitch), row: 9, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 9, col: 3),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.androidTVBuiltInID,
            name: "Android TV",
            systemImage: "tv.fill",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedMediaPresenterPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..1 (8×2): Large blind-operable PPT/Keynote slides
            stableWidget(.presenter(.previousSlide), row: 0, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.presenter(.nextSlide), row: 0, col: 3, colSpan: 5, rowSpan: 2),

            // Row 2: Presentation controls
            stableWidget(.presenter(.startPresentation), row: 2, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.presenter(.blackScreen), row: 2, col: 3, colSpan: 3, rowSpan: 1),
            stableWidget(.presenter(.exitPresentation), row: 2, col: 6, colSpan: 2, rowSpan: 1),

            // Rows 3..5: 3×3 Pure-BLE Taptic Dial on left + Playback & Volume on right
            stableWidget(.interactive(.tapticDial), row: 3, col: 0, colSpan: 3, rowSpan: 3),
            stableWidget(.media(.previousTrack), row: 3, col: 3),
            stableWidget(.media(.playPause), row: 3, col: 4, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.nextTrack), row: 3, col: 7),
            stableWidget(.media(.volumeDown), row: 4, col: 3),
            stableWidget(.media(.volumeUp), row: 4, col: 7),
            stableWidget(.media(.mute), row: 5, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.media(.brightnessDown), row: 5, col: 5),
            stableWidget(.media(.brightnessUp), row: 5, col: 6),
            stableWidget(.shortcut(.appSwitch), row: 5, col: 7),

            // Row 7..8: Keyboard, Navigation & Devices (Row 6 intentional breathing separator!)
            stableWidget(.shortcut(.navigateBack), row: 7, col: 0),
            stableWidget(.shortcut(.home), row: 7, col: 1),
            stableWidget(.module(.fullKeyboard), row: 7, col: 2, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 7, col: 5),
            stableWidget(.shortcut(.screenshot), row: 7, col: 6),
            stableWidget(.module(.openDevices), row: 7, col: 7),

            // Row 9: Esc / Space + Arrows + Lightning + Fixed Customize at (9, 7)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 4),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 5),
            stableWidget(.module(.quickShortcutsMenu), row: 9, col: 6)
        ]
        return ModularPanelPreset(
            id: Self.mediaPresenterBuiltInID,
            name: "影音演示",
            systemImage: "play.tv",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    private static func defaultExpandedCreativeDialPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..3: 4×4 Hero Taptic Dial on left + 4×4 buttonless Trackpad on right
            stableWidget(.interactive(.tapticDial), row: 0, col: 0, colSpan: 4, rowSpan: 4),
            stableWidget(.interactive(.trackpad), row: 0, col: 4, colSpan: 4, rowSpan: 4),

            // Row 4: Full Keyboard (3×1) + Pure-BLE Tabs / System
            stableWidget(.module(.fullKeyboard), row: 4, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.shortcut(.newTab), row: 4, col: 3),
            stableWidget(.shortcut(.closeTab), row: 4, col: 4),
            stableWidget(.shortcut(.appSwitch), row: 4, col: 5),
            stableWidget(.shortcut(.spotlight), row: 4, col: 6),
            stableWidget(.media(.mute), row: 4, col: 7),

            // Row 5: Editing & Return
            stableWidget(.shortcut(.undo), row: 5, col: 0),
            stableWidget(.shortcut(.redo), row: 5, col: 1),
            stableWidget(.shortcut(.cut), row: 5, col: 2),
            stableWidget(.shortcut(.copy), row: 5, col: 3),
            stableWidget(.shortcut(.paste), row: 5, col: 4),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 5, col: 5),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 5, col: 6, colSpan: 2, rowSpan: 1),

            // Row 6: Zoom, Tabs, Save, Find, Screenshot, Select All
            stableWidget(.shortcut(.zoomOut), row: 6, col: 0),
            stableWidget(.shortcut(.zoomIn), row: 6, col: 1),
            stableWidget(.shortcut(.previousTab), row: 6, col: 2),
            stableWidget(.shortcut(.nextTab), row: 6, col: 3),
            stableWidget(.shortcut(.save), row: 6, col: 4),
            stableWidget(.shortcut(.find), row: 6, col: 5),
            stableWidget(.shortcut(.screenshot), row: 6, col: 6),
            stableWidget(.shortcut(.selectAll), row: 6, col: 7),

            // Row 7: Esc + isolated Up arrow with breathing shoulders + Transport
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 7, col: 0),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 7, col: 2),
            stableWidget(.media(.previousTrack), row: 7, col: 5),
            stableWidget(.media(.playPause), row: 7, col: 6),
            stableWidget(.media(.nextTrack), row: 7, col: 7),

            // Row 8: Space + Inverted-T Left/Down/Right + breathing col 4 + Volume + Lightning
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 8, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 8, col: 3),
            stableWidget(.media(.volumeDown), row: 8, col: 5),
            stableWidget(.media(.volumeUp), row: 8, col: 6),
            stableWidget(.module(.quickShortcutsMenu), row: 8, col: 7),

            // Row 9: Brightness + Tab + breathing cells + Reserved Customize at (9,7)
            stableWidget(.media(.brightnessDown), row: 9, col: 0),
            stableWidget(.media(.brightnessUp), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 9, col: 2)
        ]
        return ModularPanelPreset(
            id: Self.creativeDialBuiltInID,
            name: "创意旋钮",
            systemImage: "dial.high.fill",
            isBuiltIn: true,
            lockedOrientation: .portrait,
            gridColumns: 8,
            gridRows: 10,
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultXboxGamepadPreset() -> ModularPanelPreset {
        ModularPanelPreset(
            id: Self.xboxGamepadBuiltInID,
            name: "Xbox 手柄",
            systemImage: "gamecontroller.fill",
            isBuiltIn: true,
            widgets: [
                stableWidget(.gamepad(.xboxController), row: 0, col: 0, colSpan: Self.columns, rowSpan: Self.rows)
            ],
            radarSwipes: .default
        )
    }

    public static func defaultSwitchGamepadPreset() -> ModularPanelPreset {
        ModularPanelPreset(
            id: Self.switchGamepadBuiltInID,
            name: "Switch 手柄",
            systemImage: "gamecontroller.fill",
            isBuiltIn: true,
            widgets: [
                stableWidget(.gamepad(.switchJoyConController), row: 0, col: 0, colSpan: Self.columns, rowSpan: Self.rows)
            ],
            radarSwipes: .default
        )
    }

    public static func defaultJoyConLeftGamepadPreset() -> ModularPanelPreset {
        ModularPanelPreset(
            id: Self.joyConLeftGamepadBuiltInID,
            name: "Joy-Con L",
            systemImage: "l.joystick.tilt.left.fill",
            isBuiltIn: true,
            widgets: [
                stableWidget(.gamepad(.joyConLeftController), row: 0, col: 0, colSpan: Self.columns, rowSpan: Self.rows)
            ],
            radarSwipes: .default
        )
    }

    public static func defaultJoyConRightGamepadPreset() -> ModularPanelPreset {
        ModularPanelPreset(
            id: Self.joyConRightGamepadBuiltInID,
            name: "Joy-Con R",
            systemImage: "r.joystick.tilt.right.fill",
            isBuiltIn: true,
            widgets: [
                stableWidget(.gamepad(.joyConRightController), row: 0, col: 0, colSpan: Self.columns, rowSpan: Self.rows)
            ],
            radarSwipes: .default
        )
    }

    public static func defaultPSPGamepadPreset() -> ModularPanelPreset {
        ModularPanelPreset(
            id: Self.pspGamepadBuiltInID,
            name: "PSP 手柄",
            systemImage: "gamecontroller",
            isBuiltIn: true,
            widgets: [
                stableWidget(.gamepad(.pspController), row: 0, col: 0, colSpan: Self.columns, rowSpan: Self.rows)
            ],
            radarSwipes: .default
        )
    }

    public static func blankCustomPreset(
        name: String,
        orientation: ModularPanelOrientation = .portrait,
        gridDimensions: ModularPanelGridDimensions? = nil,
        deviceType: HostDeviceType
    ) -> ModularPanelPreset {
        let dims = gridDimensions ?? (orientation == .landscape ? .defaultLandscape : .defaultPortrait)
        let cols = dims.columns
        let rows = dims.rows
        var widgets: [ModularWidgetPlacement] = []

        if orientation == .landscape || cols >= rows {
            // Landscape custom panel (e.g. 12×5 on iPhone, 13×8 on iPad):
            // Left half = generous Trackpad + mouse buttons along bottom; Right half = Full Keyboard + quick shortcuts.
            let leftCols = max(5, cols / 2)
            let padRows = max(2, rows - 1)
            let leftBtnW = max(1, (leftCols - 1) / 2)
            let rightBtnW = max(1, leftCols - leftBtnW - 1)
            widgets.append(ModularWidgetPlacement(item: .interactive(.trackpad), row: 0, col: 0, colSpan: leftCols, rowSpan: padRows))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseLeft), row: padRows, col: 0, colSpan: leftBtnW, rowSpan: 1))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseMiddleWheel), row: padRows, col: leftBtnW, colSpan: 1, rowSpan: 1))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseRight), row: padRows, col: leftBtnW + 1, colSpan: rightBtnW, rowSpan: 1))

            let rightStart = leftCols
            if rightStart + 2 <= cols {
                widgets.append(ModularWidgetPlacement(item: .module(.fullKeyboard), row: 0, col: rightStart, colSpan: 2, rowSpan: 1))
            }
            if rightStart + 2 < cols {
                widgets.append(ModularWidgetPlacement(item: .module(.quickShortcutsMenu), row: 0, col: rightStart + 2, colSpan: 1, rowSpan: 1))
            }
        } else {
            // Portrait custom panel (e.g. 5×12 on iPhone, 9×12 on iPad):
            // Top = Trackpad spanning comfortable width + mouse row + Full Keyboard.
            let padCols = min(cols, max(5, cols))
            let padRows = max(3, min(5, rows / 3))
            let leftBtnW = max(1, (padCols - 1) / 2)
            let rightBtnW = max(1, padCols - leftBtnW - 1)
            widgets.append(ModularWidgetPlacement(item: .interactive(.trackpad), row: 0, col: 0, colSpan: padCols, rowSpan: padRows))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseLeft), row: padRows, col: 0, colSpan: leftBtnW, rowSpan: 1))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseMiddleWheel), row: padRows, col: leftBtnW, colSpan: 1, rowSpan: 1))
            widgets.append(ModularWidgetPlacement(item: .interactive(.mouseRight), row: padRows, col: leftBtnW + 1, colSpan: rightBtnW, rowSpan: 1))
            if padRows + 1 < rows {
                widgets.append(ModularWidgetPlacement(item: .module(.fullKeyboard), row: padRows + 1, col: 0, colSpan: min(2, cols), rowSpan: 1))
            }
        }

        return ModularPanelPreset(
            id: "custom.\(UUID().uuidString)",
            name: name,
            systemImage: orientation == .landscape ? "rectangle.split.2x1.fill" : "square.grid.2x2.fill",
            isBuiltIn: false,
            lockedOrientation: orientation,
            gridColumns: cols,
            gridRows: rows,
            widgets: widgets,
            radarSwipes: .default
        )
    }
}

// MARK: - Multi-Panel Persistence Store (Built-In Combo + AirMouse + Unlimited User Custom Panels)

/// Persists built-in presets per `(HostDeviceType, ModularScreenClass)` and user custom panels
/// in a cross-OS shared store per `ModularScreenClass` with two-level group metadata.
@MainActor
public final class ModularPanelStore: ObservableObject {
    @Published public private(set) var version: Int = 0
    @Published public private(set) var customGroups: [ModularPanelGroup] = []
    @Published public private(set) var isDefaultCustomGroupHidden: Bool = false
    @Published public var activeScreenClass: ModularScreenClass = .compact
    @Published public var activeCustomPanelID: String? {
        didSet {
            defaults.set(activeCustomPanelID, forKey: activeCustomKey)
        }
    }

    /// Current built-in preset layout revision. Bumping this automatically refreshes persisted built-in
    /// defaults on existing installs while preserving 100% of user-created custom panels.
    public static let currentBuiltInLayoutRevision = 4

    private let defaults: UserDefaults
    private let keyPrefix: String
    private let activeCustomKey: String
    private let customGroupsKey: String
    private let hideDefaultCustomGroupKey: String
    private var cachedPresets: [String: [ModularPanelPreset]] = [:]
    private var cachedSharedCustomPresets: [ModularScreenClass: [ModularPanelPreset]] = [:]

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = "settings.modularPanels.v1.",
        screenClass: ModularScreenClass = .compact
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.activeScreenClass = screenClass
        self.activeCustomKey = keyPrefix + "activeCustomPanelID"
        self.customGroupsKey = keyPrefix + "customGroups.v1"
        self.hideDefaultCustomGroupKey = keyPrefix + "hideDefaultCustomGroup.v1"
        self.activeCustomPanelID = defaults.string(forKey: self.activeCustomKey)
        self.isDefaultCustomGroupHidden = defaults.bool(forKey: self.hideDefaultCustomGroupKey)
        if let data = defaults.data(forKey: self.customGroupsKey),
           let decoded = try? JSONDecoder().decode([ModularPanelGroup].self, from: data) {
            self.customGroups = decoded.filter {
                !$0.name.isEmpty && !ModularPanelPreset.reservedGroupNames.contains($0.name)
            }
        }
        migrateStoredBuiltInsIfNeeded()
        migrateCustomPanelsToSharedStorageIfNeeded()
    }

    public func updateScreenClass(canvasWidth: Double, canvasHeight: Double) {
        let next = ModularScreenClass.classify(canvasWidth: canvasWidth, canvasHeight: canvasHeight)
        if activeScreenClass != next {
            activeScreenClass = next
        }
    }

    public static func upgradingLegacyQuickShortcutsMenu(
        _ preset: ModularPanelPreset,
        deviceType: HostDeviceType
    ) -> ModularPanelPreset {
        guard preset.widgets.contains(where: { $0.item == .module(.quickShortcutsMenu) }) else { return preset }
        var copy = preset
        let defaultSub = ModularSubpanelDefinition.defaultQuickToolsSubpanel(for: deviceType)
        for idx in copy.widgets.indices where copy.widgets[idx].item == .module(.quickShortcutsMenu) {
            copy.widgets[idx].item = .subpanel(defaultSub)
        }
        return copy
    }

    private func migrateStoredBuiltInsIfNeeded() {
        for sc in ModularScreenClass.allCases {
            for deviceType in HostDeviceType.allCases {
                let key = storageKey(for: deviceType, screenClass: sc)
                let revKey = key + ".builtInRev"
                guard let data = defaults.data(forKey: key),
                      let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data),
                      !decoded.isEmpty else {
                    continue
                }
                if defaults.integer(forKey: revKey) < Self.currentBuiltInLayoutRevision {
                    let userCustom = decoded
                        .filter { !$0.isBuiltIn }
                        .map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: deviceType) }
                    let migrated = defaultPresets(for: deviceType, screenClass: sc) + userCustom
                    if let encoded = try? JSONEncoder().encode(migrated) {
                        defaults.set(encoded, forKey: key)
                    }
                    defaults.set(Self.currentBuiltInLayoutRevision, forKey: revKey)
                    cachedPresets[key] = migrated
                }
            }
        }
    }

    private func migrateCustomPanelsToSharedStorageIfNeeded() {
        for sc in ModularScreenClass.allCases {
            var shared = loadSharedCustomPresetsFromDisk(for: sc)
            var seenIDs = Set(shared.map(\.id))
            var sharedMutated = false

            for deviceType in HostDeviceType.allCases {
                let key = storageKey(for: deviceType, screenClass: sc)
                guard let data = defaults.data(forKey: key),
                      let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data),
                      !decoded.isEmpty else {
                    continue
                }
                let legacyCustoms = decoded
                    .filter { !$0.isBuiltIn }
                    .map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: deviceType) }
                guard !legacyCustoms.isEmpty else { continue }

                for custom in legacyCustoms where seenIDs.insert(custom.id).inserted {
                    shared.append(custom)
                    sharedMutated = true
                }

                let builtInsOnly = decoded.filter(\.isBuiltIn)
                if let encodedBuiltIns = try? JSONEncoder().encode(builtInsOnly) {
                    defaults.set(encodedBuiltIns, forKey: key)
                }
                cachedPresets.removeValue(forKey: key)
            }

            if sharedMutated {
                let sharedKey = sharedCustomStorageKey(for: sc)
                if let encodedShared = try? JSONEncoder().encode(shared) {
                    defaults.set(encodedShared, forKey: sharedKey)
                }
            }
            cachedSharedCustomPresets[sc] = shared
        }
    }

    private func loadSharedCustomPresetsFromDisk(for screenClass: ModularScreenClass) -> [ModularPanelPreset] {
        let sharedKey = sharedCustomStorageKey(for: screenClass)
        guard let data = defaults.data(forKey: sharedKey),
              let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data) else {
            return []
        }
        return decoded
            .filter { !$0.isBuiltIn }
            .map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: .macOS) }
    }

    private func sharedCustomPresets(for screenClass: ModularScreenClass) -> [ModularPanelPreset] {
        if let cached = cachedSharedCustomPresets[screenClass] {
            return cached
        }
        let loaded = loadSharedCustomPresetsFromDisk(for: screenClass)
        cachedSharedCustomPresets[screenClass] = loaded
        return loaded
    }

    public func presets(for deviceType: HostDeviceType, screenClass: ModularScreenClass? = nil) -> [ModularPanelPreset] {
        let sc = screenClass ?? activeScreenClass
        let key = storageKey(for: deviceType, screenClass: sc)
        let builtIns: [ModularPanelPreset]
        if let cached = cachedPresets[key] {
            builtIns = cached
        } else {
            let resolved: [ModularPanelPreset]
            if let data = defaults.data(forKey: key),
               let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data),
               !decoded.isEmpty {
                var result = decoded
                    .filter { $0.isBuiltIn && $0.id != "builtin.gamepad" }
                    .map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: deviceType) }
                let freshBuiltIns = defaultPresets(for: deviceType, screenClass: sc)
                for (idx, builtIn) in freshBuiltIns.enumerated() {
                    if !result.contains(where: { $0.id == builtIn.id }) {
                        result.insert(builtIn, at: min(idx, result.count))
                    }
                }
                resolved = result
            } else {
                resolved = defaultPresets(for: deviceType, screenClass: sc)
            }
            cachedPresets[key] = resolved
            builtIns = resolved
        }
        return builtIns + sharedCustomPresets(for: sc)
    }

    public func customPresets(for deviceType: HostDeviceType, screenClass: ModularScreenClass? = nil) -> [ModularPanelPreset] {
        let sc = screenClass ?? activeScreenClass
        return sharedCustomPresets(for: sc)
    }

    public func preset(id: String, for deviceType: HostDeviceType, screenClass: ModularScreenClass? = nil) -> ModularPanelPreset {
        let sc = screenClass ?? activeScreenClass
        let all = presets(for: deviceType, screenClass: sc)
        if let found = all.first(where: { $0.id == id }) {
            return found
        }
        switch id {
        case ModularPanelPreset.comboLandscapeBuiltInID:
            return ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseBuiltInID:
            return ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseLandscapeBuiltInID:
            return ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.mediaPresenterBuiltInID:
            return ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.creativeDialBuiltInID:
            return ModularPanelPreset.defaultCreativeDialPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.iPadBuiltInID:
            return ModularPanelPreset.defaultIPadPreset(screenClass: sc)
        case ModularPanelPreset.androidTabletBuiltInID:
            return ModularPanelPreset.defaultAndroidTabletPreset(screenClass: sc)
        case ModularPanelPreset.androidTVBuiltInID:
            return ModularPanelPreset.defaultAndroidTVPreset(screenClass: sc)
        case ModularPanelPreset.xboxGamepadBuiltInID, "builtin.gamepad":
            return ModularPanelPreset.defaultXboxGamepadPreset()
        case ModularPanelPreset.switchGamepadBuiltInID:
            return ModularPanelPreset.defaultSwitchGamepadPreset()
        case ModularPanelPreset.joyConLeftGamepadBuiltInID:
            return ModularPanelPreset.defaultJoyConLeftGamepadPreset()
        case ModularPanelPreset.joyConRightGamepadBuiltInID:
            return ModularPanelPreset.defaultJoyConRightGamepadPreset()
        case ModularPanelPreset.pspGamepadBuiltInID:
            return ModularPanelPreset.defaultPSPGamepadPreset()
        default:
            return all.first ?? ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: sc)
        }
    }

    public func updatePreset(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil,
        mutate: (inout ModularPanelPreset) -> Void
    ) {
        let sc = screenClass ?? activeScreenClass
        var all = presets(for: deviceType, screenClass: sc)
        guard let idx = all.firstIndex(where: { $0.id == id }) else { return }
        mutate(&all[idx])
        save(all, for: deviceType, screenClass: sc)
    }

    public func restorePreset(
        _ snapshot: ModularPanelPreset,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let sc = screenClass ?? activeScreenClass
        var all = presets(for: deviceType, screenClass: sc)
        guard let idx = all.firstIndex(where: { $0.id == snapshot.id }) else { return }
        all[idx] = snapshot
        save(all, for: deviceType, screenClass: sc)
    }

    @discardableResult
    public func createCustomPreset(
        name: String,
        duplicating sourceID: String? = nil,
        orientation: ModularPanelOrientation = .portrait,
        gridDimensions: ModularPanelGridDimensions? = nil,
        group: String? = nil,
        subgroup: String? = nil,
        compatibleDeviceTypes: [HostDeviceType]? = nil,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) -> ModularPanelPreset {
        let sc = screenClass ?? activeScreenClass
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "自定义面板 \(customPresets(for: deviceType, screenClass: sc).count + 1)" : trimmed
        let normalizedGroup = Self.normalizedWritableGroup(group)
        let normalizedSubgroup = Self.normalizedOptionalLabel(subgroup)

        var all = presets(for: deviceType, screenClass: sc)
        var created: ModularPanelPreset
        if let sourceID, let src = all.first(where: { $0.id == sourceID }) {
            let resolvedOrientation: ModularPanelOrientation =
                (src.fullScreenGamepadConsole != nil) ? .landscape : orientation
            let targetDims = gridDimensions ?? sc.defaultDimensions(for: resolvedOrientation)
            let clonedWidgets: [ModularWidgetPlacement]
            if src.gridColumns == targetDims.columns && src.gridRows == targetDims.rows {
                clonedWidgets = src.widgets.map {
                    ModularWidgetPlacement(
                        id: UUID(),
                        item: $0.item,
                        row: $0.row,
                        col: $0.col,
                        colSpan: $0.colSpan,
                        rowSpan: $0.rowSpan
                    )
                }
            } else {
                clonedWidgets = ModularPanelPreset.repacked(
                    src.widgets,
                    intoColumns: targetDims.columns,
                    rows: targetDims.rows
                )
            }
            let resolvedCompat = compatibleDeviceTypes ?? src.resolvedCompatibleDeviceTypes
            created = ModularPanelPreset(
                id: "custom.\(UUID().uuidString)",
                name: resolvedName,
                systemImage: resolvedOrientation == .landscape ? "rectangle.split.2x1.fill" : "square.grid.2x2.fill",
                isBuiltIn: false,
                group: normalizedGroup,
                subgroup: normalizedSubgroup,
                compatibleDeviceTypes: resolvedCompat,
                lockedOrientation: resolvedOrientation,
                gridColumns: targetDims.columns,
                gridRows: targetDims.rows,
                widgets: clonedWidgets,
                radarSwipes: src.radarSwipes
            )
        } else {
            created = ModularPanelPreset.blankCustomPreset(
                name: resolvedName,
                orientation: orientation,
                gridDimensions: gridDimensions ?? sc.defaultDimensions(for: orientation),
                deviceType: deviceType
            )
            created.group = normalizedGroup
            created.subgroup = normalizedSubgroup
            created.compatibleDeviceTypes = ModularPanelPreset.normalizeCompatibleDeviceTypes(compatibleDeviceTypes)
        }
        ensureGroupRegistered(name: normalizedGroup, subgroup: normalizedSubgroup, notify: true)
        all.append(created)
        save(all, for: deviceType, screenClass: sc)
        return created
    }

    public func setCompatibleDeviceTypes(
        _ types: [HostDeviceType]?,
        forPresetID id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        updatePreset(id: id, for: deviceType, screenClass: screenClass) { preset in
            guard !preset.isBuiltIn else { return }
            preset.compatibleDeviceTypes = ModularPanelPreset.normalizeCompatibleDeviceTypes(types)
        }
    }

    public func setPinned(
        _ pinned: Bool,
        forPresetID id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        updatePreset(id: id, for: deviceType, screenClass: screenClass) { preset in
            preset.isPinned = pinned ? true : nil
        }
    }

    public func movePreset(
        id: String,
        toGroup groupName: String,
        subgroup: String?,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let targetGroup = Self.normalizedWritableGroup(groupName)
        let targetSub = Self.normalizedOptionalLabel(subgroup)
        ensureGroupRegistered(name: targetGroup, subgroup: targetSub, notify: false)
        updatePreset(id: id, for: deviceType, screenClass: screenClass) { preset in
            guard !preset.isBuiltIn else { return }
            preset.group = targetGroup
            preset.subgroup = targetSub
        }
        persistCustomGroups(notify: true)
    }

    // MARK: - Two-Level Group & Subgroup Management

    private static func normalizedOptionalLabel(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return String(trimmed.prefix(32))
    }

    private static func normalizedWritableGroup(_ raw: String?) -> String {
        guard let label = normalizedOptionalLabel(raw),
              !ModularPanelPreset.reservedGroupNames.contains(label) else {
            return ModularPanelPreset.defaultCustomGroup
        }
        return label
    }

    private func persistCustomGroups(notify: Bool) {
        if let data = try? JSONEncoder().encode(customGroups) {
            defaults.set(data, forKey: customGroupsKey)
        }
        if notify {
            version &+= 1
        }
    }

    private func setDefaultCustomGroupHidden(_ hidden: Bool) {
        isDefaultCustomGroupHidden = hidden
        defaults.set(hidden, forKey: hideDefaultCustomGroupKey)
    }

    private func ensureGroupRegistered(name: String, subgroup: String?, notify: Bool) {
        let cleanGroup = Self.normalizedWritableGroup(name)
        let cleanSub = Self.normalizedOptionalLabel(subgroup)
        if cleanGroup == ModularPanelPreset.defaultCustomGroup {
            setDefaultCustomGroupHidden(false)
        }
        if let idx = customGroups.firstIndex(where: { $0.name == cleanGroup }) {
            if let cleanSub, !customGroups[idx].subgroups.contains(cleanSub) {
                customGroups[idx].subgroups.append(cleanSub)
                persistCustomGroups(notify: notify)
            }
        } else {
            customGroups.append(ModularPanelGroup(name: cleanGroup, subgroups: cleanSub.map { [$0] } ?? []))
            persistCustomGroups(notify: notify)
        }
    }

    @discardableResult
    public func createGroup(name: String, icon: String? = nil, initialSubgroups: [String] = []) -> Bool {
        guard let clean = Self.normalizedOptionalLabel(name),
              !ModularPanelPreset.reservedGroupNames.contains(clean) else {
            return false
        }
        if clean == ModularPanelPreset.defaultCustomGroup {
            setDefaultCustomGroupHidden(false)
        }
        if let idx = customGroups.firstIndex(where: { $0.name == clean }) {
            if let icon { customGroups[idx].icon = icon }
            for s in initialSubgroups {
                if let cleanSub = Self.normalizedOptionalLabel(s), !customGroups[idx].subgroups.contains(cleanSub) {
                    customGroups[idx].subgroups.append(cleanSub)
                }
            }
        } else {
            customGroups.append(ModularPanelGroup(name: clean, icon: icon, subgroups: initialSubgroups))
        }
        persistCustomGroups(notify: true)
        return true
    }

    @discardableResult
    public func addSubgroup(_ subgroupName: String, toGroup groupName: String) -> Bool {
        guard let cleanSub = Self.normalizedOptionalLabel(subgroupName) else { return false }
        let targetGroup = Self.normalizedWritableGroup(groupName)
        guard targetGroup != ModularPanelPreset.systemBuiltInGroup else { return false }
        ensureGroupRegistered(name: targetGroup, subgroup: cleanSub, notify: true)
        return true
    }

    @discardableResult
    public func renameGroup(from oldName: String, to newName: String) -> Bool {
        guard let cleanOld = Self.normalizedOptionalLabel(oldName),
              let cleanNew = Self.normalizedOptionalLabel(newName),
              cleanOld != cleanNew,
              cleanOld != ModularPanelPreset.systemBuiltInGroup,
              !ModularPanelPreset.reservedGroupNames.contains(cleanNew) else {
            return false
        }
        if cleanOld == ModularPanelPreset.defaultCustomGroup {
            setDefaultCustomGroupHidden(true)
        }
        if cleanNew == ModularPanelPreset.defaultCustomGroup {
            setDefaultCustomGroupHidden(false)
        }

        if let oldIdx = customGroups.firstIndex(where: { $0.name == cleanOld }) {
            let oldGroup = customGroups.remove(at: oldIdx)
            if let mergeIdx = customGroups.firstIndex(where: { $0.name == cleanNew }) {
                for sub in oldGroup.subgroups where !customGroups[mergeIdx].subgroups.contains(sub) {
                    customGroups[mergeIdx].subgroups.append(sub)
                }
            } else {
                customGroups.insert(ModularPanelGroup(name: cleanNew, icon: oldGroup.icon, subgroups: oldGroup.subgroups), at: oldIdx)
            }
        } else if !customGroups.contains(where: { $0.name == cleanNew }) {
            customGroups.append(ModularPanelGroup(name: cleanNew))
        }

        for sc in ModularScreenClass.allCases {
            var all = presets(for: .macOS, screenClass: sc)
            var changed = false
            for idx in all.indices where !all[idx].isBuiltIn && all[idx].resolvedGroup == cleanOld {
                all[idx].group = cleanNew
                changed = true
            }
            if changed {
                save(all, for: .macOS, screenClass: sc)
            }
        }
        persistCustomGroups(notify: true)
        return true
    }

    @discardableResult
    public func deleteGroup(name: String, deletePanels: Bool = false) -> Bool {
        guard let clean = Self.normalizedOptionalLabel(name),
              clean != ModularPanelPreset.systemBuiltInGroup,
              !ModularPanelPreset.reservedGroupNames.contains(clean) else {
            return false
        }
        let deletingDefaultCustom = (clean == ModularPanelPreset.defaultCustomGroup)
        customGroups.removeAll { $0.name == clean }
        if deletingDefaultCustom {
            setDefaultCustomGroupHidden(true)
        }
        let fallback: String? = deletingDefaultCustom
            ? customGroups.first(where: { $0.name != clean })?.name
            : ModularPanelPreset.defaultCustomGroup

        var movedIntoDefault = false
        for sc in ModularScreenClass.allCases {
            var all = presets(for: .macOS, screenClass: sc)
            var changed = false
            if deletePanels || fallback == nil {
                let before = all.count
                all.removeAll { !$0.isBuiltIn && $0.resolvedGroup == clean }
                changed = (all.count != before)
                if let activeID = activeCustomPanelID, !all.contains(where: { $0.id == activeID }) {
                    activeCustomPanelID = nil
                }
            } else if let targetFallback = fallback {
                for idx in all.indices where !all[idx].isBuiltIn && all[idx].resolvedGroup == clean {
                    all[idx].group = targetFallback
                    if targetFallback == ModularPanelPreset.defaultCustomGroup {
                        movedIntoDefault = true
                    }
                    changed = true
                }
            }
            if changed {
                save(all, for: .macOS, screenClass: sc)
            }
        }
        if movedIntoDefault {
            setDefaultCustomGroupHidden(false)
        }
        persistCustomGroups(notify: true)
        return true
    }

    @discardableResult
    public func renameSubgroup(from oldSub: String, to newSub: String, inGroup groupName: String) -> Bool {
        guard let cleanOld = Self.normalizedOptionalLabel(oldSub),
              let cleanNew = Self.normalizedOptionalLabel(newSub),
              cleanOld != cleanNew else {
            return false
        }
        let targetGroup = Self.normalizedWritableGroup(groupName)
        guard targetGroup != ModularPanelPreset.systemBuiltInGroup else { return false }
        if let idx = customGroups.firstIndex(where: { $0.name == targetGroup }) {
            var subs = customGroups[idx].subgroups
            if let oldPos = subs.firstIndex(of: cleanOld) {
                if subs.contains(cleanNew) {
                    subs.remove(at: oldPos)
                } else {
                    subs[oldPos] = cleanNew
                }
            } else if !subs.contains(cleanNew) {
                subs.append(cleanNew)
            }
            customGroups[idx].subgroups = subs
        } else {
            customGroups.append(ModularPanelGroup(name: targetGroup, subgroups: [cleanNew]))
        }

        for sc in ModularScreenClass.allCases {
            var all = presets(for: .macOS, screenClass: sc)
            var changed = false
            for idx in all.indices where !all[idx].isBuiltIn
                && all[idx].resolvedGroup == targetGroup
                && all[idx].resolvedSubgroup == cleanOld {
                all[idx].subgroup = cleanNew
                changed = true
            }
            if changed {
                save(all, for: .macOS, screenClass: sc)
            }
        }
        persistCustomGroups(notify: true)
        return true
    }

    @discardableResult
    public func deleteSubgroup(_ subgroupName: String, inGroup groupName: String, deletePanels: Bool = false) -> Bool {
        guard let cleanSub = Self.normalizedOptionalLabel(subgroupName) else { return false }
        let targetGroup = Self.normalizedWritableGroup(groupName)
        guard targetGroup != ModularPanelPreset.systemBuiltInGroup else { return false }
        if let idx = customGroups.firstIndex(where: { $0.name == targetGroup }) {
            customGroups[idx].subgroups.removeAll { $0 == cleanSub }
        }
        for sc in ModularScreenClass.allCases {
            var all = presets(for: .macOS, screenClass: sc)
            var changed = false
            if deletePanels {
                let before = all.count
                all.removeAll { !$0.isBuiltIn && $0.resolvedGroup == targetGroup && $0.resolvedSubgroup == cleanSub }
                changed = (all.count != before)
                if let activeID = activeCustomPanelID, !all.contains(where: { $0.id == activeID }) {
                    activeCustomPanelID = nil
                }
            } else {
                for idx in all.indices where !all[idx].isBuiltIn
                    && all[idx].resolvedGroup == targetGroup
                    && all[idx].resolvedSubgroup == cleanSub {
                    all[idx].subgroup = nil
                    changed = true
                }
            }
            if changed {
                save(all, for: .macOS, screenClass: sc)
            }
        }
        persistCustomGroups(notify: true)
        return true
    }

    public func renamePreset(
        id: String,
        to newName: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updatePreset(id: id, for: deviceType, screenClass: screenClass) { preset in
            preset.name = trimmed
        }
    }

    public func deleteCustomPreset(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let sc = screenClass ?? activeScreenClass
        var all = presets(for: deviceType, screenClass: sc)
        guard let idx = all.firstIndex(where: { $0.id == id && !$0.isBuiltIn }) else { return }
        all.remove(at: idx)
        if activeCustomPanelID == id {
            activeCustomPanelID = nil
        }
        save(all, for: deviceType, screenClass: sc)
    }

    public func defaultBuiltInPreset(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) -> ModularPanelPreset? {
        let sc = screenClass ?? activeScreenClass
        let raw: ModularPanelPreset?
        switch id {
        case ModularPanelPreset.comboBuiltInID:
            raw = ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.comboLandscapeBuiltInID:
            raw = ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseBuiltInID:
            raw = ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseLandscapeBuiltInID:
            raw = ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.mediaPresenterBuiltInID:
            raw = ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.creativeDialBuiltInID:
            raw = ModularPanelPreset.defaultCreativeDialPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.iPadBuiltInID:
            raw = ModularPanelPreset.defaultIPadPreset(screenClass: sc)
        case ModularPanelPreset.androidTabletBuiltInID:
            raw = ModularPanelPreset.defaultAndroidTabletPreset(screenClass: sc)
        case ModularPanelPreset.androidTVBuiltInID:
            raw = ModularPanelPreset.defaultAndroidTVPreset(screenClass: sc)
        case ModularPanelPreset.xboxGamepadBuiltInID:
            raw = ModularPanelPreset.defaultXboxGamepadPreset()
        case ModularPanelPreset.switchGamepadBuiltInID:
            raw = ModularPanelPreset.defaultSwitchGamepadPreset()
        case ModularPanelPreset.joyConLeftGamepadBuiltInID:
            raw = ModularPanelPreset.defaultJoyConLeftGamepadPreset()
        case ModularPanelPreset.joyConRightGamepadBuiltInID:
            raw = ModularPanelPreset.defaultJoyConRightGamepadPreset()
        case ModularPanelPreset.pspGamepadBuiltInID:
            raw = ModularPanelPreset.defaultPSPGamepadPreset()
        default:
            raw = nil
        }
        return raw.map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: deviceType) }
    }

    public func isBuiltInPresetModified(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) -> Bool {
        let sc = screenClass ?? activeScreenClass
        guard let factory = defaultBuiltInPreset(id: id, for: deviceType, screenClass: sc) else {
            return false
        }
        let current = preset(id: id, for: deviceType, screenClass: sc)
        guard current.radarSwipes == factory.radarSwipes,
              current.widgets.count == factory.widgets.count else {
            return true
        }
        for (a, b) in zip(current.widgets, factory.widgets) {
            if a.item != b.item || a.row != b.row || a.col != b.col ||
                a.colSpan != b.colSpan || a.rowSpan != b.rowSpan {
                return true
            }
        }
        return false
    }

    public func resetBuiltInPreset(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let sc = screenClass ?? activeScreenClass
        var all = presets(for: deviceType, screenClass: sc)
        guard let idx = all.firstIndex(where: { $0.id == id }),
              let factory = defaultBuiltInPreset(id: id, for: deviceType, screenClass: sc) else {
            return
        }
        all[idx] = factory
        save(all, for: deviceType, screenClass: sc)
    }

    /// Resets every built-in preset across all OS device types and screen classes back to factory defaults,
    /// while preserving all cross-OS user-created custom panels untouched.
    public func resetAllBuiltInPresets() {
        for sc in ModularScreenClass.allCases {
            for deviceType in HostDeviceType.allCases {
                let refreshed = defaultPresets(for: deviceType, screenClass: sc)
                let key = storageKey(for: deviceType, screenClass: sc)
                if let data = try? JSONEncoder().encode(refreshed) {
                    defaults.set(data, forKey: key)
                }
                defaults.set(Self.currentBuiltInLayoutRevision, forKey: key + ".builtInRev")
                cachedPresets[key] = refreshed
            }
        }
        version &+= 1
    }

    private func defaultPresets(for deviceType: HostDeviceType, screenClass: ModularScreenClass) -> [ModularPanelPreset] {
        [
            ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultCreativeDialPreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultIPadPreset(screenClass: screenClass),
            ModularPanelPreset.defaultAndroidTabletPreset(screenClass: screenClass),
            ModularPanelPreset.defaultAndroidTVPreset(screenClass: screenClass),
            ModularPanelPreset.defaultXboxGamepadPreset(),
            ModularPanelPreset.defaultSwitchGamepadPreset(),
            ModularPanelPreset.defaultJoyConLeftGamepadPreset(),
            ModularPanelPreset.defaultJoyConRightGamepadPreset(),
            ModularPanelPreset.defaultPSPGamepadPreset()
        ].map { Self.upgradingLegacyQuickShortcutsMenu($0, deviceType: deviceType) }
    }

    private func save(_ all: [ModularPanelPreset], for deviceType: HostDeviceType, screenClass: ModularScreenClass) {
        let builtIns = all.filter(\.isBuiltIn)
        let customs = all.filter { !$0.isBuiltIn }

        let key = storageKey(for: deviceType, screenClass: screenClass)
        cachedPresets[key] = builtIns
        if let data = try? JSONEncoder().encode(builtIns) {
            defaults.set(data, forKey: key)
        }
        defaults.set(Self.currentBuiltInLayoutRevision, forKey: key + ".builtInRev")

        let sharedKey = sharedCustomStorageKey(for: screenClass)
        cachedSharedCustomPresets[screenClass] = customs
        if let customData = try? JSONEncoder().encode(customs) {
            defaults.set(customData, forKey: sharedKey)
        }
        version &+= 1
    }

    private func sharedCustomStorageKey(for screenClass: ModularScreenClass) -> String {
        keyPrefix + "custom.shared." + screenClass.rawValue
    }

    private func storageKey(for deviceType: HostDeviceType, screenClass: ModularScreenClass) -> String {
        switch screenClass {
        case .compact:
            return keyPrefix + deviceType.rawValue
        case .expanded:
            return keyPrefix + deviceType.rawValue + ".expanded"
        }
    }
}
