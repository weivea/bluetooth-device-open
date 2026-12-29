import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

/// Guided 2-path pure-BLE pairing wizard matching Pro's clean `AddDeviceWizardSheet` layout
/// without any LAN Companion / QR / Local Network dependencies:
/// - Path A (Recommended): Standard 60s BLE HID Broadcast Pairing (Windows / Mac / iPad / Android)
/// - Path B: Same-Apple-ID Scan & Direct Connect (bypasses Apple Continuity folding on same-account Mac/iPad)
struct AddDeviceWizardSheet: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.dismiss) private var dismiss

    @State private var showTroubleshooting = false

    private var selfBroadcastName: String {
        controller.peripheral.effectiveAdvertisedName
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    standardBroadcastCard
                    sameAppleIDScanCard
                    PairingTroubleshootingDisclosureCard(isExpanded: $showTroubleshooting)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("添加蓝牙设备")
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
        .onDisappear {
            if controller.monitor.isScanning {
                controller.monitor.stopScanning()
            }
        }
    }

    // MARK: - Path A: Standard BLE Broadcast Pairing

    private var standardBroadcastCard: some View {
        let isDiscoverable = controller.isDiscoverableForNewHost
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.blue.opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.blue)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("标准蓝牙广播配对")
                            .font(.subheadline.weight(.bold))
                        Text("推荐")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.blue.opacity(0.14)))
                            .foregroundStyle(.blue)
                    }
                    Text("适用于 Mac、Windows、iPad、Android 平板与电视")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("1. 点击下方按钮开启 60 秒对外可发现广播；")
                Text("2. 在电脑或平板的「系统设置 → 蓝牙」中搜索「\(selfBroadcastName)」并点击连接；")
                Text("3. 同意两端弹出的蓝牙配对确认即可开始使用。")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Button {
                HapticFeedback.medium()
                if isDiscoverable {
                    controller.stopDiscoverableForNewHost()
                } else {
                    controller.startDiscoverableForNewHost()
                }
            } label: {
                HStack(spacing: 6) {
                    if isDiscoverable {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                    }
                    Text(isDiscoverable ? AppL10n.tr("正在广播中…（点击停止）") : AppL10n.tr("开启 60 秒对外蓝牙广播"))
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isDiscoverable ? Color.orange : Color.blue)
                )
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(controller.bluetoothState != .poweredOn)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    // MARK: - Path B: Same-Apple-ID Scan & Direct Connect

    private var sameAppleIDScanCard: some View {
        let isScanning = controller.monitor.isScanning
        let nearby = controller.monitor.nearbyDevices

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.indigo.opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: "laptopcomputer.and.ipad")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.indigo)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("同 Apple 账号设备直连")
                        .font(.subheadline.weight(.bold))
                    Text("当自己的 Mac / iPad 蓝牙列表里搜不到本机时使用")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Text("同一 Apple 账号下的 Mac / iPad 可能因 Continuity 机制隐藏本机广播。解锁目标 Mac / iPad 后点击扫描，直接从下方列表发起连接。")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button {
                HapticFeedback.selection()
                if isScanning {
                    controller.monitor.stopScanning()
                } else {
                    controller.scanForNearbyHosts()
                }
            } label: {
                HStack(spacing: 6) {
                    if isScanning {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "magnifyingglass")
                    }
                    Text(isScanning ? AppL10n.tr("正在扫描附近设备…（点击停止）") : AppL10n.tr("扫描附近 Mac / iPad"))
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.indigo.opacity(0.14))
                )
                .foregroundStyle(.indigo)
            }
            .buttonStyle(.plain)
            .disabled(controller.bluetoothState != .poweredOn)

            if !nearby.isEmpty {
                VStack(spacing: 6) {
                    ForEach(nearby.prefix(8)) { dev in
                        HStack(spacing: 10) {
                            Image(systemName: "desktopcomputer")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.indigo)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(dev.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text("信号 \(dev.rssi) dBm")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("连接") {
                                HapticFeedback.selection()
                                controller.connectNearbyDevice(dev.id)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.indigo)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                        )
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }
}

/// Reusable collapsible pairing troubleshooting disclosure card (shown in both `AddDeviceWizardSheet` and `DevicesView` footer).
struct PairingTroubleshootingDisclosureCard: View {
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                HapticFeedback.light()
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "questionmark.circle.fill")
                        .foregroundStyle(.orange)
                    Text("配对遇到问题？查看快速排错")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 9) {
                    tipRow(AppL10n.tr("1. 同 Apple 账号搜不到本机"), AppL10n.tr("请直接点击「同 Apple 账号设备直连 → 扫描附近 Mac / iPad」，由本机主动发起连接即可。"))
                    tipRow(AppL10n.tr("2. 电脑显示已连接但光标不动"), AppL10n.tr("单边删配对或重装 App 会导致主机 GATT 句柄缓存失效：请在电脑与手机「系统设置 → 蓝牙」两端同时忽略此设备后重新配对。"))
                    tipRow(AppL10n.tr("3. Windows 重连卡死 / 幽灵设备"), AppL10n.tr("Windows 的 HidBthLE 驱动会强缓存旧句柄，推荐配合本仓库开源的 Windows 蓝牙唤醒助手自动检测与一键恢复。"))
                    tipRow(AppL10n.tr("4. Android 平板（ColorOS 等）"), AppL10n.tr("日常请保持本 App 在后台存活勿上滑强杀；若显示已连但无响应，在两端蓝牙设置取消配对后重连即可。"))
                }
                .padding(14)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    private func tipRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
