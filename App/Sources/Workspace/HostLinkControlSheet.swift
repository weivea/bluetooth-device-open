import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

/// Pure-BLE visual host & connection control dashboard presented when tapping
/// the Workspace top bar host status pill (mirrors Pro's `HostLinkControlSheet` layout
/// with adaptive iPhone/iPad sizing and pinned non-clipping bottom quick actions).
struct HostLinkControlSheet: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let onOpenDevices: () -> Void
    let onOpenProShowcase: (ProUpgradeSlide) -> Void

    private var activeHost: ConnectedHost? {
        controller.activeHost
    }

    private var connectedHosts: [ConnectedHost] {
        controller.connectedHosts.filter(\.isSubscribedToHID)
    }

    private var currentHostDisplayName: String {
        if let active = activeHost {
            return hostAliases.displayName(
                for: active.id,
                fallbackName: controller.suggestedHostName(for: active.id)
            )
        }
        if let focusedID = controller.focusedHostID {
            return hostAliases.displayName(
                for: focusedID,
                fallbackName: controller.suggestedHostName(for: focusedID)
            )
        }
        return AppL10n.tr("未连接主机")
    }

    private var currentHostSystemImage: String {
        if let type = controller.activeHostDeviceType {
            return type.systemImage
        }
        return "dot.radiowaves.left.and.right"
    }

    private var statusColor: Color {
        if controller.hasActiveHost { return .green }
        if controller.focusedHostID != nil || !controller.connectedHosts.isEmpty { return .orange }
        return controller.bluetoothState == .poweredOn ? .blue : .red
    }

    private var heroSummarySubtitle: String {
        if controller.hasActiveHost {
            let profileTitle = controller.activeProfile.kind.displayName
            return AppL10n.tr("纯蓝牙 BLE HID 控制中 · %@", "\(profileTitle)")
        }
        if controller.focusedHostID != nil {
            return AppL10n.tr("目标主机暂离线，等待前台自动回连")
        }
        if controller.bluetoothState != .poweredOn {
            return AppL10n.tr("请先在系统设置中开启蓝牙并授予权限")
        }
        if controller.isDiscoverableForNewHost {
            return AppL10n.tr("正在对外广播 · 请在目标设备蓝牙列表配对")
        }
        return AppL10n.tr("请选择已配对设备，或前往「管理设备」添加新主机")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    heroTargetCard

                    if connectedHosts.count > 1 {
                        hostSwitcherStrip
                    }

                    bleLinkStatusCard

                    proCompanionPromoCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 14)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    bottomActionsRow
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
                .background(.bar)
            }
            .navigationTitle("蓝牙主机与连接")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents(horizontalSizeClass == .regular ? [.large] : [.fraction(0.72), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(24)
    }

    // MARK: - 1. Hero Current Target Host Card

    private var heroTargetCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(statusColor.opacity(0.15))
                    .frame(width: 46, height: 46)
                Image(systemName: currentHostSystemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(currentHostDisplayName)
                        .font(.headline)
                        .lineLimit(1)

                    if controller.hasActiveHost {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(statusColor)
                                .frame(width: 6, height: 6)
                            Text("控制中")
                                .font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(statusColor.opacity(0.14)))
                        .foregroundStyle(statusColor)
                    }
                }

                Text(heroSummarySubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(statusColor.opacity(controller.hasActiveHost ? 0.28 : 0.10), lineWidth: 1)
        )
    }

    // MARK: - 2. One-Tap BLE Host Switcher Strip

    private var hostSwitcherStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("切换控制主机")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("独占路由，切换自动释放卡键")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(connectedHosts) { host in
                        let isCurrent = (activeHost?.id == host.id)
                        let deviceType = controller.hostDeviceType(for: host.id)
                        let title = hostAliases.displayName(
                            for: host.id,
                            fallbackName: controller.suggestedHostName(for: host.id)
                        )
                        Button {
                            HapticFeedback.selection()
                            controller.focusHost(host.id)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: deviceType?.systemImage ?? "laptopcomputer")
                                    .font(.caption.weight(.semibold))
                                Text(title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(
                                        isCurrent
                                            ? Color.accentColor
                                            : Color(uiColor: .secondarySystemGroupedBackground)
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isCurrent ? Color.clear : Color.primary.opacity(0.10), lineWidth: 0.8)
                            )
                            .foregroundStyle(isCurrent ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 3. Pure-BLE Channel & Discovery Status Card

    private var bleLinkStatusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "wave.3.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)
                Text("纯蓝牙 HID 外设通道")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(controller.bluetoothState == .poweredOn ? AppL10n.tr("蓝牙已开启") : AppL10n.tr("蓝牙未就绪"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(controller.bluetoothState == .poweredOn ? .green : .red)
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("广播名称：\(controller.peripheral.effectiveAdvertisedName)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("无需电脑端软件 · 兼容 Mac / Windows / iPad / Android")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if !controller.hasActiveHost {
                    Button {
                        HapticFeedback.selection()
                        if controller.isDiscoverableForNewHost {
                            controller.stopDiscoverableForNewHost()
                        } else {
                            controller.startDiscoverableForNewHost()
                        }
                    } label: {
                        Text(controller.isDiscoverableForNewHost ? AppL10n.tr("停止广播") : AppL10n.tr("开始广播"))
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.9)
        )
    }

    // MARK: - 4. Subtle Pro Upgrade Discovery Card

    private var proCompanionPromoCard: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        return Button {
            HapticFeedback.selection()
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                onOpenProShowcase(.whiteboardAndOverlay)
            }
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(gold.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: "crown.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(gold)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("升级 BT 外设 Pro")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("解锁 120Hz USB/Wi-Fi 伴侣、全语种语音直输、灵感白板与无线耳麦")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(gold.opacity(0.28), lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 5. Pinned Bottom Quick Actions Bar

    private var bottomActionsRow: some View {
        HStack(spacing: 8) {
            Button {
                HapticFeedback.selection()
                dismiss()
                onOpenDevices()
            } label: {
                Label("管理设备", systemImage: "laptopcomputer.and.iphone")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            Button {
                HapticFeedback.light()
                controller.releaseAllInputs()
            } label: {
                Label("释放卡键", systemImage: "arrow.counterclockwise")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)

            if controller.hasActiveHost {
                Button {
                    HapticFeedback.medium()
                    controller.pauseAllHosts()
                } label: {
                    Label("暂停", systemImage: "pause.circle")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Color.red.opacity(0.12))
                        )
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
