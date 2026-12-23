import Foundation

// MARK: - Modular Panel Component Catalog (Everything Is a Placeable, Resizable A×B Widget)

/// Large / core interactive hardware widgets that can be freely placed & resized on the 5×12 canvas.
public enum ModularInteractiveWidget: String, CaseIterable, Codable, Hashable, Sendable {
    case trackpad
    case airMouseRadar
    case mouseLeft
    case mouseMiddleWheel
    case mouseRight

    public var minColSpan: Int {
        switch self {
        case .trackpad, .airMouseRadar: return 3
        default: return 1
        }
    }

    public var minRowSpan: Int {
        switch self {
        case .trackpad: return 2
        case .airMouseRadar: return 3
        default: return 1
        }
    }

    public var defaultColSpan: Int {
        switch self {
        case .trackpad, .airMouseRadar: return 5
        case .mouseLeft, .mouseRight: return 2
        default: return 1
        }
    }

    public var defaultRowSpan: Int {
        switch self {
        case .trackpad: return 5
        case .airMouseRadar: return 4
        case .mouseLeft, .mouseMiddleWheel, .mouseRight: return 1
        }
    }

    public var title: String {
        switch self {
        case .trackpad: return "多指触控板"
        case .airMouseRadar: return "空中飞鼠"
        case .mouseLeft: return "鼠标左键"
        case .mouseMiddleWheel: return "中键滚轮"
        case .mouseRight: return "鼠标右键"
        }
    }

    public var subtitle: String {
        switch self {
        case .trackpad: return "滚动/缩放/手势"
        case .airMouseRadar: return "陀螺仪+四向滑板+控制栏"
        case .mouseLeft: return "纯物理按下/抬起"
        case .mouseMiddleWheel: return "惯性滚轮+中键"
        case .mouseRight: return "纯物理按下/抬起"
        }
    }

    public var systemImage: String {
        switch self {
        case .trackpad: return "hand.point.up.left.and.text"
        case .airMouseRadar: return "scope"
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
        case .fullKeyboard: return "全功能键盘"
        case .quickShortcutsMenu: return "闪电快捷"
        case .openDevices: return "设备连接"
        }
    }

    public var subtitle: String {
        switch self {
        case .fullKeyboard: return "物理键盘 / 系统直输"
        case .quickShortcutsMenu: return "全部功能抽屉"
        case .openDevices: return "主机与配对"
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
        case .previousSlide: return "上一页"
        case .nextSlide: return "下一页"
        case .startPresentation: return "开始放映"
        case .blackScreen: return "黑屏"
        case .exitPresentation: return "退出放映"
        }
    }

    public var subtitle: String {
        switch self {
        case .previousSlide: return "← 翻页"
        case .nextSlide: return "→ 翻页"
        case .startPresentation: return "PPT / Keynote"
        case .blackScreen: return "B 键黑屏"
        case .exitPresentation: return "Esc 结束"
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
        case .xboxController: return "全屏横屏 · Xbox Series X|S"
        case .switchJoyConController: return "全屏横屏 · 双 Joy-Con"
        case .joyConLeftController: return "全屏横屏 · 单左 Joy-Con 蓝"
        case .joyConRightController: return "全屏横屏 · 单右 Joy-Con 红"
        case .pspController: return "全屏横屏 · PSP 经典掌机"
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

/// Top-level categories inside the Modular Component Picker sheet.
public enum ModularComponentCategory: String, CaseIterable, Identifiable, Sendable {
    case interactive
    case customModules
    case presenter
    case gamepad
    case shortcuts
    case plainControlKeys
    case plainLettersAndDigits
    case plainFunctionKeys
    case mediaControls

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .interactive: return "核心交互组件"
        case .customModules: return "自定义功能模块"
        case .presenter: return "演示翻页"
        case .gamepad: return "游戏手柄"
        case .shortcuts: return "常用快捷"
        case .plainControlKeys: return "常用普通键"
        case .plainLettersAndDigits: return "字母与数字"
        case .plainFunctionKeys: return "F 功能键"
        case .mediaControls: return "媒体控制"
        }
    }
}

/// Any widget that can live on the unified 5×12 modular canvas.
public enum ModularPanelItem: Codable, Hashable, Identifiable, Sendable {
    case interactive(ModularInteractiveWidget)
    case module(ModularFeatureModule)
    case presenter(ModularPresenterAction)
    case gamepad(ModularGamepadWidget)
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

