import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

struct ConnectionBanner: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore
    let onTap: () -> Void

    private var statusDescriptor: (color: Color, icon: String, title: String, subtitle: String) {
        if let active = controller.activeHost {
            let name = hostAliases.displayName(for: active.id, fallbackName: controller.suggestedHostName(for: active.id))
            let connectedCount = controller.connectedHosts.filter(\.isSubscribedToHID).count
            return (
                .green,
                "checkmark.circle.fill",
                "正在控制：\(name)",
                connectedCount > 1
                    ? "共 \(connectedCount) 台已连接 · 点击切换主机"
                    : "HID 输入已就绪"
            )
        }
        if let focusedID = controller.focusedHostID {
            let name = hostAliases.displayName(for: focusedID, fallbackName: controller.suggestedHostName(for: focusedID))
            let standbyCount = controller.connectedHosts.filter(\.isSubscribedToHID).count
            return (
                .orange,
                "wifi.exclamationmark",
                "当前目标已离线：\(name)",
                standbyCount > 0
                    ? "未自动切换 · 另有 \(standbyCount) 台主机已连接，点击切换"
                    : "等待目标设备重连，或点击前往连接页切换"
            )
        }
        if !controller.connectedHosts.isEmpty {
            return (
                .orange,
                "pause.circle.fill",
                "已暂停控制（\(controller.connectedHosts.count) 台主机已连接）",
                "点击前往连接页选择要控制的设备"
            )
        }
        switch controller.bluetoothState {
        case .poweredOn:
            if controller.isAdvertising {
                return (
                    .blue,
                    "dot.radiowaves.left.and.right",
                    "正在广播 · 等待主机配对",
                    "设备名: \(controller.peripheral.configuration.deviceName)"
                )
            }
            return (.orange, "pause.circle.fill", "广播已暂停", "点击前往连接页开启广播")
        case .poweredOff:
            return (.red, "bolt.slash.fill", "蓝牙未开启", "请在系统设置中开启蓝牙")
        case .unauthorized:
            return (.red, "hand.raised.fill", "缺少蓝牙权限", "请在系统设置中允许访问蓝牙")
        case .unsupported:
            return (.gray, "exclamationmark.triangle.fill", "设备不支持 BLE", "请在支持蓝牙低功耗的真机上运行")
        default:
            return (.secondary, "clock", "正在初始化蓝牙...", "请稍候")
        }
    }

    var body: some View {
        Button(action: onTap) {
            let status = statusDescriptor
            HStack(spacing: 10) {
                Image(systemName: status.icon)
                    .font(.headline)
                    .foregroundStyle(status.color)

                VStack(alignment: .leading, spacing: 2) {
                    Text(status.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(status.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(status.color.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
