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
    case pspController

    public var minColSpan: Int { ModularPanelPreset.columns }
    public var minRowSpan: Int { ModularPanelPreset.rows }
    public var defaultColSpan: Int { ModularPanelPreset.columns }
    public var defaultRowSpan: Int { ModularPanelPreset.rows }

    public var title: String {
        switch self {
        case .xboxController: return "Xbox 手柄"
        case .switchJoyConController: return "Switch Joy-Con"
        case .pspController: return "PSP-3000"
        }
    }

    public var subtitle: String {
        switch self {
        case .xboxController: return "全屏横屏 · Xbox Series X|S"
        case .switchJoyConController: return "全屏横屏 · 双 Joy-Con"
        case .pspController: return "全屏横屏 · PSP 经典掌机"
        }
    }

    public var systemImage: String {
        switch self {
        case .xboxController: return "gamecontroller.fill"
        case .switchJoyConController: return "gamecontroller.fill"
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

/// Complete user-customizable modular panel preset (built-in Combo, built-in Air Mouse, or user-created).
/// Every cell in the 5-column × 12-row grid is free except cell `(11, 4)` which is permanently
/// reserved for the 1×1 bottom-right Customize/Done button.
public struct ModularPanelPreset: Identifiable, Codable, Hashable, Sendable {
    public static let columns = 5
    public static let rows = 12
    public static let customizeRow = 11
    public static let customizeCol = 4

    public static let comboBuiltInID = "builtin.combo"
    public static let airMouseBuiltInID = "builtin.airMouse"
    public static let mediaPresenterBuiltInID = "builtin.mediaPresenter"
    public static let xboxGamepadBuiltInID = "builtin.gamepad.xbox"
    public static let switchGamepadBuiltInID = "builtin.gamepad.switch"
    public static let pspGamepadBuiltInID = "builtin.gamepad.psp"

    public var id: String
    public var name: String
    public var systemImage: String
    public var isBuiltIn: Bool
    public var widgets: [ModularWidgetPlacement]
    public var radarSwipes: RadarSwipeMapping

    public init(
        id: String,
        name: String,
        systemImage: String = "square.grid.3x3.topleft.filled",
        isBuiltIn: Bool = false,
        widgets: [ModularWidgetPlacement],
        radarSwipes: RadarSwipeMapping = .default
    ) {
        self.id = id
        self.name = name
        self.systemImage = systemImage
        self.isBuiltIn = isBuiltIn
        self.widgets = Self.sanitized(widgets)
        self.radarSwipes = radarSwipes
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

    public var requiresLandscapeOnly: Bool {
        fullScreenGamepadConsole != nil
    }

    public var hasTrackpadWidget: Bool {
        widgets.contains { $0.item == .interactive(.trackpad) }
    }

    public static func isReservedCustomizeCell(row: Int, col: Int) -> Bool {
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

    public func widget(atRow row: Int, col: Int) -> ModularWidgetPlacement? {
        widgets.first { $0.occupies(row: row, col: col) }
    }

    public func widget(withID id: UUID) -> ModularWidgetPlacement? {
        widgets.first { $0.id == id }
    }

    public func emptyCells() -> [(row: Int, col: Int)] {
        var out: [(Int, Int)] = []
        for r in 0..<Self.rows {
            for c in 0..<Self.columns {
                if Self.isReservedCustomizeCell(row: r, col: c) { continue }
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
                colSpan: Self.columns,
                rowSpan: Self.rows
            )
            widgets = [full]
            return full.id
        }

        guard !Self.isReservedCustomizeCell(row: row, col: col),
              row >= 0, row < Self.rows, col >= 0, col < Self.columns else {
            return nil
        }

        let desiredW = max(item.minColSpan, item.defaultColSpan)
        let desiredH = max(item.minRowSpan, item.defaultRowSpan)

        // Pick anchor starting at (row, col), shifting left/up if hitting edges or reserved (11, 4).
        guard let rect = Self.resolvePlacementRect(
            preferredRow: row,
            preferredCol: col,
            colSpan: desiredW,
            rowSpan: desiredH
        ) ?? Self.resolvePlacementRect(
            preferredRow: row,
            preferredCol: col,
            colSpan: item.minColSpan,
            rowSpan: item.minRowSpan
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
                colSpan: Self.columns,
                rowSpan: Self.rows
            )
            widgets = [full]
            return true
        }
        let targetColSpan = max(item.minColSpan, existing.colSpan)
        let targetRowSpan = max(item.minRowSpan, existing.rowSpan)
        guard let rect = Self.resolvePlacementRect(
            preferredRow: existing.row,
            preferredCol: existing.col,
            colSpan: targetColSpan,
            rowSpan: targetRowSpan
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
        let clampedW = max(current.item.minColSpan, min(Self.columns, desiredColSpan))
        let clampedH = max(current.item.minRowSpan, min(Self.rows, desiredRowSpan))
        if current.colSpan == clampedW && current.rowSpan == clampedH {
            return (current.row, current.col, clampedW, clampedH)
        }
        return Self.resolvePlacementRect(
            preferredRow: current.row,
            preferredCol: current.col,
            colSpan: clampedW,
            rowSpan: clampedH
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
        guard !Self.isReservedCustomizeCell(row: targetRow, col: targetCol),
              targetRow >= 0, targetRow < Self.rows,
              targetCol >= 0, targetCol < Self.columns,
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
            rowSpan: moving.rowSpan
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
            if let spot = Self.firstFitOrigin(colSpan: displaced.colSpan, rowSpan: displaced.rowSpan, in: next) {
                var moved = displaced
                moved.row = spot.row
                moved.col = spot.col
                next.append(moved)
            } else if (displaced.colSpan > displaced.item.minColSpan || displaced.rowSpan > displaced.item.minRowSpan),
                      let minSpot = Self.firstFitOrigin(
                        colSpan: displaced.item.minColSpan,
                        rowSpan: displaced.item.minRowSpan,
                        in: next
                      ) {
                var shrunk = displaced
                shrunk.row = minSpot.row
                shrunk.col = minSpot.col
                shrunk.colSpan = displaced.item.minColSpan
                shrunk.rowSpan = displaced.item.minRowSpan
                next.append(shrunk)
            }
        }
        widgets = Self.sanitized(next)
    }

    private static func resolvePlacementRect(
        preferredRow: Int,
        preferredCol: Int,
        colSpan: Int,
        rowSpan: Int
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
            if isValidRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan) {
                return (r, c, colSpan, rowSpan)
            }
        }
        return nil
    }

    private static func firstFitOrigin(
        colSpan: Int,
        rowSpan: Int,
        in existing: [ModularWidgetPlacement]
    ) -> (row: Int, col: Int)? {
        guard colSpan >= 1, rowSpan >= 1, colSpan <= columns, rowSpan <= rows else { return nil }
        for r in 0...(rows - rowSpan) {
            for c in 0...(columns - colSpan) {
                guard isValidRect(row: r, col: c, colSpan: colSpan, rowSpan: rowSpan) else { continue }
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

    private static func sanitized(_ raw: [ModularWidgetPlacement]) -> [ModularWidgetPlacement] {
        if let fullConsole = raw.first(where: { $0.item.isGamepadWidget }) {
            return [
                ModularWidgetPlacement(
                    id: fullConsole.id,
                    item: fullConsole.item,
                    row: 0,
                    col: 0,
                    colSpan: Self.columns,
                    rowSpan: Self.rows
                )
            ]
        }
        var accepted: [ModularWidgetPlacement] = []
        for w in raw {
            guard isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan) else { continue }
            if !accepted.contains(where: { $0.overlaps(w) }) {
                accepted.append(w)
            }
        }
        return accepted.sorted {
            if $0.row != $1.row { return $0.row < $1.row }
            return $0.col < $1.col
        }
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

    public static func defaultComboPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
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
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultAirMousePreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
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
            widgets: widgets,
            radarSwipes: .default
        )
    }

    public static func defaultMediaPresenterPreset(for deviceType: HostDeviceType) -> ModularPanelPreset {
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

    public static func blankCustomPreset(name: String, deviceType: HostDeviceType) -> ModularPanelPreset {
        ModularPanelPreset(
            id: "custom.\(UUID().uuidString)",
            name: name,
            systemImage: "square.grid.2x2.fill",
            isBuiltIn: false,
            widgets: [
                ModularWidgetPlacement(item: .interactive(.trackpad), row: 0, col: 0, colSpan: 5, rowSpan: 4),
                ModularWidgetPlacement(item: .interactive(.mouseLeft), row: 4, col: 0, colSpan: 2, rowSpan: 1),
                ModularWidgetPlacement(item: .interactive(.mouseMiddleWheel), row: 4, col: 2, colSpan: 1, rowSpan: 1),
                ModularWidgetPlacement(item: .interactive(.mouseRight), row: 4, col: 3, colSpan: 2, rowSpan: 1),
                ModularWidgetPlacement(item: .module(.fullKeyboard), row: 5, col: 0, colSpan: 2, rowSpan: 1)
            ],
            radarSwipes: .default
        )
    }
}

// MARK: - Multi-Panel Persistence Store (Built-In Combo + AirMouse + Unlimited User Custom Panels)

/// Persists all modular panel presets (both built-in and user-created) per `HostDeviceType`.
@MainActor
public final class ModularPanelStore: ObservableObject {
    @Published public private(set) var version: Int = 0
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
        keyPrefix: String = "settings.modularPanels.v1."
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.activeCustomKey = keyPrefix + "activeCustomPanelID"
        self.activeCustomPanelID = defaults.string(forKey: self.activeCustomKey)
    }

    public func presets(for deviceType: HostDeviceType) -> [ModularPanelPreset] {
        guard let data = defaults.data(forKey: storageKey(for: deviceType)),
              let decoded = try? JSONDecoder().decode([ModularPanelPreset].self, from: data),
              !decoded.isEmpty else {
            return defaultPresets(for: deviceType)
        }
        var result = decoded.filter { $0.id != "builtin.gamepad" }
        let requiredDefaults: [(String, ModularPanelPreset)] = [
            (ModularPanelPreset.comboBuiltInID, ModularPanelPreset.defaultComboPreset(for: deviceType)),
            (ModularPanelPreset.airMouseBuiltInID, ModularPanelPreset.defaultAirMousePreset(for: deviceType)),
            (ModularPanelPreset.mediaPresenterBuiltInID, ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType)),
            (ModularPanelPreset.xboxGamepadBuiltInID, ModularPanelPreset.defaultXboxGamepadPreset()),
            (ModularPanelPreset.switchGamepadBuiltInID, ModularPanelPreset.defaultSwitchGamepadPreset()),
            (ModularPanelPreset.pspGamepadBuiltInID, ModularPanelPreset.defaultPSPGamepadPreset())
        ]
        for (idx, entry) in requiredDefaults.enumerated() {
            if !result.contains(where: { $0.id == entry.0 }) {
                result.insert(entry.1, at: min(idx, result.count))
            }
        }
        return result
    }

    public func customPresets(for deviceType: HostDeviceType) -> [ModularPanelPreset] {
        presets(for: deviceType).filter { !$0.isBuiltIn }
    }

    public func preset(id: String, for deviceType: HostDeviceType) -> ModularPanelPreset {
        let all = presets(for: deviceType)
        if let found = all.first(where: { $0.id == id }) {
            return found
        }
        switch id {
        case ModularPanelPreset.airMouseBuiltInID:
            return ModularPanelPreset.defaultAirMousePreset(for: deviceType)
        case ModularPanelPreset.mediaPresenterBuiltInID:
            return ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType)
        case ModularPanelPreset.xboxGamepadBuiltInID, "builtin.gamepad":
            return ModularPanelPreset.defaultXboxGamepadPreset()
        case ModularPanelPreset.switchGamepadBuiltInID:
            return ModularPanelPreset.defaultSwitchGamepadPreset()
        case ModularPanelPreset.pspGamepadBuiltInID:
            return ModularPanelPreset.defaultPSPGamepadPreset()
        default:
            return all.first ?? ModularPanelPreset.defaultComboPreset(for: deviceType)
        }
    }

    public func updatePreset(
        id: String,
        for deviceType: HostDeviceType,
        mutate: (inout ModularPanelPreset) -> Void
    ) {
        var all = presets(for: deviceType)
        guard let idx = all.firstIndex(where: { $0.id == id }) else { return }
        mutate(&all[idx])
        save(all, for: deviceType)
    }

    @discardableResult
    public func createCustomPreset(
        name: String,
        duplicating sourceID: String? = nil,
        for deviceType: HostDeviceType
    ) -> ModularPanelPreset {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "自定义面板 \(customPresets(for: deviceType).count + 1)" : trimmed

        var all = presets(for: deviceType)
        let created: ModularPanelPreset
        if let sourceID, let src = all.first(where: { $0.id == sourceID }) {
            let clonedWidgets = src.widgets.map {
                ModularWidgetPlacement(
                    id: UUID(),
                    item: $0.item,
                    row: $0.row,
                    col: $0.col,
                    colSpan: $0.colSpan,
                    rowSpan: $0.rowSpan
                )
            }
            created = ModularPanelPreset(
                id: "custom.\(UUID().uuidString)",
                name: resolvedName,
                systemImage: "square.grid.2x2.fill",
                isBuiltIn: false,
                widgets: clonedWidgets,
                radarSwipes: src.radarSwipes
            )
        } else {
            created = ModularPanelPreset.blankCustomPreset(name: resolvedName, deviceType: deviceType)
        }
        all.append(created)
        save(all, for: deviceType)
        return created
    }

    public func renamePreset(id: String, to newName: String, for deviceType: HostDeviceType) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updatePreset(id: id, for: deviceType) { preset in
            preset.name = trimmed
        }
    }

    public func deleteCustomPreset(id: String, for deviceType: HostDeviceType) {
        var all = presets(for: deviceType)
        guard let idx = all.firstIndex(where: { $0.id == id && !$0.isBuiltIn }) else { return }
        all.remove(at: idx)
        if activeCustomPanelID == id {
            activeCustomPanelID = nil
        }
        save(all, for: deviceType)
    }

    public func resetBuiltInPreset(id: String, for deviceType: HostDeviceType) {
        var all = presets(for: deviceType)
        guard let idx = all.firstIndex(where: { $0.id == id }) else { return }
        switch id {
        case ModularPanelPreset.comboBuiltInID:
            all[idx] = ModularPanelPreset.defaultComboPreset(for: deviceType)
        case ModularPanelPreset.airMouseBuiltInID:
            all[idx] = ModularPanelPreset.defaultAirMousePreset(for: deviceType)
        case ModularPanelPreset.mediaPresenterBuiltInID:
            all[idx] = ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType)
        case ModularPanelPreset.xboxGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultXboxGamepadPreset()
        case ModularPanelPreset.switchGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultSwitchGamepadPreset()
        case ModularPanelPreset.pspGamepadBuiltInID:
            all[idx] = ModularPanelPreset.defaultPSPGamepadPreset()
        default:
            return
        }
        save(all, for: deviceType)
    }

    private func defaultPresets(for deviceType: HostDeviceType) -> [ModularPanelPreset] {
        [
            ModularPanelPreset.defaultComboPreset(for: deviceType),
            ModularPanelPreset.defaultAirMousePreset(for: deviceType),
            ModularPanelPreset.defaultMediaPresenterPreset(for: deviceType),
            ModularPanelPreset.defaultXboxGamepadPreset(),
            ModularPanelPreset.defaultSwitchGamepadPreset(),
            ModularPanelPreset.defaultPSPGamepadPreset()
        ]
    }

    private func save(_ all: [ModularPanelPreset], for deviceType: HostDeviceType) {
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: storageKey(for: deviceType))
        }
        version &+= 1
    }

    private func storageKey(for deviceType: HostDeviceType) -> String {
        keyPrefix + deviceType.rawValue
    }
}