    public var requiresAirMouseSensor: Bool {
        if case .interactive(let w) = self { return w.requiresAirMouseSensor }
        return false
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
        case .shortcut(let s): return ComboBarItem.shortcut(s).subtitle(for: deviceType)
        case .media(let m): return ComboBarItem.media(m).subtitle(for: deviceType)
        case .plainKey, .plainModifier, .plainFn: return "普通键"
        }
    }

    public func systemImage(for deviceType: HostDeviceType) -> String {
        switch self {
        case .interactive(let w): return w.systemImage
        case .module(let m): return m.systemImage
        case .presenter(let p): return p.systemImage
        case .gamepad(let g): return g.systemImage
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
    public static func items(in category: ModularComponentCategory) -> [ModularPanelItem] {
        switch category {
        case .interactive:
            return ModularInteractiveWidget.allCases.map { .interactive($0) }
        case .customModules:
            return ModularFeatureModule.allCases.map { .module($0) }
        case .presenter:
            return ModularPresenterAction.allCases.map { .presenter($0) }
        case .gamepad:
            return ModularGamepadWidget.allCases.map { .gamepad($0) }
        case .shortcuts:
            return ComboShortcutAction.allCases.map { .shortcut($0) }
        case .plainControlKeys:
            return ComboBarCatalog.items(in: .plainControlKeys).compactMap { Self.fromLegacy($0) }
        case .plainLettersAndDigits:
            return ComboBarCatalog.items(in: .plainLettersAndDigits).compactMap { Self.fromLegacy($0) }
        case .plainFunctionKeys:
            return ComboBarCatalog.items(in: .plainFunctionKeys).compactMap { Self.fromLegacy($0) }
        case .mediaControls:
            return ComboMediaAction.allCases.map { .media($0) }
        }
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
        case .portrait: return "竖屏"
        case .landscape: return "横屏"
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

    public static let comboBuiltInID = "builtin.combo"
    public static let comboLandscapeBuiltInID = "builtin.combo.landscape"
    public static let airMouseBuiltInID = "builtin.airMouse"
    public static let airMouseLandscapeBuiltInID = "builtin.airMouse.landscape"
    public static let mediaPresenterBuiltInID = "builtin.mediaPresenter"
    public static let xboxGamepadBuiltInID = "builtin.gamepad.xbox"
    public static let switchGamepadBuiltInID = "builtin.gamepad.switch"
    public static let joyConLeftGamepadBuiltInID = "builtin.gamepad.joycon.left"
    public static let joyConRightGamepadBuiltInID = "builtin.gamepad.joycon.right"
    public static let pspGamepadBuiltInID = "builtin.gamepad.psp"

    public var id: String
    public var name: String
    public var systemImage: String
    public var isBuiltIn: Bool
    /// Immutable orientation lock for this panel.
    public let lockedOrientation: ModularPanelOrientation?
    /// Immutable grid column count chosen for this panel's screen size & orientation (e.g. 5 on iPhone portrait, 12 on iPhone landscape).
    public let gridColumns: Int
    /// Immutable grid row count chosen for this panel's screen size & orientation (e.g. 12 on iPhone portrait, 5 on iPhone landscape).
    public let gridRows: Int
    public var widgets: [ModularWidgetPlacement]
    public var radarSwipes: RadarSwipeMapping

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

    public var effectiveOrientationLock: ModularPanelOrientation {
        if fullScreenGamepadConsole != nil {
            return .landscape
        }
        return lockedOrientation ?? .portrait
    }

    public var requiresLandscapeOnly: Bool {
        effectiveOrientationLock == .landscape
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
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..4 (5×5): Full-width multi-touch Trackpad
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 5),

            // Row 5 (5×1): Classic Mouse Left (2×1) | Middle Wheel (1×1) | Right (2×1)
            stableWidget(.interactive(.mouseLeft), row: 5, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.interactive(.mouseMiddleWheel), row: 5, col: 2, colSpan: 1, rowSpan: 1),
            stableWidget(.interactive(.mouseRight), row: 5, col: 3, colSpan: 2, rowSpan: 1),

            // Row 6: Feature Modules & Quick Tools
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.screenshot), row: 6, col: 2),
            stableWidget(.shortcut(.spotlight), row: 6, col: 3),
            stableWidget(.module(.openDevices), row: 6, col: 4),

            // Row 7: High-frequency Shortcuts
            stableWidget(.shortcut(.selectAll), row: 7, col: 0),
            stableWidget(.shortcut(.copy), row: 7, col: 1),
            stableWidget(.shortcut(.paste), row: 7, col: 2),
            stableWidget(.shortcut(.cut), row: 7, col: 3),
            stableWidget(.shortcut(.undo), row: 7, col: 4),

            // Row 8: System & Quick Actions
            stableWidget(.shortcut(.appSwitch), row: 8, col: 0),
            stableWidget(.shortcut(.switchInputMethod), row: 8, col: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 8, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 8, col: 4),

            // Row 9: Navigation & Control keys
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainModifier(primaryMod), row: 9, col: 3),
            stableWidget(.shortcut(.showDesktop), row: 9, col: 4),

