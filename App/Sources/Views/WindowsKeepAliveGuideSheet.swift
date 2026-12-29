import BLEHIDOpenCore
import SwiftUI
import UIKit

/// Context driving the tone and top-priority section inside `WindowsKeepAliveGuideSheet`.
enum WindowsKeepAliveGuideMode: String, Identifiable, Hashable {
    /// Shown proactively when the user connects to a Windows PC for the first time or taps the info banner.
    case recommended
    /// Shown when a remembered Windows PC is offline, stuck waiting for HID, or fails to reconnect.
    case recovery

    var id: String { rawValue }
}

/// Centralized download & documentation links for the unified free Windows BLE HID Keep-Alive companion.
enum WindowsKeepAliveLinks {
    static let releasesURL = URL(string: "https://weivea.github.io/bt-devices-pro/#downloads")!
    static let sourceGuideURL = URL(string: "https://weivea.github.io/bt-devices-pro/support.html")!
}

/// Guided onboarding & troubleshooting sheet for Windows 10/11 BLE HID users in the Open Edition:
/// 1. One-tap active Reverse-BLE beacon scan to wake a sleeping/phantom Windows `HidBthLE` stack.
/// 2. Clear 2-sided unpair & re-pair steps (Windows Bluetooth Settings + iPhone Settings → Bluetooth)
///    when Windows is stuck disconnected or refuses to re-enumerate `0x1812`.
/// 3. Download / ShareLink instructions for installing the unified free `BT Devices 伴侣` Windows app
///    (provides free BLE keep-alive for Open Edition and requires zero reinstall if upgrading to Pro).
struct WindowsKeepAliveGuideSheet: View {
    let mode: WindowsKeepAliveGuideMode
    let hostDisplayName: String?

    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.dismiss) private var dismiss

    @State private var copiedLink = false

    private var advertisedName: String {
        controller.peripheral.effectiveAdvertisedName
    }

    private var headerTitle: String {
        switch mode {
        case .recommended:
            return AppL10n.tr("推荐安装免费的「BT Devices 伴侣」Windows 版")
        case .recovery:
            return AppL10n.tr("Windows 断开后连不上？两步恢复")
        }
    }

    private var headerSubtitle: String {
        let hostPrefix = hostDisplayName.map { "「\($0)」" } ?? AppL10n.tr("Windows 电脑")
        switch mode {
        case .recommended:
            return AppL10n.tr("Windows 系统蓝牙在休眠、重开 App 或 iOS 蓝牙地址轮换后容易断开失联；在 %@ 上安装免费的「BT Devices 伴侣」即可为开源版免费提供自动唤醒与防断连保活。", "\(hostPrefix)")
        case .recovery:
            return AppL10n.tr("%@ 蓝牙驱动可能已缓存旧服务句柄或进入幽灵状态（CM_PROB_PHANTOM / Code 10）。按下方顺序操作即可快速恢复，安装免费的「BT Devices 伴侣」可避免反复重配。", "\(hostPrefix)")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        heroCard

                        if mode == .recovery {
                            recoveryStepsCard
                            helperInstallCard
                        } else {
                            helperInstallCard
                            recoveryStepsCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }

                stickyActionBar
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Windows 蓝牙保活与排错")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Hero Banner

    private var heroCard: some View {
        let accent: Color = (mode == .recovery) ? .orange : .blue
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .frame(width: 46, height: 46)
                    Image(systemName: mode == .recovery ? "wrench.and.screwdriver.fill" : "pc")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode == .recovery ? AppL10n.tr("断连排查指南") : AppL10n.tr("Windows 专属保活增强"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accent.opacity(0.14)))
                        .foregroundStyle(accent)

                    Text(headerTitle)
                        .font(.headline.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text(headerSubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(accent.opacity(0.24), lineWidth: 1)
        )
    }

    // MARK: - Recovery & Two-Sided Unpair Card

    private var recoveryStepsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("断开连不上时的恢复步骤", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.orange)

            stepBlock(
                index: 1,
                tint: .blue,
                title: AppL10n.tr("先尝试保活唤醒（无需删配对）"),
                detail: AppL10n.tr("如果 Windows 已运行「BT Devices 伴侣」，先点下方「搜索并唤醒 Windows」，并在电脑端打开状态窗口或右键托盘点击「立即重新连接」；若提示「HID 驱动异常」，点击「重启异常 HID 驱动节点（需管理员）」。")
            )

            Divider()

            stepBlock(
                index: 2,
                tint: .orange,
                title: AppL10n.tr("若仍无法连接，请先双端删除旧配对再重配"),
                detail: AppL10n.tr("① 在 Windows 打开「设置 → 蓝牙和其他设备」（可在「BT Devices 伴侣」内一键点击「打开 Windows 蓝牙设置」），删除旧的「%@」或本机蓝牙设备；\n② 同时在 iPhone 打开系统「设置 → 蓝牙」，找到这台 Windows 电脑点右侧 ⓘ →「忽略此设备」；\n③ 切回本 App 并保持在前台，点下方「开启新设备配对广播」，在 Windows 中选择「%@」（不要选带手机图标的系统经典蓝牙）完成配对。", "\(advertisedName)", "\(advertisedName)")
            )

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 1)
                Text("重要提醒：如果只删除了 Windows 一侧的蓝牙设备而没有在 iPhone 系统蓝牙里「忽略此设备」，Windows 重新配对后会因旧密钥冲突报认证失败，导致配对看似成功但永远无法控制。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.10)))
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    // MARK: - Unified Free Windows Companion Keep-Alive Card

    private var helperInstallCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("BT Devices 伴侣（Windows 免费保活）", systemImage: "shield.checkered")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.blue)
                Spacer()
                Text("免费保活")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green.opacity(0.15)))
                    .foregroundStyle(.green)
            }

            VStack(alignment: .leading, spacing: 7) {
                bulletRow("antenna.radiowaves.left.and.right", AppL10n.tr("开源版免费使用：主动发射反向 BLE 唤醒信标，绕过 iOS 15 分钟随机地址轮换，休眠/重开 App 后自动拉回连接。"))
                bulletRow("cpu", AppL10n.tr("实时监测 Windows 蓝牙 HID 节点，遇幽灵失联自动触发非缓存重枚举，遇 Code 10 提供一键节点修复。"))
                bulletRow("checkmark.seal.fill", AppL10n.tr("100% 本地通信、零云端收集；如未来升级 BT 外设 Pro 无需重装电脑端，扫码即可直接解锁高级功能。"))
            }

            HStack(spacing: 8) {
                Button {
                    HapticFeedback.selection()
                    UIPasteboard.general.string = WindowsKeepAliveLinks.releasesURL.absoluteString
                    copiedLink = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        copiedLink = false
                    }
                } label: {
                    Label(copiedLink ? AppL10n.tr("已复制下载页链接") : AppL10n.tr("复制电脑端下载链接"), systemImage: copiedLink ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.blue.opacity(0.12)))
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.plain)

                ShareLink(
                    item: WindowsKeepAliveLinks.releasesURL,
                    subject: Text("BT Devices 伴侣（Windows 蓝牙保活下载）"),
                    message: Text("在 Windows 10/11 电脑上安装免费的 BT Devices 伴侣，为 BT 外设提供休眠自动唤醒与蓝牙防断连保活：")
                ) {
                    Label("发给电脑", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(uiColor: .tertiarySystemFill)))
                        .foregroundStyle(.primary)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    // MARK: - Sticky Bottom Action Bar

    private var stickyActionBar: some View {
        let isScanningBeacon = controller.monitor.isScanningCompanionBeacon
        let isDiscoverable = controller.isDiscoverableForNewHost

        return VStack(spacing: 8) {
            Button {
                HapticFeedback.medium()
                if !controller.isAdvertising && controller.bluetoothState == .poweredOn {
                    controller.start()
                }
                controller.monitor.startCompanionBeaconScan(resetCooldown: true)
            } label: {
                HStack(spacing: 6) {
                    if isScanningBeacon {
                        ProgressView()
                            .tint(.white)
                            .controlSize(.small)
                    } else {
                        Image(systemName: "bolt.horizontal.circle.fill")
                    }
                    Text(isScanningBeacon ? AppL10n.tr("正在搜索 Windows 保活信标...") : AppL10n.tr("搜索并唤醒 Windows（保活信标）"))
                        .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.gradient)
                )
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(controller.bluetoothState != .poweredOn)

            Button {
                HapticFeedback.selection()
                if isDiscoverable {
                    controller.stopDiscoverableForNewHost()
                } else {
                    controller.startDiscoverableForNewHost()
                }
            } label: {
                Label(
                    isDiscoverable ? AppL10n.tr("正在对外配对广播（点此停止）") : AppL10n.tr("删完旧配对？开启新设备配对广播（60 秒）"),
                    systemImage: isDiscoverable ? "stop.circle.fill" : "antenna.radiowaves.left.and.right"
                )
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isDiscoverable ? Color.orange.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground))
                )
                .foregroundStyle(isDiscoverable ? .orange : .primary)
            }
            .buttonStyle(.plain)
            .disabled(controller.bluetoothState != .poweredOn)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: - Helpers

    private func stepBlock(index: Int, tint: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(index)")
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(tint))
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func bulletRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 18)
                .padding(.top, 1)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
