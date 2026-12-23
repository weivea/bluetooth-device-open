import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

struct DevicesView: View {
    var embeddedInSheet: Bool = false

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore
    @AppStorage(AppSettingsKey.deviceName) private var storedDeviceName = AppSettingsDefault.deviceName
    @AppStorage(AppSettingsKey.autoAdvertise) private var autoReconnectOnLaunch = AppSettingsDefault.autoAdvertise
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var draftDeviceName = ""
    @State private var renamingHostID: UUID?
    @State private var draftHostAlias = ""
    @State private var showAdvancedOptions = false
    @State private var showPairingGuide = false
    @State private var showRenameSelfAlert = false
    @State private var showProShowcase = false
    @State private var windowsGuideTarget: (mode: WindowsKeepAliveGuideMode, hostName: String?)?

    var body: some View {
        if embeddedInSheet {
            contentList
        } else {
            NavigationStack {
                contentList
                    .navigationTitle("蓝牙连接")
            }
        }
    }

    private var contentList: some View {
        List {
            connectionHeroSection
            hostsSection
            if shouldShowWindowsKeepAliveSection {
                windowsKeepAliveSection
            }
            proCompanionPromoSection
            helpAndAdvancedSection
        }
        .sheet(isPresented: $showProShowcase) {
            ProUpgradeShowcaseSheet(initialSlide: .smoothTrackpad)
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
        .alert(
            "修改主机备注名",
            isPresented: Binding(
                get: { renamingHostID != nil },
                set: { isPresented in
                    if !isPresented { renamingHostID = nil }
                }
            )
        ) {
            TextField("例如：MacBook Pro / Windows / iPad", text: $draftHostAlias)
            Button("保存") {
                if let hostID = renamingHostID {
                    hostAliases.setAlias(draftHostAlias, for: hostID)
                    controller.inferHostDeviceTypeFromAliasIfUnset(draftHostAlias, for: hostID)
                }
                renamingHostID = nil
            }
            Button("清除别名", role: .destructive) {
                if let hostID = renamingHostID {
                    hostAliases.setAlias("", for: hostID)
                }
                renamingHostID = nil
            }
            Button("取消", role: .cancel) {
                renamingHostID = nil
            }
        } message: {
            Text("为这台主机设置容易辨认的名称。")
        }
        .alert("修改本机蓝牙广播名", isPresented: $showRenameSelfAlert) {
            TextField("例如：My iPhone BT", text: $draftDeviceName)
            Button("保存") {
                applyDeviceName()
            }
            Button("取消", role: .cancel) {
                draftDeviceName = storedDeviceName
            }
        } message: {
            Text("其他设备在蓝牙配对列表中搜索到的本机名称。")
        }
    }

    // MARK: - Unified Connection Hero Card

    private var connectionHeroSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(statusColor.opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: controller.hasActiveHost ? "checkmark.circle.fill" : "dot.radiowaves.left.and.right")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(statusColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusHeadline)
                            .font(.subheadline.weight(.bold))
                        Text(statusDetail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 6)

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

                broadcastIdentityStrip

                discoveryActionStrip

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
                    .foregroundStyle(.primary)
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
                    ? "1. 先在 Mac「系统设置 → 蓝牙」关闭再打开蓝牙（通常可清除旧缓存并自动回连）；\n2. 若仍无法重连，请在 Mac 与本机「系统设置 → 蓝牙」各自「忽略此设备」，再点下方重新配对。"
                    : "请在「\(hostName)」与本机「系统设置 → 蓝牙」中各自「忽略/删除此设备」，然后点下方开启重新配对。"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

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
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.9)
        )
    }

    private var broadcastIdentityStrip: some View {
        let advertisedName = controller.peripheral.effectiveAdvertisedName
        let isDiscoverable = controller.isDiscoverableForNewHost
        let tint: Color = isDiscoverable ? .blue : .secondary

        return HStack(spacing: 10) {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isDiscoverable ? Color.blue : Color.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("本机蓝牙名")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(advertisedName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Text(
                    isDiscoverable
                        ? "正在对外广播 · 保持本 App 在前台，在电脑蓝牙选择「\(advertisedName)」（勿选手机图标）"
                        : "配对时请保持本 App 在前台，在目标主机蓝牙列表中搜索「\(advertisedName)」"
                )
                .font(.caption2)
                .foregroundStyle(isDiscoverable ? Color.blue : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button("改名") {
                HapticFeedback.selection()
                draftDeviceName = storedDeviceName
                showRenameSelfAlert = true
            }
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .foregroundStyle(.primary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isDiscoverable ? Color.blue.opacity(0.10) : Color(uiColor: .tertiarySystemFill).opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(isDiscoverable ? 0.35 : 0.14), lineWidth: 0.9)
        )
    }

    // MARK: - Hosts

    private var hostsSection: some View {
        let allEntries = controller.unifiedHosts
        let savedOrConnected = allEntries.filter { $0.state != .nearbyDiscovered }
        let nearbyDiscovered = allEntries.filter { $0.state == .nearbyDiscovered }

        return Section {
            if savedOrConnected.isEmpty && nearbyDiscovered.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("尚无已保存设备")
                        .font(.subheadline.weight(.medium))
                    Text("点上方「允许新设备配对」后在电脑蓝牙中搜索「\(controller.peripheral.effectiveAdvertisedName)」；同 Apple 账号的 Mac / iPad 请点下方「同账号免配对直连」。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            ForEach(savedOrConnected) { entry in
                hostRow(entry)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if entry.state == .offlineKnown || entry.state == .offlineFocused {
                            Button(role: .destructive) {
                                controller.removeKnownHost(entry.id)
                            } label: {
                                Label("移除记录", systemImage: "trash")
                            }
                        }
                    }
            }

            if !nearbyDiscovered.isEmpty {
                ForEach(nearbyDiscovered) { entry in
                    hostRow(entry)
                }
            }

            if let stuckWin = stuckWindowsEntry(in: savedOrConnected) {
                let winName = hostAliases.displayName(for: stuckWin.id, fallbackName: stuckWin.fallbackName)
                Button {
                    HapticFeedback.selection()
                    windowsGuideTarget = (.recovery, winName)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Windows 断开连不上？")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.primary)
                            Text("查看唤醒保活信标与双端删旧配对恢复步骤")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("去排查")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                            .foregroundStyle(.orange)
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
            }

            if !controller.connectedHosts.isEmpty || !controller.monitor.connectedPeerIDs.isEmpty {
                Button {
                    HapticFeedback.selection()
                    controller.refreshGATTCache()
                } label: {
                    Label("已连接但无反应？重新同步连接", systemImage: "arrow.triangle.2.circlepath")
                }
            }
        } header: {
            Text("我的设备")
        } footer: {
            Text("可同时保持多台连接，同一时间仅控制选中的一台。离线记录支持左滑移除。")
        }
    }

    private var discoveryActionStrip: some View {
        let isScanning = controller.monitor.isScanning
        let isDiscoverable = controller.isDiscoverableForNewHost
        let canScan = controller.monitor.state == .poweredOn && controller.monitor.connectingPeerIDs.isEmpty
        let canBroadcast = controller.bluetoothState == .poweredOn

        return VStack(spacing: 8) {
            // Primary CTA: Universal BLE HID pairing broadcast (Windows / Android / Linux / other Apple ID)
            Button {
                HapticFeedback.medium()
                if isDiscoverable {
                    controller.stopDiscoverableForNewHost()
                } else {
                    controller.startDiscoverableForNewHost()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isDiscoverable ? "stop.circle.fill" : "antenna.radiowaves.left.and.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isDiscoverable ? .orange : .white)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isDiscoverable ? "正在对外配对广播（点此停止）" : "允许新设备配对")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(isDiscoverable ? .orange : .white)
                        Text(isDiscoverable ? "保持本 App 在前台 · 在电脑蓝牙选择「\(controller.peripheral.effectiveAdvertisedName)」" : "供 Windows / Android / Linux / 异账号电脑蓝牙搜索")
                            .font(.caption2)
                            .foregroundStyle(isDiscoverable ? Color.orange.opacity(0.85) : Color.white.opacity(0.86))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if isDiscoverable {
                        ProgressView()
                            .tint(.orange)
                            .controlSize(.small)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            isDiscoverable
                                ? AnyShapeStyle(Color.orange.opacity(0.14))
                                : AnyShapeStyle(Color.accentColor.gradient)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isDiscoverable ? Color.orange.opacity(0.50) : Color.clear, lineWidth: 1.2)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canBroadcast)
            .opacity(canBroadcast ? 1 : 0.45)

            // Secondary subtle shortcut: Same-Apple-ID Mac / iPad direct scan (macOS/iPadOS hide same-iCloud iPhones in Settings)
            Button {
                HapticFeedback.selection()
                if isScanning {
                    controller.monitor.stopScanning()
                } else {
                    controller.scanForNearbyHosts()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "laptopcomputer.and.ipad")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isScanning ? Color.orange : Color.secondary)

                    Text(isScanning ? "正在搜索附近的同账号 Mac / iPad..." : "同账号 Mac / iPad 搜不到本机？点此免配对直连")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isScanning ? .orange : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 4)

                    if isScanning {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.mini)
                            Text("停止")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    } else {
                        Text("直连")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isScanning ? Color.orange.opacity(0.45) : Color.primary.opacity(0.12),
                            style: StrokeStyle(lineWidth: 0.9, dash: isScanning ? [] : [4, 3])
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canScan)
            .opacity(canScan ? 1 : 0.45)
        }
    }

    // MARK: - Windows Keep-Alive Helper Section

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
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill((isRecovery ? Color.orange : Color.blue).opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: isRecovery ? "wrench.and.screwdriver.fill" : "shield.checkered")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isRecovery ? .orange : .blue)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("BT 外设助手 · Windows 版（开源免费）")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(
                            isRecovery
                                ? "遇到休眠/重开后连不上？一键唤醒或按指引双端重配"
                                : "防止 Windows 断开失联与幽灵驱动，支持开机自启与自动重连"
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    Text("指引")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill((isRecovery ? Color.orange : Color.blue).opacity(0.14)))
                        .foregroundStyle(isRecovery ? .orange : .blue)
                }
                .padding(.vertical, 3)
            }
            .buttonStyle(.plain)
        } header: {
            Text("Windows 稳定连接推荐")
        }
    }

    // MARK: - Pro Edition Showcase Section

    private var proCompanionPromoSection: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        let champagne = Color(red: 0.95, green: 0.83, blue: 0.56)
        return Section {
            Button {
                HapticFeedback.selection()
                showProShowcase = true
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [champagne, gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 34, height: 34)
                            Image(systemName: "crown.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.black.opacity(0.82))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("想要 120Hz 原生触控、中文直输与无线耳麦？")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            Text("了解 BT 外设 Pro 电脑伴侣高速通道（USB / Wi-Fi / AWDL）")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 4)

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        tagBadge("120Hz 触控", color: .cyan)
                        tagBadge("中文/语音直输", color: .blue)
                        tagBadge("无线耳麦", color: .teal)
                        tagBadge("拍照/剪贴板", color: .purple)
                    }
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        } header: {
            Text("升级推荐")
        }
    }

    // MARK: - Collapsible Help & Bluetooth Options

    private var helpAndAdvancedSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showAdvancedOptions) {
                Toggle(isOn: $autoReconnectOnLaunch) {
                    Label("开启时自动恢复联机", systemImage: "bolt.horizontal.circle")
                }
                .onChange(of: autoReconnectOnLaunch) { _, enabled in
                    if enabled && !controller.hasActiveHost && !controller.isAdvertising {
                        controller.start()
                    }
                }

                HStack(spacing: 8) {
                    Text("本机蓝牙名")
                        .foregroundStyle(.secondary)
                    TextField("蓝牙显示名称", text: $draftDeviceName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .multilineTextAlignment(.trailing)

                    Button("应用") {
                        applyDeviceName()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(draftDeviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || draftDeviceName == storedDeviceName)
                }
            } label: {
                Label("蓝牙名称与广播选项", systemImage: "gearshape")
                    .font(.subheadline.weight(.medium))
            }

            DisclosureGroup(isExpanded: $showPairingGuide) {
                VStack(alignment: .leading, spacing: 8) {
                    guideStep(1, "其他设备（Windows / Linux / Android / 异账号）：保持本 App 在前台并点「允许新设备配对」，在目标设备系统蓝牙设置中搜索「\(controller.peripheral.effectiveAdvertisedName)」并确认配对。")
                    guideStep(2, "同 Apple 账户的 Mac / iPad（系统蓝牙会隐藏同账号 iPhone）：解锁目标设备，点「同账号 Mac / iPad 搜不到本机？点此免配对直连」后在列表中点「连接」。")
                    Text("提示：如果重装 App 后出现“对方显示已连上，但无法输入”，先点「重新同步连接」；若仍无反应，请在目标设备与 iPhone 系统蓝牙设置中同时忽略旧配对后重新配对。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.vertical, 4)
            } label: {
                Label("配对帮助与排错指引", systemImage: "questionmark.circle")
                    .font(.subheadline.weight(.medium))
            }
        } header: {
            Text("更多选项与帮助")
        }
    }

    @ViewBuilder
    private func hostRow(_ entry: UnifiedHostEntry) -> some View {
        let name = hostAliases.displayName(for: entry.id, fallbackName: entry.fallbackName)
        let isBusyConnecting = !controller.monitor.connectingPeerIDs.isEmpty

        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(entry.state == .nearbyDiscovered ? .regular : .semibold))
                        .lineLimit(1)

                    if entry.isKnown {
                        Button {
                            renamingHostID = entry.id
                            draftHostAlias = hostAliases.alias(for: entry.id) ?? entry.fallbackName ?? ""
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("修改主机名称")
                    }
                }

                HStack(spacing: 6) {
                    hostStatusBadge(for: entry)
                    if entry.isKnown {
                        deviceTypePicker(for: entry)
                    }
                }
            }

            Spacer()

            hostActionControl(for: entry, isBusyConnecting: isBusyConnecting)
        }
        .padding(.vertical, 2)
    }

    private func deviceTypePicker(for entry: UnifiedHostEntry) -> some View {
        let current = entry.deviceType ?? HostDeviceType.fromStoredRawValue(shortcutPlatformRaw) ?? .macOS
        return Menu {
            ForEach(HostDeviceType.allCases) { type in
                Button {
                    HapticFeedback.selection()
                    controller.setHostDeviceType(type, for: entry.id)
                } label: {
                    if type == current {
                        Label(type.displayName, systemImage: "checkmark")
                    } else {
                        Label(type.displayName, systemImage: type.systemImage)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: current.systemImage)
                Text(current.shortName)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("设备类型：\(current.displayName)")
    }

    @ViewBuilder
    private func hostStatusBadge(for entry: UnifiedHostEntry) -> some View {
        switch entry.state {
        case .active:
            tagBadge("正在控制", color: .green)
        case .connectedStandby:
            tagBadge("已连接 · 未控制", color: .blue)
        case .connecting:
            tagBadge("正在连接...", color: .orange)
        case .bleConnectedWaitingHID:
            tagBadge("已连蓝牙 · 等待键鼠服务", color: .orange)
        case .offlineFocused:
            tagBadge("当前目标 · 未连接", color: .orange)
        case .offlineKnown:
            tagBadge("未连接", color: .gray)
        case .nearbyDiscovered:
            if let rssi = entry.rssi {
                Text("附近设备 · \(rssi) dBm")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("附近设备")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func hostActionControl(for entry: UnifiedHostEntry, isBusyConnecting: Bool) -> some View {
        switch entry.state {
        case .active:
            Label("当前控制", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)

        case .connectedStandby:
            Button(controller.hasActiveHost ? "切换控制" : "控制此机") {
                HapticFeedback.selection()
                controller.focusHost(entry.id)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

        case .connecting:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Button("取消") {
                    HapticFeedback.selection()
                    controller.disconnectNearbyDevice(entry.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

        case .bleConnectedWaitingHID:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Button("同步") {
                    HapticFeedback.selection()
                    controller.connectNearbyDevice(entry.id)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Button("断开") {
                    HapticFeedback.selection()
                    controller.disconnectNearbyDevice(entry.id)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

        case .offlineFocused, .offlineKnown, .nearbyDiscovered:
            Button("连接") {
                HapticFeedback.selection()
                controller.connectNearbyDevice(entry.id)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!controller.isServiceReady || isBusyConnecting)
        }
    }

    private var statusColor: Color {
        if controller.bluetoothState == .poweredOff || controller.bluetoothState == .unauthorized {
            return .red
        }
        if controller.hasActiveHost { return .green }
        if controller.focusedHostID != nil || !controller.connectedHosts.isEmpty { return .orange }
        if controller.isDiscoverableForNewHost || controller.isAdvertising { return .blue }
        return .gray
    }

    private var statusHeadline: String {
        switch controller.bluetoothState {
        case .poweredOff:
            return "手机蓝牙未开启"
        case .unauthorized:
            return "未授予蓝牙权限"
        default:
            break
        }
        if let active = controller.activeHost {
            let name = hostAliases.displayName(for: active.id, fallbackName: controller.suggestedHostName(for: active.id))
            return "正在控制：\(name)"
        }
        if let focusedID = controller.focusedHostID {
            let name = hostAliases.displayName(for: focusedID, fallbackName: controller.suggestedHostName(for: focusedID))
            return "当前目标已离线：\(name)"
        }
        if !controller.connectedHosts.isEmpty {
            return "已暂停控制（\(controller.connectedHosts.count) 台主机已连接）"
        }
        if controller.isDiscoverableForNewHost {
            return "正在等待其他设备搜索配对（60秒）"
        }
        if controller.isAdvertising {
            return "正在等待已配对主机连接..."
        }
        return controller.isAdvertisingAsleep ? "已进入省电休眠" : "未开启广播"
    }

    private var statusDetail: String {
        if controller.hasActiveHost {
            let connectedCount = controller.connectedHosts.filter(\.isSubscribedToHID).count
            let typeLabel = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw).shortName
            return connectedCount > 1
                ? "\(typeLabel) 模式 · 共 \(connectedCount) 台已连接 · 仅控当前设备"
                : "\(typeLabel) 模式 · 键鼠输入已就绪"
        }
        if controller.focusedHostID != nil {
            let standbyCount = controller.connectedHosts.filter(\.isSubscribedToHID).count
            return standbyCount > 0 ? "等待重连（未自动切换，另有 \(standbyCount) 台已连接）" : "等待目标设备重连"
        }
        if !controller.connectedHosts.isEmpty {
            return "在下方「主机」列表选择要控制的设备"
        }
        if controller.isDiscoverableForNewHost {
            return "在目标电脑蓝牙列表搜索「\(controller.peripheral.effectiveAdvertisedName)」"
        }
        if controller.isAdvertisingAsleep {
            return "点击「开启广播」或「对外广播」即可唤醒"
        }
        return "蓝牙名称：\(controller.peripheral.effectiveAdvertisedName)"
    }

    private func applyDeviceName() {
        let trimmed = draftDeviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        storedDeviceName = trimmed
        draftDeviceName = trimmed
        controller.updateDeviceName(trimmed)
        HapticFeedback.selection()
    }

    private func tagBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
    }

    private func guideStep(_ index: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(index).")
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundStyle(Color.accentColor)
            Text(text)
                .font(.caption)
        }
    }
}