            // Row 10..11: Fn (1×2) + Arrows + Space (2×1) + Fixed 1×1 Customize at (11, 4)
            stableWidget(.plainFn, row: 10, col: 0, colSpan: 1, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 10, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 10, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 10, col: 3),
            stableWidget(.media(.mute), row: 10, col: 4),

            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 11, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.redo), row: 11, col: 3)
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
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Left 7×5 deck: Wide Multi-Touch Trackpad (7×4) + Mouse Left (3×1) | Middle Wheel (1×1) | Right (3×1)
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 7, rowSpan: 4),
            stableWidget(.interactive(.mouseLeft), row: 4, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.interactive(.mouseMiddleWheel), row: 4, col: 3, colSpan: 1, rowSpan: 1),
            stableWidget(.interactive(.mouseRight), row: 4, col: 4, colSpan: 3, rowSpan: 1),

            // Right 5×5 command deck (cols 7..11, leaving bottom-right (4, 11) reserved for Customize/Done)
            // Row 0: Full Keyboard (2×1) + Screenshot + Spotlight + Devices
            stableWidget(.module(.fullKeyboard), row: 0, col: 7, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.screenshot), row: 0, col: 9),
            stableWidget(.shortcut(.spotlight), row: 0, col: 10),
            stableWidget(.module(.openDevices), row: 0, col: 11),

            // Row 1: High-frequency editing shortcuts
            stableWidget(.shortcut(.selectAll), row: 1, col: 7),
            stableWidget(.shortcut(.copy), row: 1, col: 8),
            stableWidget(.shortcut(.paste), row: 1, col: 9),
            stableWidget(.shortcut(.cut), row: 1, col: 10),
            stableWidget(.shortcut(.undo), row: 1, col: 11),

            // Row 2: System actions & Backspace / Return
            stableWidget(.shortcut(.appSwitch), row: 2, col: 7),
            stableWidget(.shortcut(.switchInputMethod), row: 2, col: 8),
            stableWidget(.module(.quickShortcutsMenu), row: 2, col: 9),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 10),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 11),

            // Row 3: Navigation & Modifier + Mute
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 3, col: 7),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 3, col: 8),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 3, col: 9),
            stableWidget(.plainModifier(primaryMod), row: 3, col: 10),
            stableWidget(.media(.mute), row: 3, col: 11),

            // Row 4: Fn + Arrows + Fixed Customize cell at (4, 11)
            stableWidget(.plainFn, row: 4, col: 7),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 4, col: 8),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 4, col: 9),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 4, col: 10)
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
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Row 0..3 (5×4): Unified Air Mouse Module (Laser Radar + 4-Dir Swipe Pad + Built-in 4-Button Control Bar)
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 5, rowSpan: 4),

            // Row 4..5 (5×2): Comfortable thumb-sized Mouse Left (2×2) | Inertial Wheel (1×2) | Right (2×2)
            stableWidget(.interactive(.mouseLeft), row: 4, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 4, col: 2, colSpan: 1, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 4, col: 3, colSpan: 2, rowSpan: 2),

            // Row 6: Feature Modules & Quick Tools
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.screenshot), row: 6, col: 2),
            stableWidget(.shortcut(.spotlight), row: 6, col: 3),
            stableWidget(.module(.openDevices), row: 6, col: 4),

            // Row 7: High-frequency Shortcuts
            stableWidget(.shortcut(.selectAll), row: 7, col: 0),
            stableWidget(.shortcut(.copy), row: 7, col: 1),
            stableWidget(.shortcut(.paste), row: 7, col: 2),
            stableWidget(.shortcut(.cut), row: 7, col: 3),
            stableWidget(.shortcut(.undo), row: 7, col: 4),

            // Row 8: Navigation & Enter/Backspace
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 8, col: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 8, col: 3),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 8, col: 4),

            // Row 9: Fn (1×2) + Arrows + Mute
            stableWidget(.plainFn, row: 9, col: 0, colSpan: 1, rowSpan: 2),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 3),
            stableWidget(.media(.mute), row: 9, col: 4),

            // Row 10: Space + Mod + AppSwitch
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 10, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.plainModifier(primaryMod), row: 10, col: 3),
            stableWidget(.shortcut(.appSwitch), row: 10, col: 4),

            // Row 11: Media + Lightning All-Actions Drawer + Fixed 1×1 Customize at (11, 4)
            stableWidget(.media(.previousTrack), row: 11, col: 0),
            stableWidget(.media(.playPause), row: 11, col: 1),
            stableWidget(.media(.nextTrack), row: 11, col: 2),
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
            // Left 7×5 deck: Wide Air Mouse Laser Radar (7×3) + Big Left (3×2) | Tall Wheel (1×2) | Big Right (3×2)
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 7, rowSpan: 3),
            stableWidget(.interactive(.mouseLeft), row: 3, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 3, col: 3, colSpan: 1, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 3, col: 4, colSpan: 3, rowSpan: 2),

            // Right 5×5 command deck (cols 7..11, leaving bottom-right (4, 11) reserved for Customize/Done)
            // Row 0: Full Keyboard (2×1) + Screenshot + Spotlight + Devices
            stableWidget(.module(.fullKeyboard), row: 0, col: 7, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.screenshot), row: 0, col: 9),
            stableWidget(.shortcut(.spotlight), row: 0, col: 10),
            stableWidget(.module(.openDevices), row: 0, col: 11),

            // Row 1: High-frequency editing shortcuts
            stableWidget(.shortcut(.selectAll), row: 1, col: 7),
            stableWidget(.shortcut(.copy), row: 1, col: 8),
            stableWidget(.shortcut(.paste), row: 1, col: 9),
            stableWidget(.shortcut(.cut), row: 1, col: 10),
            stableWidget(.shortcut(.undo), row: 1, col: 11),

            // Row 2: Navigation & Backspace / Return
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 2, col: 7),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 2, col: 8),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 2, col: 9),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 2, col: 10),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 2, col: 11),

            // Row 3: Fn + Arrows + Mute
            stableWidget(.plainFn, row: 3, col: 7),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 3, col: 8),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 3, col: 9),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 3, col: 10),
            stableWidget(.media(.mute), row: 3, col: 11),

            // Row 4: Media cluster + Lightning Drawer + Fixed Customize cell at (4, 11)
            stableWidget(.media(.previousTrack), row: 4, col: 7),
            stableWidget(.media(.playPause), row: 4, col: 8),
            stableWidget(.media(.nextTrack), row: 4, col: 9),
            stableWidget(.module(.quickShortcutsMenu), row: 4, col: 10)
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

    public static func defaultMediaPresenterPreset(
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass = .compact
    ) -> ModularPanelPreset {
        if screenClass == .expanded {
            return defaultExpandedMediaPresenterPreset(for: deviceType)
        }
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..2: Huge blind-operable PPT / Keynote Previous (2×3) & Next (3×3) Slide buttons
            stableWidget(.presenter(.previousSlide), row: 0, col: 0, colSpan: 2, rowSpan: 3),
            stableWidget(.presenter(.nextSlide), row: 0, col: 2, colSpan: 3, rowSpan: 3),

            // Row 3: Presentation controls
            stableWidget(.presenter(.startPresentation), row: 3, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.presenter(.blackScreen), row: 3, col: 2, colSpan: 2, rowSpan: 1),
            stableWidget(.presenter(.exitPresentation), row: 3, col: 4, colSpan: 1, rowSpan: 1),

            // Rows 4..5: Playback cluster (Prev 1×2 | Big Play/Pause 3×2 | Next 1×2)
            stableWidget(.media(.previousTrack), row: 4, col: 0, colSpan: 1, rowSpan: 2),
            stableWidget(.media(.playPause), row: 4, col: 1, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.nextTrack), row: 4, col: 4, colSpan: 1, rowSpan: 2),

            // Rows 6..7: Volume cluster (Vol- 2×2 | Mute 1×2 | Vol+ 2×2)
            stableWidget(.media(.volumeDown), row: 6, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.media(.mute), row: 6, col: 2, colSpan: 1, rowSpan: 2),
            stableWidget(.media(.volumeUp), row: 6, col: 3, colSpan: 2, rowSpan: 2),

            // Row 8: Brightness + Navigation + Devices
            stableWidget(.media(.brightnessDown), row: 8, col: 0),
            stableWidget(.media(.brightnessUp), row: 8, col: 1),
            stableWidget(.shortcut(.navigateBack), row: 8, col: 2),
            stableWidget(.shortcut(.home), row: 8, col: 3),
            stableWidget(.module(.openDevices), row: 8, col: 4),

            // Row 9: Keyboard & System Shortcuts
            stableWidget(.module(.fullKeyboard), row: 9, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 9, col: 2),
            stableWidget(.shortcut(.screenshot), row: 9, col: 3),
            stableWidget(.shortcut(.lockScreen), row: 9, col: 4),

            // Row 10..11: Quick utility keys + Lightning Drawer + Fixed 1×1 Customize at (11, 4)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 10, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 10, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.appSwitch), row: 10, col: 3),
            stableWidget(.module(.quickShortcutsMenu), row: 10, col: 4),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 11, col: 0),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 11, col: 1),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 11, col: 2),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 11, col: 3)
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

    // MARK: - Expanded Form Factor Built-In Presets (iPhone Duo Unfolded 669×951 & iPad: 8×10 Portrait / 10×7 Landscape)

    private static func defaultExpandedComboPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..4 (8×5): Full-width spacious Trackpad
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 8, rowSpan: 5),

            // Row 5: Mouse Left (3×1) | Middle Wheel (2×1) | Right (3×1)
            stableWidget(.interactive(.mouseLeft), row: 5, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.interactive(.mouseMiddleWheel), row: 5, col: 3, colSpan: 2, rowSpan: 1),
            stableWidget(.interactive(.mouseRight), row: 5, col: 5, colSpan: 3, rowSpan: 1),

            // Row 6: Full Keyboard (2×1) + complete editing bar
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.selectAll), row: 6, col: 2),
            stableWidget(.shortcut(.copy), row: 6, col: 3),
            stableWidget(.shortcut(.paste), row: 6, col: 4),
            stableWidget(.shortcut(.cut), row: 6, col: 5),
            stableWidget(.shortcut(.undo), row: 6, col: 6),
            stableWidget(.shortcut(.redo), row: 6, col: 7),

            // Row 7: System & quick actions + Backspace / Return
            stableWidget(.shortcut(.appSwitch), row: 7, col: 0),
            stableWidget(.shortcut(.spotlight), row: 7, col: 1),
            stableWidget(.shortcut(.screenshot), row: 7, col: 2),
            stableWidget(.shortcut(.showDesktop), row: 7, col: 3),
            stableWidget(.shortcut(.switchInputMethod), row: 7, col: 4),
            stableWidget(.module(.quickShortcutsMenu), row: 7, col: 5),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7),

            // Row 8: Esc / Tab / Mod + Inverted-T Up Arrow + Devices + Media cluster
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 8, col: 1),
            stableWidget(.plainModifier(primaryMod), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 3),
            stableWidget(.module(.openDevices), row: 8, col: 4),
            stableWidget(.media(.previousTrack), row: 8, col: 5),
            stableWidget(.media(.playPause), row: 8, col: 6),
            stableWidget(.media(.nextTrack), row: 8, col: 7),

            // Row 9: Fn + Space + Inverted-T Left/Down/Right + Vol-/Mute + Fixed Customize at (9, 7)
            stableWidget(.plainFn, row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 4),
            stableWidget(.media(.volumeDown), row: 9, col: 5),
            stableWidget(.media(.mute), row: 9, col: 6)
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
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Left 6×7: Massive Trackpad (6×6) + Mouse Left (2×1) | Wheel (2×1) | Right (2×1)
            stableWidget(.interactive(.trackpad), row: 0, col: 0, colSpan: 6, rowSpan: 6),
            stableWidget(.interactive(.mouseLeft), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.interactive(.mouseMiddleWheel), row: 6, col: 2, colSpan: 2, rowSpan: 1),
            stableWidget(.interactive(.mouseRight), row: 6, col: 4, colSpan: 2, rowSpan: 1),

            // Right 4×7 (cols 6..9, reserved Customize at (6, 9))
            stableWidget(.module(.fullKeyboard), row: 0, col: 6, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 0, col: 8),
            stableWidget(.module(.openDevices), row: 0, col: 9),

            stableWidget(.shortcut(.selectAll), row: 1, col: 6),
            stableWidget(.shortcut(.copy), row: 1, col: 7),
            stableWidget(.shortcut(.paste), row: 1, col: 8),
            stableWidget(.shortcut(.cut), row: 1, col: 9),

            stableWidget(.shortcut(.undo), row: 2, col: 6),
            stableWidget(.shortcut(.redo), row: 2, col: 7),
            stableWidget(.shortcut(.screenshot), row: 2, col: 8),
            stableWidget(.module(.quickShortcutsMenu), row: 2, col: 9),

            stableWidget(.shortcut(.appSwitch), row: 3, col: 6),
            stableWidget(.shortcut(.switchInputMethod), row: 3, col: 7),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 3, col: 8),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 3, col: 9),

            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 4, col: 6),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 4, col: 7),
            stableWidget(.plainModifier(primaryMod), row: 4, col: 8),
            stableWidget(.media(.mute), row: 4, col: 9),

            stableWidget(.plainFn, row: 5, col: 6),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 5, col: 7),
            stableWidget(.media(.playPause), row: 5, col: 8),
            stableWidget(.media(.nextTrack), row: 5, col: 9),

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
        let primaryMod = (deviceType == .windows ? KeyboardModifiers.leftControl : KeyboardModifiers.leftGUI).rawValue
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..3 (8×4): Spacious Air Mouse Laser Radar
            stableWidget(.interactive(.airMouseRadar), row: 0, col: 0, colSpan: 8, rowSpan: 4),

            // Rows 4..5 (8×2): Comfortable thumb-sized Mouse Left (3×2) | Wheel (2×2) | Right (3×2)
            stableWidget(.interactive(.mouseLeft), row: 4, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.interactive(.mouseMiddleWheel), row: 4, col: 3, colSpan: 2, rowSpan: 2),
            stableWidget(.interactive(.mouseRight), row: 4, col: 5, colSpan: 3, rowSpan: 2),

            // Row 6: Full Keyboard (2×1) + complete editing bar
            stableWidget(.module(.fullKeyboard), row: 6, col: 0, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.selectAll), row: 6, col: 2),
            stableWidget(.shortcut(.copy), row: 6, col: 3),
            stableWidget(.shortcut(.paste), row: 6, col: 4),
            stableWidget(.shortcut(.cut), row: 6, col: 5),
            stableWidget(.shortcut(.undo), row: 6, col: 6),
            stableWidget(.shortcut(.redo), row: 6, col: 7),

            // Row 7: System & quick actions + Backspace / Return
            stableWidget(.shortcut(.appSwitch), row: 7, col: 0),
            stableWidget(.shortcut(.spotlight), row: 7, col: 1),
            stableWidget(.shortcut(.screenshot), row: 7, col: 2),
            stableWidget(.module(.openDevices), row: 7, col: 3),
            stableWidget(.module(.quickShortcutsMenu), row: 7, col: 4),
            stableWidget(.media(.mute), row: 7, col: 5),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 7, col: 6),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 7, col: 7),

            // Row 8: Esc / Tab / Mod + Up + Media
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 8, col: 0),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 8, col: 1),
            stableWidget(.plainModifier(primaryMod), row: 8, col: 2),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 8, col: 3),
            stableWidget(.media(.previousTrack), row: 8, col: 4),
            stableWidget(.media(.playPause), row: 8, col: 5),
            stableWidget(.media(.nextTrack), row: 8, col: 6),
            stableWidget(.media(.volumeUp), row: 8, col: 7),

            // Row 9: Fn + Space + Left/Down/Right + Home/Vol- + Fixed Customize at (9, 7)
            stableWidget(.plainFn, row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 2),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 4),
            stableWidget(.shortcut(.home), row: 9, col: 5),
            stableWidget(.media(.volumeDown), row: 9, col: 6)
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

            // Right 4×7 (cols 6..9, reserved Customize at (6, 9))
            stableWidget(.module(.fullKeyboard), row: 0, col: 6, colSpan: 2, rowSpan: 1),
            stableWidget(.shortcut(.spotlight), row: 0, col: 8),
            stableWidget(.module(.openDevices), row: 0, col: 9),

            stableWidget(.shortcut(.selectAll), row: 1, col: 6),
            stableWidget(.shortcut(.copy), row: 1, col: 7),
            stableWidget(.shortcut(.paste), row: 1, col: 8),
            stableWidget(.shortcut(.cut), row: 1, col: 9),

            stableWidget(.shortcut(.undo), row: 2, col: 6),
            stableWidget(.shortcut(.redo), row: 2, col: 7),
            stableWidget(.shortcut(.screenshot), row: 2, col: 8),
            stableWidget(.module(.quickShortcutsMenu), row: 2, col: 9),

            stableWidget(.shortcut(.appSwitch), row: 3, col: 6),
            stableWidget(.plainFn, row: 3, col: 7),
            stableWidget(.plainKey(HIDKeyCode.backspace.rawValue), row: 3, col: 8),
            stableWidget(.plainKey(HIDKeyCode.return.rawValue), row: 3, col: 9),

            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 4, col: 6),
            stableWidget(.plainKey(HIDKeyCode.tab.rawValue), row: 4, col: 7),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 4, col: 8),
            stableWidget(.media(.mute), row: 4, col: 9),

            stableWidget(.media(.previousTrack), row: 5, col: 6),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 5, col: 7),
            stableWidget(.media(.playPause), row: 5, col: 8),
            stableWidget(.media(.nextTrack), row: 5, col: 9),

            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 6, col: 6),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 6, col: 7),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 6, col: 8)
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

    private static func defaultExpandedMediaPresenterPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
        let widgets: [ModularWidgetPlacement] = [
            // Rows 0..2 (8×3): Large blind-operable PPT/Keynote slides
            stableWidget(.presenter(.previousSlide), row: 0, col: 0, colSpan: 3, rowSpan: 3),
            stableWidget(.presenter(.nextSlide), row: 0, col: 3, colSpan: 5, rowSpan: 3),

            // Row 3: Presentation controls
            stableWidget(.presenter(.startPresentation), row: 3, col: 0, colSpan: 3, rowSpan: 1),
            stableWidget(.presenter(.blackScreen), row: 3, col: 3, colSpan: 3, rowSpan: 1),
            stableWidget(.presenter(.exitPresentation), row: 3, col: 6, colSpan: 2, rowSpan: 1),

            // Rows 4..5: Playback cluster
            stableWidget(.media(.previousTrack), row: 4, col: 0, colSpan: 2, rowSpan: 2),
            stableWidget(.media(.playPause), row: 4, col: 2, colSpan: 4, rowSpan: 2),
            stableWidget(.media(.nextTrack), row: 4, col: 6, colSpan: 2, rowSpan: 2),

            // Rows 6..7: Volume cluster
            stableWidget(.media(.volumeDown), row: 6, col: 0, colSpan: 3, rowSpan: 2),
            stableWidget(.media(.mute), row: 6, col: 3, colSpan: 2, rowSpan: 2),
            stableWidget(.media(.volumeUp), row: 6, col: 5, colSpan: 3, rowSpan: 2),

            // Row 8: Brightness, nav, keyboard & devices
            stableWidget(.media(.brightnessDown), row: 8, col: 0),
            stableWidget(.media(.brightnessUp), row: 8, col: 1),
            stableWidget(.shortcut(.navigateBack), row: 8, col: 2),
            stableWidget(.shortcut(.home), row: 8, col: 3),
            stableWidget(.module(.fullKeyboard), row: 8, col: 4, colSpan: 2, rowSpan: 1),
            stableWidget(.module(.quickShortcutsMenu), row: 8, col: 6),
            stableWidget(.module(.openDevices), row: 8, col: 7),

            // Row 9: Esc / Space + Arrows + Fixed Customize at (9, 7)
            stableWidget(.plainKey(HIDKeyCode.escape.rawValue), row: 9, col: 0),
            stableWidget(.plainKey(HIDKeyCode.space.rawValue), row: 9, col: 1, colSpan: 2, rowSpan: 1),
            stableWidget(.plainKey(HIDKeyCode.leftArrow.rawValue), row: 9, col: 3),
            stableWidget(.plainKey(HIDKeyCode.downArrow.rawValue), row: 9, col: 4),
            stableWidget(.plainKey(HIDKeyCode.upArrow.rawValue), row: 9, col: 5),
            stableWidget(.plainKey(HIDKeyCode.rightArrow.rawValue), row: 9, col: 6)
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

/// Persists all modular panel presets (both built-in and user-created) per `(HostDeviceType, ModularScreenClass)`.
@MainActor
public final class ModularPanelStore: ObservableObject {
    @Published public private(set) var version: Int = 0
    @Published public var activeScreenClass: ModularScreenClass = .compact
    @Published public var activeCustomPanelID: String? {
        didSet {
            defaults.set(activeCustomPanelID, forKey: activeCustomKey)
        }
    }

    private let defaults: UserDefaults
    private let keyPrefix: String
    private let activeCustomKey: String

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = "settings.modularPanels.v1.",
        screenClass: ModularScreenClass = .compact
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.activeScreenClass = screenClass
        self.activeCustomKey = keyPrefix + "activeCustomPanelID"
        self.activeCustomPanelID = defaults.string(forKey: self.activeCustomKey)
    }

    public func updateScreenClass(canvasWidth: Double, canvasHeight: Double) {
        let next = ModularScreenClass.classify(canvasWidth: canvasWidth, canvasHeight: canvasHeight)
        if activeScreenClass != next {
            activeScreenClass = next
        }
    }

    public func presets(for deviceType: HostDeviceType, screenClass: ModularScreenClass? = nil) -> [ModularPanelPreset] {
        let sc = screenClass ?? activeScreenClass
        guard let data = defaults.data(forKey: storageKey(for: deviceType, screenClass: sc)),
              let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data),
              !decoded.isEmpty else {
            return defaultPresets(for: deviceType, screenClass: sc)
        }
        var result = decoded.filter { $0.id != "builtin.gamepad" }
        let requiredDefaults: [(String, ModularPanelPreset)] = [
            (ModularPanelPreset.comboBuiltInID, ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: sc)),
            (ModularPanelPreset.comboLandscapeBuiltInID, ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: sc)),
            (ModularPanelPreset.airMouseBuiltInID, ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: sc)),
            (ModularPanelPreset.airMouseLandscapeBuiltInID, ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: sc)),
            (ModularPanelPreset.mediaPresenterBuiltInID, ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: sc)),
            (ModularPanelPreset.xboxGamepadBuiltInID, ModularPanelPreset.defaultXboxGamepadPreset()),
            (ModularPanelPreset.switchGamepadBuiltInID, ModularPanelPreset.defaultSwitchGamepadPreset()),
            (ModularPanelPreset.joyConLeftGamepadBuiltInID, ModularPanelPreset.defaultJoyConLeftGamepadPreset()),
            (ModularPanelPreset.joyConRightGamepadBuiltInID, ModularPanelPreset.defaultJoyConRightGamepadPreset()),
            (ModularPanelPreset.pspGamepadBuiltInID, ModularPanelPreset.defaultPSPGamepadPreset())
        ]
        for (idx, entry) in requiredDefaults.enumerated() {
            if !result.contains(where: { $0.id == entry.0 }) {
                result.insert(entry.1, at: min(idx, result.count))
            }
        }
        return result
    }

    public func customPresets(for deviceType: HostDeviceType, screenClass: ModularScreenClass? = nil) -> [ModularPanelPreset] {
        presets(for: deviceType, screenClass: screenClass).filter { !$0.isBuiltIn }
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
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) -> ModularPanelPreset {
        let sc = screenClass ?? activeScreenClass
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "自定义面板 \(customPresets(for: deviceType, screenClass: sc).count + 1)" : trimmed

        var all = presets(for: deviceType, screenClass: sc)
        let created: ModularPanelPreset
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
            created = ModularPanelPreset(
                id: "custom.\(UUID().uuidString)",
                name: resolvedName,
                systemImage: resolvedOrientation == .landscape ? "rectangle.split.2x1.fill" : "square.grid.2x2.fill",
                isBuiltIn: false,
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
        }
        all.append(created)
        save(all, for: deviceType, screenClass: sc)
        return created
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

    public func resetBuiltInPreset(
        id: String,
        for deviceType: HostDeviceType,
        screenClass: ModularScreenClass? = nil
    ) {
        let sc = screenClass ?? activeScreenClass
        var all = presets(for: deviceType, screenClass: sc)
        guard let idx = all.firstIndex(where: { $0.id == id }) else { return }
        switch id {
        case ModularPanelPreset.comboBuiltInID:
            all[idx] = ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.comboLandscapeBuiltInID:
            all[idx] = ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseBuiltInID:
            all[idx] = ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.airMouseLandscapeBuiltInID:
            all[idx] = ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.mediaPresenterBuiltInID:
            all[idx] = ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: sc)
        case ModularPanelPreset.xboxGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultXboxGamepadPreset()
        case ModularPanelPreset.switchGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultSwitchGamepadPreset()
        case ModularPanelPreset.joyConLeftGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultJoyConLeftGamepadPreset()
        case ModularPanelPreset.joyConRightGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultJoyConRightGamepadPreset()
        case ModularPanelPreset.pspGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultPSPGamepadPreset()
        default:
            return
        }
        save(all, for: deviceType, screenClass: sc)
    }

    private func defaultPresets(for deviceType: HostDeviceType, screenClass: ModularScreenClass) -> [ModularPanelPreset] {
        [
            ModularPanelPreset.defaultComboPreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultComboLandscapePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultAirMousePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultAirMouseLandscapePreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType, screenClass: screenClass),
            ModularPanelPreset.defaultXboxGamepadPreset(),
            ModularPanelPreset.defaultSwitchGamepadPreset(),
            ModularPanelPreset.defaultJoyConLeftGamepadPreset(),
            ModularPanelPreset.defaultJoyConRightGamepadPreset(),
            ModularPanelPreset.defaultPSPGamepadPreset()
        ]
    }

    private func save(_ all: [ModularPanelPreset], for deviceType: HostDeviceType, screenClass: ModularScreenClass) {
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey(for: deviceType, screenClass: screenClass))
        }
        version &+= 1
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
