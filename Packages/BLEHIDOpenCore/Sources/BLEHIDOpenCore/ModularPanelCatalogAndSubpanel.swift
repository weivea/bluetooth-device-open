import Foundation

// MARK: - Depth-1 Expandable Subpanel Definition (Pure-BLE Edition)

/// Configurable single-level expandable subpanel (`2...12 × 2...12` internal grid).
/// Replaces the legacy fixed `quickShortcutsMenu` drawer; can host any pure-BLE widget
/// (shortcuts, media, presenter, keys, trackpad, Taptic dial), while rejecting nested `.subpanel` items.
public struct ModularSubpanelDefinition: Codable, Hashable, Sendable {
    public static let minGridDimension = 2
    public static let maxGridDimension = 12
    public static let defaultGridColumns = 4
    public static let defaultGridRows = 3
    public static let maxWidgets = 32

    public var title: String
    public var gridColumns: Int
    public var gridRows: Int
    public var autoDismiss: Bool

    public var localizedTitle: String {
        CoreL10n.tr(title)
    }
    public var widgets: [ModularWidgetPlacement]

    public init(
        title: String = "快捷工具",
        gridColumns: Int = ModularSubpanelDefinition.defaultGridColumns,
        gridRows: Int = ModularSubpanelDefinition.defaultGridRows,
        autoDismiss: Bool = false,
        widgets: [ModularWidgetPlacement] = []
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = trimmed.isEmpty ? "快捷工具" : String(trimmed.prefix(24))
        let cols = max(Self.minGridDimension, min(Self.maxGridDimension, gridColumns))
        let rows = max(Self.minGridDimension, min(Self.maxGridDimension, gridRows))
        self.gridColumns = cols
        self.gridRows = rows
        self.autoDismiss = autoDismiss
        self.widgets = Self.sanitized(widgets, columns: cols, rows: rows)
    }

    private enum CodingKeys: String, CodingKey {
        case title
        case gridColumns
        case gridRows
        case autoDismiss
        case widgets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let title = try container.decodeIfPresent(String.self, forKey: .title) ?? "快捷工具"
        let cols = try container.decodeIfPresent(Int.self, forKey: .gridColumns) ?? Self.defaultGridColumns
        let rows = try container.decodeIfPresent(Int.self, forKey: .gridRows) ?? Self.defaultGridRows
        let autoDismiss = try container.decodeIfPresent(Bool.self, forKey: .autoDismiss) ?? false
        let widgets = try container.decodeIfPresent([ModularWidgetPlacement].self, forKey: .widgets) ?? []
        self.init(
            title: title,
            gridColumns: cols,
            gridRows: rows,
            autoDismiss: autoDismiss,
            widgets: widgets
        )
    }

    public static func isValidRect(
        row: Int,
        col: Int,
        colSpan: Int,
        rowSpan: Int,
        columns: Int,
        rows: Int
    ) -> Bool {
        colSpan >= 1 && rowSpan >= 1
            && row >= 0 && col >= 0
            && row + rowSpan <= rows
            && col + colSpan <= columns
    }

