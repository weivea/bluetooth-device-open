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
            connectionStatusSection
            hostsSection
            bluetoothOptionsSection
            pairingGuideSection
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
    }

    // MARK: - Current Connection Status

    private var connectionStatusSection: some View {
        Section {
            HStack(spacing: 12) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 11, height: 11)

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusHeadline)
                        .font(.subheadline.weight(.semibold))
                    Text(statusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if controller.hasActiveHost {
                    Button("暂停", role: .destructive) {
                        HapticFeedback.medium()
                        controller.pauseAllHosts()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else if !controller.isAdvertising && controller.bluetoothState == .poweredOn {
                    Button("开启广播") {
                        HapticFeedback.selection()
                        controller.start()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else if controller.isDiscoverableForNewHost || (controller.isAdvertising && controller.connectedHosts.isEmpty) {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(.vertical, 2)

            if let error = controller.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("当前状态")
        }
    }

    // MARK: - Hosts

    private var hostsSection: some View {
        let allEntries = controller.unifiedHosts
        let savedOrConnected = allEntries.filter { $0.state != .nearbyDiscovered }
        let nearbyDiscovered = allEntries.filter { $0.state == .nearbyDiscovered }

        return Section {
            if savedOrConnected.isEmpty && nearbyDiscovered.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("尚无已连接主机")
                        .font(.subheadline.weight(.medium))
                    Text("下方选择「扫描连接」或「对外广播」即可连接新设备。")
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

            discoveryActionStrip
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))

            if !nearbyDiscovered.isEmpty {
                ForEach(nearbyDiscovered) { entry in
                    hostRow(entry)
                }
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
            Text("主机")
        } footer: {
            Text("蓝牙可同时保持多台连接，但同一时间仅控制选中的一台，目标离线时不会自动切换。列表保存本 App 连接过的主机，离线记录可左滑移除。")
        }
    }

    private var discoveryActionStrip: some View {
        let isScanning = controller.monitor.isScanning
        let isDiscoverable = controller.isDiscoverableForNewHost
        let canScan = controller.monitor.state == .poweredOn && controller.monitor.connectingPeerIDs.isEmpty
        let canBroadcast = controller.bluetoothState == .poweredOn

        return HStack(spacing: 10) {
            discoveryActionCard(
                title: isScanning ? "停止扫描" : "扫描连接",
                subtitle: isScanning ? "正在搜索附近设备" : "同账号 Mac / iPad",
                icon: isScanning ? "stop.circle.fill" : "magnifyingglass",
                isActive: isScanning,
                isDisabled: !canScan
            ) {
                if isScanning {
                    controller.monitor.stopScanning()
                } else {
                    controller.scanForNearbyHosts()
                }
            }

            discoveryActionCard(
                title: isDiscoverable ? "停止广播" : "对外广播",
                subtitle: isDiscoverable ? "等待其他设备搜索" : "供其他设备搜索配对",
                icon: isDiscoverable ? "stop.circle.fill" : "antenna.radiowaves.left.and.right",
                isActive: isDiscoverable,
                isDisabled: !canBroadcast
            ) {
                if isDiscoverable {
                    controller.stopDiscoverableForNewHost()
                } else {
                    controller.startDiscoverableForNewHost()
                }
            }
        }
    }

    private func discoveryActionCard(
        title: String,
        subtitle: String,
        icon: String,
        isActive: Bool,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let tint: Color = isActive ? .orange : Color.accentColor
        return Button {
            HapticFeedback.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isActive ? tint : .primary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if isActive {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? tint.opacity(0.14) : Color(uiColor: .tertiarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isActive ? tint.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.45 : 1)
    }

    // MARK: - Bluetooth Options

    private var bluetoothOptionsSection: some View {
        Section("蓝牙选项") {
            Toggle(isOn: $autoReconnectOnLaunch) {
                Label("开启时自动恢复联机", systemImage: "bolt.horizontal.circle")
            }
            .onChange(of: autoReconnectOnLaunch) { _, enabled in
                if enabled && !controller.hasActiveHost && !controller.isAdvertising {
                    controller.start()
                }
            }

            HStack(spacing: 8) {
                Text("本机名称")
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

    // MARK: - Pairing Instructions

    private var pairingGuideSection: some View {
        Section("配对指引") {
            VStack(alignment: .leading, spacing: 8) {
                guideStep(1, "同 Apple 账户的 Mac / iPad：解锁目标设备，点「扫描连接」后在列表中点「连接」。")
                guideStep(2, "其他设备（Windows / Linux / Android / 异账号）：点「对外广播」，在目标设备系统蓝牙设置中搜索「\(controller.peripheral.effectiveAdvertisedName)」并确认配对。")
                Text("提示：如果重装或强杀重启 App 后出现“对方显示已连上，但本机停在等待键鼠服务或无法输入”（尤其是 Android 平板），先点「同步」；若仍无反应，请在目标设备与 iPhone 系统蓝牙设置中**同时忽略旧配对**后，点「对外广播」重新配对。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .padding(.vertical, 4)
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
