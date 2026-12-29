import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

/// Streamlined 3-layer pure-BLE Devices hub ("我的设备") mirroring Pro's clean hierarchy:
/// 1. Live Hero Control Card (active host + whisper-quiet self broadcast name + pairing repair recovery)
/// 2. "我的设备" 2-line golden host cards pushing directly into `HostDetailView`
/// 3. Unified "+ 添加新设备" CTA opening `AddDeviceWizardSheet`
/// 4. Windows Keep-Alive Helper (when Windows host exists) + collapsible troubleshooting + refreshed Pro showcase
struct DevicesView: View {
    var embeddedInSheet: Bool = false
    var onOpenProShowcase: ((ProUpgradeSlide) -> Void)? = nil

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore

    @AppStorage(AppSettingsKey.deviceName) private var storedDeviceName = AppSettingsDefault.deviceName
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var draftDeviceName = ""
    @State private var showRenameSelfAlert = false
    @State private var showAddDeviceWizard = false
    @State private var showTroubleshooting = false
    @State private var localProSlide: ProUpgradeSlide?
    @State private var windowsGuideTarget: (mode: WindowsKeepAliveGuideMode, hostName: String?)?

    var body: some View {
        if embeddedInSheet {
            contentList
        } else {
            NavigationStack {
                contentList
                    .navigationTitle("我的设备")
            }
        }
    }

    private var contentList: some View {
        List {
            heroSection
            myDevicesSection
            addDeviceActionSection
            if shouldShowWindowsKeepAliveSection {
                windowsKeepAliveSection
            }
            proPromoSection
            troubleshootingSection
        }
        .onAppear {
            if draftDeviceName.isEmpty {
                draftDeviceName = storedDeviceName
            }
        }
        .onDisappear {
            if controller.monitor.isScanning {
                controller.monitor.stopScanning()
            }
        }
        .sheet(isPresented: $showAddDeviceWizard) {
            AddDeviceWizardSheet()
                .environmentObject(controller)
        }
        .sheet(item: $localProSlide) { slide in
            ProUpgradeShowcaseSheet(initialSlide: slide)
        }
        .sheet(
            isPresented: Binding(
                get: { windowsGuideTarget != nil },
                set: { if !$0 { windowsGuideTarget = nil } }
            )
        ) {
            if let target = windowsGuideTarget {
                WindowsKeepAliveGuideSheet(mode: target.mode, hostDisplayName: target.hostName)
                    .environmentObject(controller)
            }
        }
        .alert("修改本机蓝牙广播名", isPresented: $showRenameSelfAlert) {
            TextField("例如：My iPhone BT", text: $draftDeviceName)
            Button("保存") { applyDeviceName() }
            Button("取消", role: .cancel) { draftDeviceName = storedDeviceName }
        } message: {
            Text("其他设备在蓝牙配对列表中搜索到的本机名称。")
        }
    }

    // MARK: - Layer 1: Live Control Hero Card