    public func isValidRect(row: Int, col: Int, colSpan: Int, rowSpan: Int) -> Bool {
        Self.isValidRect(row: row, col: col, colSpan: colSpan, rowSpan: rowSpan, columns: gridColumns, rows: gridRows)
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
                if widget(atRow: r, col: c) == nil {
                    out.append((r, c))
                }
            }
        }
        return out
    }

    @discardableResult
    public mutating func insert(_ item: ModularPanelItem, atRow row: Int, col: Int) -> UUID? {
        guard !item.isSubpanel, !item.isGamepadWidget else { return nil }
        guard widgets.count < Self.maxWidgets else { return nil }
        guard row >= 0, row < gridRows, col >= 0, col < gridColumns else { return nil }
        let desiredW = min(gridColumns, max(item.minColSpan, item.defaultColSpan))
        let desiredH = min(gridRows, max(item.minRowSpan, item.defaultRowSpan))
        let minW = min(gridColumns, item.minColSpan)
        let minH = min(gridRows, item.minRowSpan)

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

    @discardableResult
    public mutating func replaceItem(of id: UUID, with item: ModularPanelItem) -> Bool {
        guard !item.isSubpanel, !item.isGamepadWidget, let existing = widget(withID: id) else { return false }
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

    @discardableResult
    public mutating func moveOrSwapWidget(id: UUID, toRow targetRow: Int, toCol targetCol: Int) -> Bool {
        guard targetRow >= 0, targetRow < gridRows,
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
                let swappedSrc = ModularWidgetPlacement(
                    id: moving.id,
                    item: moving.item,
                    row: target.row,
                    col: target.col,
                    colSpan: target.colSpan,
                    rowSpan: target.rowSpan
                )
                let swappedDst = ModularWidgetPlacement(
                    id: target.id,
                    item: target.item,
                    row: moving.row,
                    col: moving.col,
                    colSpan: moving.colSpan,
                    rowSpan: moving.rowSpan
                )
                widgets[srcIdx] = swappedSrc
                widgets[dstIdx] = swappedDst
                widgets = Self.sanitized(widgets, columns: gridColumns, rows: gridRows)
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

    public mutating func resizeGrid(columns newCols: Int, rows newRows: Int) {
        let cols = max(Self.minGridDimension, min(Self.maxGridDimension, newCols))
        let rows = max(Self.minGridDimension, min(Self.maxGridDimension, newRows))
        guard cols != gridColumns || rows != gridRows else { return }
        gridColumns = cols
        gridRows = rows
        var repacked: [ModularWidgetPlacement] = []
        for w in widgets {
            let cw = min(cols, max(w.item.minColSpan, w.colSpan))
            let ch = min(rows, max(w.item.minRowSpan, w.rowSpan))
            if w.row + ch <= rows && w.col + cw <= cols {
                let candidate = ModularWidgetPlacement(id: w.id, item: w.item, row: w.row, col: w.col, colSpan: cw, rowSpan: ch)
                if !repacked.contains(where: { $0.overlaps(candidate) }) {
                    repacked.append(candidate)
                    continue
                }
            }
            if let origin = Self.firstFitOrigin(colSpan: cw, rowSpan: ch, columns: cols, rows: rows, in: repacked) {
                repacked.append(ModularWidgetPlacement(id: w.id, item: w.item, row: origin.row, col: origin.col, colSpan: cw, rowSpan: ch))
            } else if let origin = Self.firstFitOrigin(colSpan: min(cols, w.item.minColSpan), rowSpan: min(rows, w.item.minRowSpan), columns: cols, rows: rows, in: repacked) {
                repacked.append(ModularWidgetPlacement(id: w.id, item: w.item, row: origin.row, col: origin.col, colSpan: min(cols, w.item.minColSpan), rowSpan: min(rows, w.item.minRowSpan)))
            }
        }
        widgets = Self.sanitized(repacked, columns: cols, rows: rows)
    }

    private mutating func relocateAndCommit(_ primary: ModularWidgetPlacement, replacingID: UUID?) {
        let remaining = widgets.filter { $0.id != replacingID && $0.id != primary.id }
        var placed: [ModularWidgetPlacement] = [primary]
        var displaced: [ModularWidgetPlacement] = []

        for other in remaining {
            if other.overlaps(primary) {
                displaced.append(other)
            } else {
                placed.append(other)
            }
        }

        for item in displaced {
            if let origin = Self.firstFitOrigin(colSpan: item.colSpan, rowSpan: item.rowSpan, columns: gridColumns, rows: gridRows, in: placed) {
                placed.append(ModularWidgetPlacement(id: item.id, item: item.item, row: origin.row, col: origin.col, colSpan: item.colSpan, rowSpan: item.rowSpan))
            } else if let origin = Self.firstFitOrigin(colSpan: min(gridColumns, item.item.minColSpan), rowSpan: min(gridRows, item.item.minRowSpan), columns: gridColumns, rows: gridRows, in: placed) {
                placed.append(ModularWidgetPlacement(id: item.id, item: item.item, row: origin.row, col: origin.col, colSpan: min(gridColumns, item.item.minColSpan), rowSpan: min(gridRows, item.item.minRowSpan)))
            }
        }

        widgets = Self.sanitized(placed, columns: gridColumns, rows: gridRows)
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
        let startR = max(0, min(preferredRow, rows - rowSpan))
        let startC = max(0, min(preferredCol, columns - colSpan))
        return (startR, startC, colSpan, rowSpan)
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
                let probe = ModularWidgetPlacement(item: .module(.fullKeyboard), row: r, col: c, colSpan: colSpan, rowSpan: rowSpan)
                if !existing.contains(where: { $0.overlaps(probe) }) {
                    return (r, c)
                }
            }
        }
        return nil
    }

    private static func sanitized(_ raw: [ModularWidgetPlacement], columns: Int, rows: Int) -> [ModularWidgetPlacement] {
        var accepted: [ModularWidgetPlacement] = []
        for w in raw {
            guard !w.item.isSubpanel, !w.item.isGamepadWidget else { continue }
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

    /// Default pure-BLE quick tools subpanel replacing legacy `quickShortcutsMenu`.
    public static func defaultQuickToolsSubpanel(for deviceType: HostDeviceType = .macOS) -> ModularSubpanelDefinition {
        func child(_ item: ModularPanelItem, row: Int, col: Int) -> ModularWidgetPlacement {
            let id = UUID(uuidString: String(format: "00000000-0000-4000-B000-00000000%02X%02X", row, col)) ?? UUID()
            return ModularWidgetPlacement(id: id, item: item, row: row, col: col)
        }
        let items: [ModularWidgetPlacement] = [
            // Row 0: Editing & Selection
            child(.shortcut(.selectAll), row: 0, col: 0),
            child(.shortcut(.cut), row: 0, col: 1),
            child(.shortcut(.save), row: 0, col: 2),
            child(.shortcut(.find), row: 0, col: 3),
            // Row 1: Browser & Window navigation
            child(.shortcut(.newTab), row: 1, col: 0),
            child(.shortcut(.closeTab), row: 1, col: 1),
            child(.shortcut(.previousTab), row: 1, col: 2),
            child(.shortcut(.nextTab), row: 1, col: 3),
            // Row 2: Media & System utilities
            child(.media(.volumeDown), row: 2, col: 0),
            child(.media(.playPause), row: 2, col: 1),
            child(.media(.volumeUp), row: 2, col: 2),
            child(.media(.mute), row: 2, col: 3),
            // Row 3: Zoom & Devices
            child(.shortcut(.zoomOut), row: 3, col: 0),
            child(.shortcut(.zoomIn), row: 3, col: 1),
            child(.shortcut(.lockScreen), row: 3, col: 2),
            child(.module(.openDevices), row: 3, col: 3)
        ]
        return ModularSubpanelDefinition(
            title: "常用工具",
            gridColumns: 4,
            gridRows: 4,
            autoDismiss: false,
            widgets: items
        )
    }
}

// MARK: - Two-Level Panel Groups & Dynamic Catalog

/// User-created top-level panel group holding optional ordered Level-2 subgroups.
public struct ModularPanelGroup: Identifiable, Codable, Hashable, Sendable {
    public var name: String
    public var icon: String?
    public var subgroups: [String]

    public var id: String { name }

    public init(name: String, icon: String? = nil, subgroups: [String] = []) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = String(trimmed.prefix(32))
        self.icon = icon
        var unique: [String] = []
        for s in subgroups {
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && !unique.contains(clean) {
                unique.append(String(clean.prefix(32)))
            }
        }
        self.subgroups = unique
    }
}

/// Data-driven two-level group & pinning catalog driving `PanelsHubView`.
public enum ModularPanelCatalog {
    /// Localizes built-in group, subgroup, and filter names while returning user-created custom group names unchanged.
    public static func localizedGroupName(_ raw: String) -> String {
        CoreL10n.tr(raw)
    }

    private static let preferredBuiltInOrder: [String] = [
        ModularPanelPreset.defaultCategoryKeyboardMouse,
        ModularPanelPreset.defaultCategoryTabletTV,
        ModularPanelPreset.defaultCategoryGamepad
    ]

    public struct TopGroupTab: Identifiable, Hashable, Sendable {
        public let name: String
        public let count: Int
        public let isSystem: Bool
        public let isDefaultCustom: Bool
        public let icon: String?
        public let subgroups: [String]

        public var id: String { name }

        public init(
            name: String,
            count: Int,
            isSystem: Bool,
            isDefaultCustom: Bool,
            icon: String? = nil,
            subgroups: [String] = []
        ) {
            self.name = name
            self.count = count
            self.isSystem = isSystem
            self.isDefaultCustom = isDefaultCustom
            self.icon = icon
            self.subgroups = subgroups
        }
    }

    public struct SubgroupSection: Identifiable, Hashable, Sendable {
        public let groupName: String
        public let title: String?
        public let presets: [ModularPanelPreset]

        public var id: String { "\(groupName)::\(title ?? "__default__")" }

        public init(groupName: String, title: String?, presets: [ModularPanelPreset]) {
            self.groupName = groupName
            self.title = title
            self.presets = presets
        }
    }

    public struct AllViewGroupBlock: Identifiable, Hashable, Sendable {
        public let groupName: String
        public let isSystem: Bool
        public let icon: String?
        public let totalCount: Int
        public let subgroups: [SubgroupSection]

        public var id: String { groupName }

        public init(
            groupName: String,
            isSystem: Bool,
            icon: String? = nil,
            totalCount: Int,
            subgroups: [SubgroupSection]
        ) {
            self.groupName = groupName
            self.isSystem = isSystem
            self.icon = icon
            self.totalCount = totalCount
            self.subgroups = subgroups
        }
    }

    public static func sortPinnedFirst(_ presets: [ModularPanelPreset]) -> [ModularPanelPreset] {
        presets.filter(\.pinned) + presets.filter { !$0.pinned }
    }

    public static func pinnedPresets(from presets: [ModularPanelPreset]) -> [ModularPanelPreset] {
        let allPinned = presets.filter(\.pinned)
        return allPinned.filter { !$0.isBuiltIn } + allPinned.filter(\.isBuiltIn)
    }

    public static func topGroups(
        from presets: [ModularPanelPreset],
        customGroups: [ModularPanelGroup] = [],
        includeDefaultCustomWhenEmpty: Bool = true
    ) -> [TopGroupTab] {
        var countsByGroup: [String: Int] = [:]
        var discoveredSubgroupsByGroup: [String: [String]] = [:]
        var discoveredCustomGroupOrder: [String] = []

        for preset in presets {
            let g = preset.resolvedGroup
            countsByGroup[g, default: 0] += 1
            if let sub = preset.resolvedSubgroup, !sub.isEmpty {
                var list = discoveredSubgroupsByGroup[g] ?? []
                if !list.contains(sub) {
                    list.append(sub)
                    discoveredSubgroupsByGroup[g] = list
                }
            }
            if g != ModularPanelPreset.systemBuiltInGroup &&
                g != ModularPanelPreset.defaultCustomGroup &&
                !discoveredCustomGroupOrder.contains(g) {
                discoveredCustomGroupOrder.append(g)
            }
        }

        let customMetaByName = Dictionary(uniqueKeysWithValues: customGroups.map { ($0.name, $0) })
        var tabs: [TopGroupTab] = [
            TopGroupTab(
                name: ModularPanelPreset.systemBuiltInGroup,
                count: countsByGroup[ModularPanelPreset.systemBuiltInGroup] ?? 0,
                isSystem: true,
                isDefaultCustom: false,
                icon: "square.grid.2x2.fill",
                subgroups: preferredBuiltInOrder
            )
        ]

        let defaultCustomCount = countsByGroup[ModularPanelPreset.defaultCustomGroup] ?? 0
        let defaultCustomDeclared = customMetaByName[ModularPanelPreset.defaultCustomGroup]?.subgroups ?? []
        if includeDefaultCustomWhenEmpty || defaultCustomCount > 0 || customMetaByName[ModularPanelPreset.defaultCustomGroup] != nil {
            tabs.append(TopGroupTab(
                name: ModularPanelPreset.defaultCustomGroup,
                count: defaultCustomCount,
                isSystem: false,
                isDefaultCustom: true,
                icon: "sparkles.rectangle.stack",
                subgroups: mergedSubgroupOrder(
                    declared: defaultCustomDeclared,
                    discovered: discoveredSubgroupsByGroup[ModularPanelPreset.defaultCustomGroup] ?? []
                )
            ))
        }

        var addedNamed = Set<String>()
        for meta in customGroups where meta.name != ModularPanelPreset.defaultCustomGroup && !ModularPanelPreset.reservedGroupNames.contains(meta.name) {
            guard addedNamed.insert(meta.name).inserted else { continue }
            tabs.append(TopGroupTab(
                name: meta.name,
                count: countsByGroup[meta.name] ?? 0,
                isSystem: false,
                isDefaultCustom: false,
                icon: meta.icon,
                subgroups: mergedSubgroupOrder(
                    declared: meta.subgroups,
                    discovered: discoveredSubgroupsByGroup[meta.name] ?? []
                )
            ))
        }
        for name in discoveredCustomGroupOrder where addedNamed.insert(name).inserted {
            tabs.append(TopGroupTab(
                name: name,
                count: countsByGroup[name] ?? 0,
                isSystem: false,
                isDefaultCustom: false,
                icon: nil,
                subgroups: discoveredSubgroupsByGroup[name] ?? []
            ))
        }
        return tabs
    }

    public static func sections(
        inGroup groupName: String,
        from presets: [ModularPanelPreset],
        customGroups: [ModularPanelGroup] = [],
        includeEmptyDeclaredSubgroups: Bool = false
    ) -> [SubgroupSection] {
        let matching = presets.filter { $0.resolvedGroup == groupName }
        if groupName == ModularPanelPreset.systemBuiltInGroup {
            return preferredBuiltInOrder.compactMap { sub in
                let items = sortPinnedFirst(matching.filter { $0.resolvedSubgroup == sub })
                guard !items.isEmpty else { return nil }
                return SubgroupSection(groupName: groupName, title: sub, presets: items)
            }
        }

        let declared = customGroups.first(where: { $0.name == groupName })?.subgroups ?? []
        var discovered: [String] = []
        var bySub: [String: [ModularPanelPreset]] = [:]
        var ungrouped: [ModularPanelPreset] = []

        for p in matching {
            if let sub = p.resolvedSubgroup, !sub.isEmpty {
                if !discovered.contains(sub) { discovered.append(sub) }
                bySub[sub, default: []].append(p)
            } else {
                ungrouped.append(p)
            }
        }

        let orderedNames = mergedSubgroupOrder(declared: declared, discovered: discovered)
        var result: [SubgroupSection] = []
        if !ungrouped.isEmpty {
            result.append(SubgroupSection(groupName: groupName, title: nil, presets: sortPinnedFirst(ungrouped)))
        }
        for sub in orderedNames {
            let items = sortPinnedFirst(bySub[sub] ?? [])
            if !items.isEmpty || includeEmptyDeclaredSubgroups {
                result.append(SubgroupSection(groupName: groupName, title: sub, presets: items))
            }
        }
        return result
    }

    public static func allViewBlocks(
        from presets: [ModularPanelPreset],
        customGroups: [ModularPanelGroup] = []
    ) -> [AllViewGroupBlock] {
        let tabs = topGroups(from: presets, customGroups: customGroups, includeDefaultCustomWhenEmpty: false)
        let customTabs = tabs.filter { !$0.isSystem }
        let systemTabs = tabs.filter(\.isSystem)
        return (customTabs + systemTabs).compactMap { tab in
            let secs = sections(
                inGroup: tab.name,
                from: presets,
                customGroups: customGroups,
                includeEmptyDeclaredSubgroups: false
            )
            guard !secs.isEmpty || !tab.isSystem else { return nil }
            return AllViewGroupBlock(
                groupName: tab.name,
                isSystem: tab.isSystem,
                icon: tab.icon,
                totalCount: tab.count,
                subgroups: secs
            )
        }
    }

    private static func mergedSubgroupOrder(declared: [String], discovered: [String]) -> [String] {
        var out: [String] = []
        for s in declared where !out.contains(s) { out.append(s) }
        for s in discovered where !out.contains(s) { out.append(s) }
        return out
    }
}
