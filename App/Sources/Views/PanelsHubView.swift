import BLEHIDOpenCore
import SwiftUI

/// Pure-BLE two-level Panels Hub ("面板") mirroring Pro's clean data-driven layout:
/// - Active panel Hero card + quick Edit & Create Custom Panel CTA
/// - Dynamic two-level group tabs (`全部` with top `已置顶` region, `系统自带` 3 subgroups, `自定义` + custom groups)
/// - Cross-OS shared custom panels with optional `适用系统` exclusivity badge (`Mac 专用` / `Windows 专用` etc.)
/// - Zero Companion / Agent Panel API clutter (clean Pro discovery footer only).
struct PanelsHubView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var panelStore: ModularPanelStore

    let activePresetID: String
    let onSelectPreset: (String) -> Void
    let onCreateCustomPanel: () -> Void
    let onEditActivePanel: () -> Void
    let onOpenProShowcase: (ProUpgradeSlide) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var selectedGroup: String?
    @State private var collapsedAllViewGroups: Set<String> = []
    @State private var pendingRenamePreset: ModularPanelPreset?
    @State private var renameDraft = ""
    @State private var pendingDeletePreset: ModularPanelPreset?
    @State private var pendingMovePreset: ModularPanelPreset?
    @State private var showCreateGroupAlert = false
    @State private var newGroupNameDraft = ""
    @State private var pendingAddSubgroupToGroup: String?
    @State private var newSubgroupNameDraft = ""
    @State private var pendingRenameGroup: String?
    @State private var renameGroupDraft = ""
    @State private var pendingDeleteGroup: String?
    @State private var pendingRenameSubgroup: SubgroupTarget?
    @State private var renameSubgroupDraft = ""
    @State private var pendingDeleteSubgroup: SubgroupTarget?
    @State private var createInGroupContext: CreateInGroupContext?
    @State private var showResetAllBuiltInAlert = false
    @State private var didResetNotice = false

    private struct SubgroupTarget: Identifiable {
        let id = UUID()
        let groupName: String
        let subgroupName: String
    }

    private struct CreateInGroupContext: Identifiable {
        let id = UUID()
        let groupName: String
        let subgroupName: String?
    }

    private var deviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var allPresets: [ModularPanelPreset] {
        _ = panelStore.version
        return panelStore.presets(for: deviceType)
    }

    private var activePreset: ModularPanelPreset {
        allPresets.first(where: { $0.id == activePresetID })
            ?? panelStore.preset(id: activePresetID, for: deviceType)
    }

    private var topGroupTabs: [ModularPanelCatalog.TopGroupTab] {
        ModularPanelCatalog.topGroups(
            from: allPresets,
            customGroups: panelStore.customGroups,
            includeDefaultCustomWhenEmpty: !panelStore.isDefaultCustomGroupHidden
        )
    }

    private var pinnedPresets: [ModularPanelPreset] {
        ModularPanelCatalog.pinnedPresets(from: allPresets)
    }

    private var allViewBlocks: [ModularPanelCatalog.AllViewGroupBlock] {
        ModularPanelCatalog.allViewBlocks(from: allPresets, customGroups: panelStore.customGroups)
    }

    private var isRegularWide: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                activePanelHeroCard
                primaryCreatePanelCTA
                dynamicGroupBar

                if let selectedGroup {
                    singleGroupContent(groupName: selectedGroup)
                } else {
                    allGroupsOverviewContent
                }

                proThemedPanelsPromoCard
                maintenanceFooterCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .onChange(of: topGroupTabs.map(\.name)) { _, names in
            if let selectedGroup, !names.contains(selectedGroup) {
                self.selectedGroup = nil
            }
        }
        .sheet(item: $pendingMovePreset) { preset in
            MovePanelGroupSheet(
                preset: preset,
                availableGroups: panelStore.customGroups,
                onMove: { targetGroup, targetSubgroup in
                    panelStore.movePreset(
                        id: preset.id,
                        toGroup: targetGroup,
                        subgroup: targetSubgroup,
                        for: deviceType
                    )
                }
            )
        }
        .sheet(item: $createInGroupContext) { ctx in
            CreateCustomPanelSheet(
                currentPreset: activePreset,
                canvasSize: .zero,
                defaultOrientation: .portrait,
                availableGroups: panelStore.customGroups,
                initialGroup: ctx.groupName,
                initialSubgroup: ctx.subgroupName
            ) { name, orientation, gridDimensions, duplicateCurrent, groupName, subgroupName, compatibleDeviceTypes in
                let created = panelStore.createCustomPreset(
                    name: name,
                    duplicating: duplicateCurrent ? activePreset.id : nil,
                    orientation: orientation,
                    gridDimensions: gridDimensions,
                    group: groupName,
                    subgroup: subgroupName,
                    compatibleDeviceTypes: compatibleDeviceTypes,
                    for: deviceType
                )
                onSelectPreset(created.id)
            }
        }
        .alert("新建一级分组", isPresented: $showCreateGroupAlert) {
            TextField("例如：剪辑工作台、办公效率", text: $newGroupNameDraft)
            Button("创建") {
                if panelStore.createGroup(name: newGroupNameDraft) {
                    let clean = newGroupNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty { selectedGroup = clean }
                }
                newGroupNameDraft = ""
            }
            Button("取消", role: .cancel) { newGroupNameDraft = "" }
        } message: {
            Text("可用于按用途归类自定义面板，分组内支持再细分二级小组。")
        }
        .alert(
            "新建二级小组",
            isPresented: Binding(
                get: { pendingAddSubgroupToGroup != nil },
                set: { if !$0 { pendingAddSubgroupToGroup = nil } }
            )
        ) {
            TextField("例如：常用键鼠、剪辑快捷键", text: $newSubgroupNameDraft)
            Button("添加") {
                if let g = pendingAddSubgroupToGroup {
                    _ = panelStore.addSubgroup(newSubgroupNameDraft, toGroup: g)
                }
                newSubgroupNameDraft = ""
                pendingAddSubgroupToGroup = nil
            }
            Button("取消", role: .cancel) {
                newSubgroupNameDraft = ""
                pendingAddSubgroupToGroup = nil
            }
        }
        .alert(
            "重命名分组",
            isPresented: Binding(
                get: { pendingRenameGroup != nil },
                set: { if !$0 { pendingRenameGroup = nil } }
            )
        ) {
            TextField("新分组名", text: $renameGroupDraft)
            Button("保存") {
                if let old = pendingRenameGroup, panelStore.renameGroup(from: old, to: renameGroupDraft) {
                    if selectedGroup == old {
                        selectedGroup = renameGroupDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                pendingRenameGroup = nil
            }
            Button("取消", role: .cancel) { pendingRenameGroup = nil }
        }
        .alert(
            "删除分组「\(pendingDeleteGroup ?? "")」？",
            isPresented: Binding(
                get: { pendingDeleteGroup != nil },
                set: { if !$0 { pendingDeleteGroup = nil } }
            )
        ) {
            Button("仅删分组（保留面板）") {
                if let g = pendingDeleteGroup {
                    _ = panelStore.deleteGroup(name: g, deletePanels: false)
                    if selectedGroup == g { selectedGroup = nil }
                }
                pendingDeleteGroup = nil
            }
            Button("连同面板一起删除", role: .destructive) {
                if let g = pendingDeleteGroup {
                    _ = panelStore.deleteGroup(name: g, deletePanels: true)
                    if selectedGroup == g { selectedGroup = nil }
                }
                pendingDeleteGroup = nil
            }
            Button("取消", role: .cancel) { pendingDeleteGroup = nil }
        }
        .alert(
            "重命名二级小组",
            isPresented: Binding(
                get: { pendingRenameSubgroup != nil },
                set: { if !$0 { pendingRenameSubgroup = nil } }
            )
        ) {
            TextField("新小组名", text: $renameSubgroupDraft)
            Button("保存") {
                if let target = pendingRenameSubgroup {
                    _ = panelStore.renameSubgroup(from: target.subgroupName, to: renameSubgroupDraft, inGroup: target.groupName)
                }
                pendingRenameSubgroup = nil
            }
            Button("取消", role: .cancel) { pendingRenameSubgroup = nil }
        }
        .alert(
            "删除小组「\(pendingDeleteSubgroup?.subgroupName ?? "")」？",
            isPresented: Binding(
                get: { pendingDeleteSubgroup != nil },
                set: { if !$0 { pendingDeleteSubgroup = nil } }
            )
        ) {
            Button("仅删小组（保留面板）") {
                if let target = pendingDeleteSubgroup {
                    _ = panelStore.deleteSubgroup(target.subgroupName, inGroup: target.groupName, deletePanels: false)
                }
                pendingDeleteSubgroup = nil
            }
            Button("连同面板删除", role: .destructive) {
                if let target = pendingDeleteSubgroup {
                    _ = panelStore.deleteSubgroup(target.subgroupName, inGroup: target.groupName, deletePanels: true)
                }
                pendingDeleteSubgroup = nil
            }
            Button("取消", role: .cancel) { pendingDeleteSubgroup = nil }
        }
        .alert(
            "重命名面板",
            isPresented: Binding(
                get: { pendingRenamePreset != nil },
                set: { if !$0 { pendingRenamePreset = nil } }
            )
        ) {
            TextField("新名称", text: $renameDraft)
            Button("保存") {
                if let preset = pendingRenamePreset {
                    panelStore.renamePreset(id: preset.id, to: renameDraft, for: deviceType)
                }
                pendingRenamePreset = nil
            }
            Button("取消", role: .cancel) { pendingRenamePreset = nil }
        }
        .alert(
            "删除自定义面板「\(pendingDeletePreset?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingDeletePreset != nil },
                set: { if !$0 { pendingDeletePreset = nil } }
            )
        ) {
            Button("删除", role: .destructive) {
                if let preset = pendingDeletePreset {
                    HapticFeedback.medium()
                    panelStore.deleteCustomPreset(id: preset.id, for: deviceType)
                    if preset.id == activePresetID {
                        onSelectPreset(ModularPanelPreset.comboBuiltInID)
                    }
                }
                pendingDeletePreset = nil
            }
            Button("取消", role: .cancel) { pendingDeletePreset = nil }
        }
        .alert("恢复全部内置默认面板？", isPresented: $showResetAllBuiltInAlert) {
            Button("恢复默认", role: .destructive) {
                HapticFeedback.medium()
                panelStore.resetAllBuiltInPresets()
                didResetNotice = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { didResetNotice = false }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅重置系统内置面板为出厂默认布局，你创建的自定义面板全部安全保留。")
        }
    }

    // MARK: - 1. Active Panel Hero Card

    private var activePanelHeroCard: some View {
        let accent = accentColor(for: activePreset)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .frame(width: 46, height: 46)
                    Image(systemName: activePreset.systemImage)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("当前控制面")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        pill(activePreset.resolvedSubgroup ?? activePreset.resolvedGroup, color: accent)
                    }
                    Text(activePreset.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(activePreset.effectiveOrientationLock.title) · \(activePreset.gridColumns)×\(activePreset.gridRows) 网格 · \(activePreset.widgets.count) 个组件")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                Button {
                    HapticFeedback.selection()
                    onEditActivePanel()
                } label: {
                    Label("编辑当前布局", systemImage: "slider.horizontal.2.square.on.square")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(accent))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                if activePreset.isBuiltIn && panelStore.isBuiltInPresetModified(id: activePreset.id, for: deviceType) {
                    Button {
                        HapticFeedback.medium()
                        panelStore.resetBuiltInPreset(id: activePreset.id, for: deviceType)
                    } label: {
                        Label("还原", systemImage: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.orange.opacity(0.14)))
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(accent.opacity(0.24), lineWidth: 1)
        )
    }

    // MARK: - 2. Create Custom Panel CTA

    private var primaryCreatePanelCTA: some View {
        Button {
            HapticFeedback.selection()
            if let group = selectedGroup, group != ModularPanelPreset.systemBuiltInGroup {
                createInGroupContext = CreateInGroupContext(groupName: group, subgroupName: nil)
            } else {
                onCreateCustomPanel()
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text("新建自定义面板")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("自定义面板跨 Mac / Windows / iPad 通用，快捷键自动适配")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.blue.opacity(0.22), lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. Two-Level Dynamic Group Bar

    private var dynamicGroupBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                groupChip(title: AppL10n.tr("全部"), count: allPresets.count, isSelected: selectedGroup == nil, accent: .blue) {
                    selectedGroup = nil
                }

                ForEach(topGroupTabs) { tab in
                    groupChip(
                        title: tab.name,
                        count: tab.count,
                        isSelected: selectedGroup == tab.name,
                        accent: tab.isSystem ? .blue : .purple
                    ) {
                        selectedGroup = tab.name
                    }
                    .contextMenu {
                        if !tab.isSystem {
                            Button {
                                renameGroupDraft = tab.name
                                pendingRenameGroup = tab.name
                            } label: {
                                Label("重命名分组", systemImage: "pencil")
                            }
                            Button {
                                newSubgroupNameDraft = ""
                                pendingAddSubgroupToGroup = tab.name
                            } label: {
                                Label("新建二级小组", systemImage: "folder.badge.plus")
                            }
                            Divider()
                            Button(role: .destructive) {
                                pendingDeleteGroup = tab.name
                            } label: {
                                Label("删除分组", systemImage: "trash")
                            }
                        }
                    }
                }

                Button {
                    HapticFeedback.selection()
                    newGroupNameDraft = ""
                    showCreateGroupAlert = true
                } label: {
                    Label("新建分组", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground)))
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func groupChip(title: String, count: Int, isSelected: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button {
            HapticFeedback.selection()
            action()
        } label: {
            HStack(spacing: 4) {
                Text(ModularPanelCatalog.localizedGroupName(title))
                    .font(.caption.weight(.semibold))
                Text("\(count)")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .opacity(isSelected ? 0.9 : 0.65)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(isSelected ? accent : Color(uiColor: .secondarySystemGroupedBackground)))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Color.primary.opacity(0.08), lineWidth: 0.8))
            .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. All Overview & Single Group Content

    private var allGroupsOverviewContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !pinnedPresets.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "pin.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("已置顶")
                            .font(.subheadline.weight(.bold))
                        Text("\(pinnedPresets.count)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    presetCollection(pinnedPresets, showGroupTag: true)
                }
            }

            ForEach(allViewBlocks) { block in
                let isCollapsed = collapsedAllViewGroups.contains(block.groupName)
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Button {
                            HapticFeedback.light()
                            withAnimation(.easeInOut(duration: 0.18)) {
                                if isCollapsed {
                                    collapsedAllViewGroups.remove(block.groupName)
                                } else {
                                    collapsedAllViewGroups.insert(block.groupName)
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Text(ModularPanelCatalog.localizedGroupName(block.groupName))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                Text("\(block.totalCount)")
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        if !block.isSystem {
                            groupManagementMenu(groupName: block.groupName)
                        }
                    }

                    if !isCollapsed {
                        ForEach(block.subgroups) { sub in
                            VStack(alignment: .leading, spacing: 7) {
                                if let title = sub.title {
                                    HStack {
                                        Text(title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        if !block.isSystem {
                                            subgroupManagementMenu(groupName: block.groupName, subgroupName: title)
                                        }
                                    }
                                    .padding(.leading, 2)
                                }
                                presetCollection(sub.presets, showGroupTag: false)
                            }
                        }
                    }
                }
            }
        }
    }

    private func singleGroupContent(groupName: String) -> some View {
        let isSystem = (groupName == ModularPanelPreset.systemBuiltInGroup)
        let sections = ModularPanelCatalog.sections(
            inGroup: groupName,
            from: allPresets,
            customGroups: panelStore.customGroups,
            includeEmptyDeclaredSubgroups: !isSystem
        )

        return VStack(alignment: .leading, spacing: 14) {
            if !isSystem {
                HStack {
                    Text(ModularPanelCatalog.localizedGroupName(groupName))
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    groupManagementMenu(groupName: groupName)
                }
            }

            if sections.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.grid.2x2")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("「\(groupName)」中还没有自定义面板")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Button("在此分组新建面板") {
                        createInGroupContext = CreateInGroupContext(groupName: groupName, subgroupName: nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                ForEach(sections) { sub in
                    VStack(alignment: .leading, spacing: 7) {
                        if let title = sub.title {
                            HStack {
                                Text(title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if !isSystem {
                                    subgroupManagementMenu(groupName: groupName, subgroupName: title)
                                }
                            }
                        }
                        if sub.presets.isEmpty {
                            Text("此小组暂无面板")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 6)
                        } else {
                            presetCollection(sub.presets, showGroupTag: false)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func presetCollection(_ presets: [ModularPanelPreset], showGroupTag: Bool) -> some View {
        if isRegularWide {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(presets) { preset in
                    widePanelGridTile(preset, showGroupTag: showGroupTag)
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(presets) { preset in
                    panelCard(preset, showGroupTag: showGroupTag)
                }
            }
        }
    }

    // MARK: - 5. Individual Panel Cards (iPad Tile & iPhone Row)

    private func compatibilityBadge(_ preset: ModularPanelPreset) -> some View {
        Group {
            if let title = preset.compatibilityBadgeTitle {
                let matchesHost = preset.isCompatible(with: deviceType)
                let color: Color = matchesHost ? .cyan : .orange
                HStack(spacing: 3) {
                    if let icon = preset.compatibilityBadgeIcon {
                        Image(systemName: icon)
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    Text(title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(color.opacity(0.15)))
                .foregroundStyle(color)
            }
        }
    }

    private func widePanelGridTile(_ preset: ModularPanelPreset, showGroupTag: Bool) -> some View {
        let isActive = (preset.id == activePresetID)
        let matchesHost = preset.isCompatible(with: deviceType)
        let accent = accentColor(for: preset)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(accent.opacity(isActive ? 0.20 : 0.13))
                        .frame(width: 38, height: 38)
                    Image(systemName: preset.systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .opacity(matchesHost ? 1.0 : 0.72)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if preset.pinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.orange)
                        }
                        Text(preset.localizedName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text("\(preset.effectiveOrientationLock.title) \(preset.gridColumns)×\(preset.gridRows)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)
                panelActionsMenu(preset, isActive: isActive)
            }

            HStack(spacing: 6) {
                if preset.compatibilityBadgeTitle != nil {
                    compatibilityBadge(preset)
                } else if showGroupTag {
                    let loc = preset.resolvedSubgroup.map { "\(preset.resolvedGroup) · \($0)" } ?? preset.resolvedGroup
                    pill(loc, color: preset.isBuiltIn ? .blue : .purple)
                }

                Spacer(minLength: 4)

                if isActive {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                        Text("使用中")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(accent)
                } else {
                    Button("启用") {
                        HapticFeedback.selection()
                        onSelectPreset(preset.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(isActive ? accent.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: isActive ? 1.2 : 0.8)
        )
    }

    private func panelCard(_ preset: ModularPanelPreset, showGroupTag: Bool) -> some View {
        let isActive = (preset.id == activePresetID)
        let matchesHost = preset.isCompatible(with: deviceType)
        let accent = accentColor(for: preset)

        return HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(accent.opacity(isActive ? 0.20 : 0.13))
                    .frame(width: 40, height: 40)
                Image(systemName: preset.systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .opacity(matchesHost ? 1.0 : 0.72)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if preset.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.orange)
                    }
                    Text(preset.localizedName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if preset.compatibilityBadgeTitle != nil {
                        compatibilityBadge(preset)
                    }
                }

                if showGroupTag {
                    let loc = preset.resolvedSubgroup.map { "\(preset.resolvedGroup) · \($0)" } ?? preset.resolvedGroup
                    Text(loc)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(preset.isBuiltIn ? .blue : .purple)
                        .lineLimit(1)
                } else {
                    Text("\(preset.effectiveOrientationLock.title) \(preset.gridColumns)×\(preset.gridRows)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            if isActive {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(accent)
            } else {
                Button("启用") {
                    HapticFeedback.selection()
                    onSelectPreset(preset.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            panelActionsMenu(preset, isActive: isActive)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(isActive ? accent.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: isActive ? 1.2 : 0.8)
        )
    }

    private func panelActionsMenu(_ preset: ModularPanelPreset, isActive: Bool) -> some View {
        Menu {
            if !isActive {
                Button {
                    HapticFeedback.selection()
                    onSelectPreset(preset.id)
                } label: {
                    Label("切换到此面板", systemImage: "checkmark.circle")
                }
            } else {
                Button {
                    HapticFeedback.selection()
                    onEditActivePanel()
                } label: {
                    Label("编辑当前面板布局", systemImage: "slider.horizontal.2.square.on.square")
                }
            }

            Button {
                HapticFeedback.selection()
                panelStore.setPinned(!preset.pinned, forPresetID: preset.id, for: deviceType)
            } label: {
                Label(preset.pinned ? AppL10n.tr("取消置顶") : AppL10n.tr("置顶此面板"), systemImage: preset.pinned ? "pin.slash" : "pin.fill")
            }

            Button {
                HapticFeedback.selection()
                let targetGroup = preset.isBuiltIn ? ModularPanelPreset.defaultCustomGroup : preset.resolvedGroup
                let targetSub = preset.isBuiltIn ? nil : preset.resolvedSubgroup
                let copy = panelStore.createCustomPreset(
                    name: AppL10n.tr("%@ 副本", "\(preset.name)"),
                    duplicating: preset.id,
                    orientation: preset.effectiveOrientationLock,
                    group: targetGroup,
                    subgroup: targetSub,
                    for: deviceType
                )
                onSelectPreset(copy.id)
            } label: {
                Label("复制为新自定义面板", systemImage: "plus.square.on.square")
            }

            if !preset.isBuiltIn {
                Menu {
                    compatibilityMenuButton(AppL10n.tr("全平台通用（默认）"), icon: "globe", isSelected: preset.isUniversalCompatibility, presetID: preset.id, types: nil)
                    Divider()
                    compatibilityMenuButton(AppL10n.tr("Mac 专用"), icon: "laptopcomputer", isSelected: preset.resolvedCompatibleDeviceTypes == [.macOS], presetID: preset.id, types: [.macOS])
                    compatibilityMenuButton(AppL10n.tr("Windows 专用"), icon: "pc", isSelected: preset.resolvedCompatibleDeviceTypes == [.windows], presetID: preset.id, types: [.windows])
                    compatibilityMenuButton(AppL10n.tr("iPad 专用"), icon: "ipad", isSelected: preset.resolvedCompatibleDeviceTypes == [.iPadOS], presetID: preset.id, types: [.iPadOS])
                    compatibilityMenuButton(AppL10n.tr("Android 专用"), icon: "tablet.landscape", isSelected: Set(preset.resolvedCompatibleDeviceTypes ?? []) == Set([.androidTablet, .androidTV]), presetID: preset.id, types: [.androidTablet, .androidTV])
                } label: {
                    Label("适用系统：\(preset.compatibilityBadgeTitle ?? "全平台通用")", systemImage: preset.compatibilityBadgeIcon ?? "globe")
                }

                Button {
                    pendingMovePreset = preset
                } label: {
                    Label("移动到分组…", systemImage: "folder")
                }

                Button {
                    renameDraft = preset.name
                    pendingRenamePreset = preset
                } label: {
                    Label("重命名", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    pendingDeletePreset = preset
                } label: {
                    Label("删除自定义面板", systemImage: "trash")
                }
            } else if panelStore.isBuiltInPresetModified(id: preset.id, for: deviceType) {
                Divider()
                Button(role: .destructive) {
                    HapticFeedback.medium()
                    panelStore.resetBuiltInPreset(id: preset.id, for: deviceType)
                } label: {
                    Label("还原此模板默认布局", systemImage: "arrow.counterclockwise")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
        }
    }

    private func compatibilityMenuButton(
        _ title: String,
        icon: String,
        isSelected: Bool,
        presetID: String,
        types: [HostDeviceType]?
    ) -> some View {
        Button {
            HapticFeedback.selection()
            panelStore.setCompatibleDeviceTypes(types, forPresetID: presetID, for: deviceType)
        } label: {
            Label(title, systemImage: isSelected ? "checkmark" : icon)
        }
    }

    private func groupManagementMenu(groupName: String) -> some View {
        Menu {
            Button {
                createInGroupContext = CreateInGroupContext(groupName: groupName, subgroupName: nil)
            } label: {
                Label("在此分组新建面板", systemImage: "plus.rectangle.on.rectangle")
            }
            Button {
                newSubgroupNameDraft = ""
                pendingAddSubgroupToGroup = groupName
            } label: {
                Label("新建二级小组", systemImage: "folder.badge.plus")
            }
            Button {
                renameGroupDraft = groupName
                pendingRenameGroup = groupName
            } label: {
                Label("重命名分组", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive) {
                pendingDeleteGroup = groupName
            } label: {
                Label("删除分组", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func subgroupManagementMenu(groupName: String, subgroupName: String) -> some View {
        Menu {
            Button {
                createInGroupContext = CreateInGroupContext(groupName: groupName, subgroupName: subgroupName)
            } label: {
                Label("在此小组新建面板", systemImage: "plus")
            }
            Button {
                renameSubgroupDraft = subgroupName
                pendingRenameSubgroup = SubgroupTarget(groupName: groupName, subgroupName: subgroupName)
            } label: {
                Label("重命名小组", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive) {
                pendingDeleteSubgroup = SubgroupTarget(groupName: groupName, subgroupName: subgroupName)
            } label: {
                Label("删除小组", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 6. Pro AI Panels Discovery & Maintenance Footer

    private var proThemedPanelsPromoCard: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        return Button {
            HapticFeedback.selection()
            onOpenProShowcase(.agentCustomPanels)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(gold.opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(gold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("想要 AI Agent 定制 IP 主题壁纸面板 & 应用自动切换？")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("BT 外设 Pro 支持本地 Agent 面板网关、微质感换肤与随前台软件瞬切")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(gold.opacity(0.26), lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
    }

    private var maintenanceFooterCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("内置模板维护")
                    .font(.caption.weight(.semibold))
                Text("自定义面板跨系统独立保存，不受默认模板重置影响。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if didResetNotice {
                Text("已还原")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                Button("恢复默认模板", role: .destructive) {
                    HapticFeedback.light()
                    showResetAllBuiltInAlert = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    private func pill(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
            .lineLimit(1)
    }

    private func accentColor(for preset: ModularPanelPreset) -> Color {
        if preset.fullScreenGamepadConsole != nil { return .green }
        if preset.requiresAirMouseSensor { return .cyan }
        if preset.id == ModularPanelPreset.creativeDialBuiltInID { return .mint }
        if preset.id == ModularPanelPreset.mediaPresenterBuiltInID { return .orange }
        return preset.isBuiltIn ? .blue : .purple
    }
}

private struct MovePanelGroupSheet: View {
    let preset: ModularPanelPreset
    let availableGroups: [ModularPanelGroup]
    let onMove: (String, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedGroup: String
    @State private var customGroupDraft = ""
    @State private var subgroupDraft: String

    private static let createNewTag = "__new__"

    init(preset: ModularPanelPreset, availableGroups: [ModularPanelGroup], onMove: @escaping (String, String?) -> Void) {
        self.preset = preset
        self.availableGroups = availableGroups
        self.onMove = onMove
        _selectedGroup = State(initialValue: preset.resolvedGroup)
        _subgroupDraft = State(initialValue: preset.resolvedSubgroup ?? "")
    }

    private var groupOptions: [String] {
        var list = [ModularPanelPreset.defaultCustomGroup]
        for g in availableGroups where !list.contains(g.name) {
            list.append(g.name)
        }
        if selectedGroup != Self.createNewTag && !list.contains(selectedGroup) {
            list.append(selectedGroup)
        }
        return list
    }

    private var existingSubgroups: [String] {
        availableGroups.first(where: { $0.name == selectedGroup })?.subgroups ?? []
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("目标分组") {
                    Picker("一级分组", selection: $selectedGroup) {
                        ForEach(groupOptions, id: \.self) { g in
                            Text(g).tag(g)
                        }
                        Text("＋ 新建分组…").tag(Self.createNewTag)
                    }
                    if selectedGroup == Self.createNewTag {
                        TextField("输入新分组名称", text: $customGroupDraft)
                    }
                    TextField("二级小组（可选）", text: $subgroupDraft)
                    if !existingSubgroups.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(existingSubgroups, id: \.self) { sub in
                                    Button(sub) {
                                        subgroupDraft = sub
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(subgroupDraft == sub ? Color.purple.opacity(0.22) : Color(uiColor: .tertiarySystemFill)))
                                    .foregroundStyle(subgroupDraft == sub ? .purple : .primary)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("移动「\(preset.localizedName)」")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let finalGroup = selectedGroup == Self.createNewTag
                            ? (customGroupDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ModularPanelPreset.defaultCustomGroup : customGroupDraft)
                            : selectedGroup
                        let finalSub = subgroupDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        onMove(finalGroup, finalSub.isEmpty ? nil : finalSub)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