    private var heroSection: some View {
        let tone = statusColor
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(tone.opacity(0.15))
                            .frame(width: 44, height: 44)
                        Image(systemName: currentHeroIcon)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(tone)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Circle()
                            .fill(tone)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 1.8))
                            .offset(x: 2, y: 2)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(heroHeadline)
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                            if controller.hasActiveHost {
                                pill(AppL10n.tr("控制中"), color: .green)
                            }
                        }

                        Text(heroDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    if controller.hasActiveHost {
                        Button("暂停", role: .destructive) {
                            HapticFeedback.medium()
                            controller.pauseAllHosts()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if controller.isDiscoverableForNewHost || controller.monitor.isScanning {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                // Whisper-quiet self broadcast identity strip
                HStack(spacing: 6) {
                    Image(systemName: "iphone.radiowaves.left.and.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(controller.isDiscoverableForNewHost ? .blue : .secondary)
                    Text("本机蓝牙：\(controller.peripheral.effectiveAdvertisedName)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("改名") {
                        HapticFeedback.selection()
                        draftDeviceName = storedDeviceName
                        showRenameSelfAlert = true
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)

                if let repairHostID = controller.pairingRepairPromptHostID {
                    pairingRepairRecoveryCard(for: repairHostID)
                } else if let error = controller.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func pairingRepairRecoveryCard(for hostID: UUID) -> some View {
        let hostName = hostAliases.displayName(
            for: hostID,
            fallbackName: controller.suggestedHostName(for: hostID)
        )
        let isMac = controller.hostDeviceType(for: hostID) == .macOS

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "key.slash.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.orange)
                Text("「\(hostName)」蓝牙配对缓存失效")
                    .font(.caption.weight(.bold))
                Spacer()
                Button {
                    HapticFeedback.selection()
                    controller.dismissPairingRepairPrompt()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Text(
                isMac
                    ? AppL10n.tr("1. 先在 Mac「系统设置 → 蓝牙」关闭再打开蓝牙；\n2. 若仍无法重连，请在 Mac 与本机蓝牙设置中各自「忽略此设备」后重新配对。")
                    : AppL10n.tr("请在「%@」与本机「系统设置 → 蓝牙」中各自「忽略/删除此设备」，再开启重新配对。", "\(hostName)")
            )
            .font(.caption2)
            .foregroundStyle(.secondary)

            Button {
                HapticFeedback.selection()
                controller.startDiscoverableForNewHost()
            } label: {
                Label("开启 60 秒重新配对", systemImage: "dot.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.9))
    }

    // MARK: - Layer 2: My Devices (2-Line Golden Host Cards)

    private var myDevicesSection: some View {
        let savedOrConnected = controller.unifiedHosts.filter { $0.state != .nearbyDiscovered }
        return Section {
            if savedOrConnected.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("尚无已配对设备")
                        .font(.subheadline.weight(.medium))
                    Text("点击下方「添加新设备」，30 秒即可将电脑、iPad 或安卓平板连上蓝牙。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(savedOrConnected) { entry in
                    NavigationLink {
                        HostDetailView(hostID: entry.id)
                    } label: {
                        goldenHostRow(entry)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if entry.state == .offlineKnown || entry.state == .offlineFocused {
                            Button(role: .destructive) {
                                controller.removeKnownHost(entry.id)
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        } header: {
            Text("我的设备")
        }
    }

    private func goldenHostRow(_ entry: UnifiedHostEntry) -> some View {
        let name = hostAliases.displayName(for: entry.id, fallbackName: entry.fallbackName ?? controller.suggestedHostName(for: entry.id))
        let deviceType = entry.deviceType ?? controller.hostDeviceType(for: entry.id) ?? .macOS
        let (badgeText, badgeColor) = hostStateBadge(entry.state)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(badgeColor.opacity(0.14))
                    .frame(width: 40, height: 40)
                Image(systemName: deviceType.systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(badgeColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    pill(badgeText, color: badgeColor)
                }
                Text("\(deviceType.shortName) · \(hostStateSubtitle(entry.state))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if entry.state == .connectedStandby {
                Button("切换") {
                    HapticFeedback.selection()
                    controller.focusHost(entry.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else if entry.state == .offlineFocused || entry.state == .offlineKnown {
                Button("回连") {
                    HapticFeedback.selection()
                    controller.connectNearbyDevice(entry.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Layer 3: Unified "+ Add New Device" CTA

    private var addDeviceActionSection: some View {
        Section {
            Button {
                HapticFeedback.selection()
                showAddDeviceWizard = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("添加新设备")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("标准蓝牙广播配对 · 同 Apple 账号直连 Mac / iPad")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 3)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Layer 4: Windows Keep-Alive Helper, Pro Promo & Troubleshooting

    private var shouldShowWindowsKeepAliveSection: Bool {
        if HostDeviceType.fromStoredRawValue(shortcutPlatformRaw) == .windows {
            return true
        }
        return controller.unifiedHosts.contains { $0.deviceType == .windows && $0.state != .nearbyDiscovered }
    }

    private func stuckWindowsEntry(in entries: [UnifiedHostEntry]) -> UnifiedHostEntry? {
        entries.first { entry in
            entry.deviceType == .windows && (
                entry.state == .offlineFocused
                    || entry.state == .bleConnectedWaitingHID
                    || entry.state == .offlineKnown
            )
        }
    }

    private var windowsKeepAliveSection: some View {
        let activeWin = controller.unifiedHosts.first { $0.deviceType == .windows && $0.state == .active }
        let stuckWin = stuckWindowsEntry(in: controller.unifiedHosts)
        let targetWin = stuckWin ?? activeWin
        let targetName = targetWin.map { hostAliases.displayName(for: $0.id, fallbackName: $0.fallbackName) }
        let isRecovery = (stuckWin != nil && activeWin == nil)

        return Section {
            Button {
                HapticFeedback.selection()
                windowsGuideTarget = (isRecovery ? .recovery : .recommended, targetName)
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: isRecovery ? "exclamationmark.triangle.fill" : "pc")
                        .font(.title3)
                        .foregroundStyle(isRecovery ? .orange : .blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isRecovery ? AppL10n.tr("Windows 蓝牙回连卡住？查看一键恢复") : AppL10n.tr("Windows 蓝牙自动唤醒助手（开源免费）"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("配合 Windows 托盘程序检测幽灵节点并秒级唤醒重连")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
        }
    }

    private var proPromoSection: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        return Section {
            Button {
                HapticFeedback.selection()
                if let onOpenProShowcase {
                    onOpenProShowcase(.whiteboardAndOverlay)
                } else {
                    localProSlide = .whiteboardAndOverlay
                }
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(gold.opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(gold)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("想解锁 Mac / Windows 伴侣高速通道？")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("升级 BT 外设 Pro：120Hz 触控、全语种语音直输、灵感白板与无线耳麦")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
        }
    }

    private var troubleshootingSection: some View {
        Section {
            PairingTroubleshootingDisclosureCard(isExpanded: $showTroubleshooting)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }
    }

    // MARK: - Helpers

    private var currentHeroIcon: String {
        if let active = controller.activeHost, let dt = controller.hostDeviceType(for: active.id) {
            return dt.systemImage
        }
        return "dot.radiowaves.left.and.right"
    }

    private var statusColor: Color {
        if controller.bluetoothState != .poweredOn { return .red }
        if controller.hasActiveHost { return .green }
        if controller.focusedHostID != nil || !controller.connectedHosts.isEmpty { return .orange }
        if controller.isDiscoverableForNewHost || controller.monitor.isScanning { return .blue }
        return .gray
    }

    private var heroHeadline: String {
        switch controller.bluetoothState {
        case .poweredOff: return AppL10n.tr("手机蓝牙未开启")
        case .unauthorized: return AppL10n.tr("未授予蓝牙权限")
        default: break
        }
        if let active = controller.activeHost {
            return hostAliases.displayName(for: active.id, fallbackName: controller.suggestedHostName(for: active.id))
        }
        if let focusedID = controller.focusedHostID {
            return AppL10n.tr("等待回连：%@", "\(hostAliases.displayName(for: focusedID, fallbackName: controller.suggestedHostName(for: focusedID)))")
        }
        if !controller.connectedHosts.isEmpty {
            return AppL10n.tr("已暂停（%@ 台设备已连）", "\(controller.connectedHosts.count)")
        }
        return controller.isDiscoverableForNewHost ? AppL10n.tr("等待新设备配对（60s）") : AppL10n.tr("未连接蓝牙主机")
    }

    private var heroDetail: String {
        if controller.hasActiveHost {
            let count = controller.connectedHosts.filter(\.isSubscribedToHID).count
            let osName = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw).shortName
            return count > 1 ? AppL10n.tr("%@ 模式 · 共 %@ 台已连 · 仅控制当前设备", "\(osName)", "\(count)") : AppL10n.tr("%@ 模式 · 纯蓝牙 HID 已就绪", "\(osName)")
        }
        if controller.isDiscoverableForNewHost {
            return AppL10n.tr("请在目标电脑蓝牙列表中搜索「%@」", "\(controller.peripheral.effectiveAdvertisedName)")
        }
        return AppL10n.tr("点击「添加新设备」配对 Mac / Windows / iPad / Android")
    }

    private func hostStateBadge(_ state: UnifiedHostState) -> (String, Color) {
        switch state {
        case .active: return ("控制中", .green)
        case .connectedStandby: return (AppL10n.tr("已连接"), .blue)
        case .connecting: return (AppL10n.tr("连接中"), .blue)
        case .bleConnectedWaitingHID: return (AppL10n.tr("等待键鼠服务"), .orange)
        case .offlineFocused: return (AppL10n.tr("等待回连"), .orange)
        case .offlineKnown: return (AppL10n.tr("离线"), .secondary)
        case .nearbyDiscovered: return (AppL10n.tr("附近发现"), .indigo)
        }
    }

    private func hostStateSubtitle(_ state: UnifiedHostState) -> String {
        switch state {
        case .active: return AppL10n.tr("当前独占接收键鼠输入")
        case .connectedStandby: return AppL10n.tr("后台保持连接，点「切换」接管")
        case .connecting: return AppL10n.tr("正在建立 BLE 连接…")
        case .bleConnectedWaitingHID: return AppL10n.tr("已连蓝牙但未订阅 HID，点入同步或重配")
        case .offlineFocused: return AppL10n.tr("目标暂时离线，未自动跳切")
        case .offlineKnown: return AppL10n.tr("已记住配对，靠近或点「回连」")
        case .nearbyDiscovered: return AppL10n.tr("同账号附近可直连设备")
        }
    }

    private func applyDeviceName() {
        let trimmed = draftDeviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        storedDeviceName = trimmed
        draftDeviceName = trimmed
        controller.updateDeviceName(trimmed)
        HapticFeedback.selection()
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
}
