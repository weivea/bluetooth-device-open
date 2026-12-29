import BLEHIDOpenCore
import SwiftUI

/// Clean pure-BLE Host Detail page pushed from `DevicesView`.
/// Manages alias, graphical 5-OS device type picker, BLE connection/focus/sync actions,
/// Windows Keep-Alive helper guidance, and host removal.
struct HostDetailView: View {
    let hostID: UUID

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore
    @Environment(\.dismiss) private var dismiss

    @State private var showRenameAlert = false
    @State private var draftAlias = ""
    @State private var showRemoveConfirm = false
    @State private var windowsGuideMode: WindowsKeepAliveGuideMode?

    private var entry: UnifiedHostEntry? {
        controller.unifiedHosts.first(where: { $0.id == hostID })
    }

    private var displayName: String {
        hostAliases.displayName(
            for: hostID,
            fallbackName: entry?.fallbackName ?? controller.suggestedHostName(for: hostID)
        )
    }

    private var selectedDeviceType: HostDeviceType {
        controller.hostDeviceType(for: hostID) ?? .macOS
    }

    private var isBLEOnline: Bool {
        guard let state = entry?.state else { return false }
        return state == .active || state == .connectedStandby || state == .bleConnectedWaitingHID
    }

    private var isBLEFocused: Bool {
        controller.activeHost?.id == hostID
    }

    var body: some View {
        List {
            headerCardSection
            identityAndOSSection
            connectionActionsSection
            if selectedDeviceType == .windows {
                windowsKeepAliveSection
            }
            dangerZoneSection
        }
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(
            isPresented: Binding(
                get: { windowsGuideMode != nil },
                set: { if !$0 { windowsGuideMode = nil } }
            )
        ) {
            if let mode = windowsGuideMode {
                WindowsKeepAliveGuideSheet(mode: mode, hostDisplayName: displayName)
                    .environmentObject(controller)
            }
        }
        .alert("修改备注名称", isPresented: $showRenameAlert) {
            TextField("例如：MacBook Pro / Windows / iPad", text: $draftAlias)
            Button("保存") {
                hostAliases.setAlias(draftAlias, for: hostID)
                controller.inferHostDeviceTypeFromAliasIfUnset(draftAlias, for: hostID)
            }
            Button("清除备注", role: .destructive) {
                hostAliases.setAlias("", for: hostID)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("为这台设备设置易辨认的名称。")
        }
        .alert("从列表移除「\(displayName)」？", isPresented: $showRemoveConfirm) {
            Button("移除", role: .destructive) {
                HapticFeedback.medium()
                controller.removeKnownHost(hostID)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅从本应用历史列表移除；如需重新配对，建议也在目标设备与本机系统「设置 → 蓝牙」中忽略此设备。")
        }
    }

    // MARK: - 1. Hero Header Card

    private var headerCardSection: some View {
        let tone: Color = isBLEFocused ? .green : (isBLEOnline ? .blue : .secondary)
        return Section {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(tone.opacity(0.15))
                        .frame(width: 50, height: 50)
                    Image(systemName: selectedDeviceType.systemImage)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(tone)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(displayName)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        statusPill(isBLEFocused ? AppL10n.tr("当前控制中") : (isBLEOnline ? AppL10n.tr("蓝牙已连") : AppL10n.tr("蓝牙离线")), color: tone)
                        statusPill(selectedDeviceType.shortName, color: .secondary)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 2. Name & Graphical 5-OS Type Picker

    private var identityAndOSSection: some View {
        Section {
            Button {
                HapticFeedback.selection()
                draftAlias = hostAliases.alias(for: hostID) ?? entry?.fallbackName ?? ""
                showRenameAlert = true
            } label: {
                HStack {
                    Text("备注名称")
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(displayName)
                        .foregroundStyle(.secondary)
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("设备系统类型")
                        .font(.subheadline.weight(.medium))
                    Text("用于自动匹配 ⌘ / Ctrl 快捷键与多指手势")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5),
                    spacing: 6
                ) {
                    ForEach(HostDeviceType.allCases) { type in
                        let selected = (type == selectedDeviceType)
                        Button {
                            HapticFeedback.selection()
                            controller.setHostDeviceType(type, for: hostID)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: type.systemImage)
                                    .font(.system(size: 14, weight: .semibold))
                                Text(type.shortName)
                                    .font(.caption2.weight(selected ? .bold : .medium))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                            )
                            .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("名称与系统")
        }
    }

    // MARK: - 3. BLE Connection Actions

    private var connectionActionsSection: some View {
        Section {
            if isBLEOnline {
                if !isBLEFocused {
                    Button {
                        HapticFeedback.selection()
                        controller.focusHost(hostID)
                    } label: {
                        Label("设为当前控制设备", systemImage: "checkmark.circle.fill")
                    }
                } else {
                    Button {
                        HapticFeedback.medium()
                        controller.pauseAllHosts()
                    } label: {
                        Label("暂停控制这台设备", systemImage: "pause.circle")
                    }
                }

                Button {
                    HapticFeedback.light()
                    controller.refreshGATTCache()
                } label: {
                    Label("同步蓝牙 HID 服务缓存", systemImage: "arrow.triangle.2.circlepath")
                }
            } else {
                Button {
                    HapticFeedback.selection()
                    controller.connectNearbyDevice(hostID)
                } label: {
                    Label("发起前台回连", systemImage: "dot.radiowaves.left.and.right")
                }

                Button {
                    HapticFeedback.selection()
                    controller.startDiscoverableForNewHost()
                } label: {
                    Label("开启 60 秒重新配对广播", systemImage: "antenna.radiowaves.left.and.right")
                }
            }
        } header: {
            Text("蓝牙连接操作")
        } footer: {
            Text("开源版运行于纯前台 BLE HID 模式，切回前台会自动尝试向已配对主机回连。")
        }
    }

    // MARK: - 4. Windows BLE Keep-Alive Helper Guidance

    private var windowsKeepAliveSection: some View {
        Section {
            Button {
                HapticFeedback.selection()
                windowsGuideMode = isBLEOnline ? .recommended : .recovery
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "pc")
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Windows 蓝牙断连自动唤醒助手")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("配合开源 Windows 托盘程序自动恢复幽灵 HID 节点")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        } header: {
            Text("Windows 兼容助手")
        }
    }

    // MARK: - 5. Danger Zone

    private var dangerZoneSection: some View {
        Section {
            Button("从列表移除此设备", role: .destructive) {
                showRemoveConfirm = true
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func statusPill(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
    }
}
