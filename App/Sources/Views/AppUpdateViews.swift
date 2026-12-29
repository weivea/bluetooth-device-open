import BLEHIDOpenCore
import SwiftUI

/// Compact circular top-bar update badge button rendered right beside the Settings gear icon on
/// modular control panels whenever an unignored newer App Store version is available.
struct TopBarAppUpdateBadgeButton: View {
    let appDisplayName: String

    @EnvironmentObject private var updateManager: AppUpdateManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var showDetailSheet = false

    private var isDark: Bool {
        colorScheme == .dark
    }

    var body: some View {
        if updateManager.hasUnignoredUpdate, let info = updateManager.availableUpdate {
            Button {
                HapticFeedback.selection()
                showDetailSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(Color.accentColor.opacity(isDark ? 0.22 : 0.14))
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            Color.accentColor.opacity(isDark ? 0.45 : 0.34),
                                            lineWidth: 0.85
                                        )
                                )
                        )

                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                        .overlay(
                            Circle()
                                .stroke(
                                    isDark ? Color.black.opacity(0.7) : Color(uiColor: .systemGroupedBackground),
                                    lineWidth: 1.3
                                )
                        )
                        .offset(x: 1, y: -1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("topBar.appUpdateBadge")
            .accessibilityLabel("发现新版本 v\(info.version)，点击查看更新详情")
            .sheet(isPresented: $showDetailSheet) {
                AppUpdateDetailSheet(info: info, appDisplayName: appDisplayName)
                    .environmentObject(updateManager)
            }
        }
    }
}

/// Compact, dismissible inline banner shown in Settings when an unignored newer App Store version is available.
struct AppUpdateBannerCard: View {
    @EnvironmentObject private var updateManager: AppUpdateManager
    @State private var showDetailSheet = false

    var body: some View {
        if updateManager.hasUnignoredUpdate, let info = updateManager.availableUpdate {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("发现新版本 v\(info.version)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(info.releaseNotes?.replacingOccurrences(of: "\n", with: " · ") ?? AppL10n.tr("包含新功能与问题修复，点击查看更新详情"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    HapticFeedback.selection()
                    showDetailSheet = true
                } label: {
                    Text("查看")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    HapticFeedback.light()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        updateManager.ignoreCurrentAvailableUpdate()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("暂不提示此版本")
            }
            .padding(.vertical, 3)
            .sheet(isPresented: $showDetailSheet) {
                AppUpdateDetailSheet(info: info, appDisplayName: AppL10n.tr("BT 外设"))
                    .environmentObject(updateManager)
            }
        }
    }
}

/// Modal sheet displaying App Store release notes and direct App Store upgrade link.
struct AppUpdateDetailSheet: View {
    let info: AppStoreReleaseInfo
    let appDisplayName: String

    @EnvironmentObject private var updateManager: AppUpdateManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.accentColor.gradient)
                                .frame(width: 56, height: 56)
                            Image(systemName: "arrow.down.app.fill")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(appDisplayName) 有新版本")
                                .font(.headline.weight(.bold))
                            HStack(spacing: 6) {
                                Text("v\(updateManager.currentVersion)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Text("v\(info.version)")
                                    .font(.caption.monospacedDigit().weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label("更新内容", systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(info.releaseNotes ?? AppL10n.tr("本次更新包含功能优化、稳定性提升与已知问题修复，建议前往 App Store 升级体验。"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )

                    if let minOS = info.minimumOsVersion, !minOS.isEmpty {
                        Label("系统要求：iOS / iPadOS \(minOS) 或更高版本", systemImage: "checkmark.shield")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button {
                        HapticFeedback.medium()
                        openURL(info.storeURL)
                    } label: {
                        Label("前往 App Store 更新", systemImage: "arrow.up.right.square.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.accentColor))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticFeedback.light()
                        updateManager.ignoreCurrentAvailableUpdate()
                        dismiss()
                    } label: {
                        Text("暂不提示 v\(info.version)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(.bar)
            }
            .navigationTitle("软件更新")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

@MainActor
private enum AppUpdateRelativeDateFormatter {
    static let shared: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()
}

/// Drop-in Settings section displaying current version, App Store update check button, and live status.
struct AppVersionAndUpdateSection<ExtraRows: View>: View {
    let sectionTitle: String
    let appDisplayName: String
    var editionSubtitle: String? = nil
    @ViewBuilder var extraRows: () -> ExtraRows

    @EnvironmentObject private var updateManager: AppUpdateManager
    @State private var detailInfo: AppStoreReleaseInfo?

    var body: some View {
        Section {
            LabeledContent("当前版本", value: "v\(updateManager.currentVersion) (\(updateManager.currentBuild))")
            if let editionSubtitle {
                LabeledContent("许可协议", value: editionSubtitle)
            }

            if let info = updateManager.availableUpdate {
                Button {
                    HapticFeedback.selection()
                    detailInfo = info
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.down.app.fill")
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("发现新版本 v\(info.version)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("点击查看更新日志并前往 App Store 更新")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Text("更新")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }

            Button {
                HapticFeedback.selection()
                updateManager.checkNow()
            } label: {
                HStack {
                    Label("检查更新", systemImage: "arrow.clockwise")
                    Spacer()
                    if updateManager.phase == .checking {
                        ProgressView()
                            .controlSize(.small)
                    } else if let status = inlineStatus {
                        Text(status.text)
                            .font(.caption)
                            .foregroundStyle(status.color)
                            .lineLimit(1)
                    }
                }
            }
            .disabled(updateManager.phase == .checking)

            extraRows()
        } header: {
            Text(sectionTitle)
        } footer: {
            Text(footerText)
        }
        .sheet(item: $detailInfo) { info in
            AppUpdateDetailSheet(info: info, appDisplayName: appDisplayName)
                .environmentObject(updateManager)
        }
    }

    private var inlineStatus: (text: String, color: Color)? {
        switch updateManager.phase {
        case .idle, .checking:
            return nil
        case .updateAvailable(let info):
            return (AppL10n.tr("新版本 v%@", "\(info.version)"), .accentColor)
        case .upToDate:
            return (AppL10n.tr("已是最新版"), .green)
        case .notListedYet:
            return (AppL10n.tr("暂未上架"), .secondary)
        case .incompatibleOS(let info, _):
            return (AppL10n.tr("v%@ 需更高 iOS", "\(info.version)"), .orange)
        case .failed:
            return (AppL10n.tr("检查失败"), .orange)
        }
    }

    private var footerText: String {
        switch updateManager.phase {
        case .upToDate(let current):
            return AppL10n.tr("当前 v%@ 已是 App Store 最新版本。", "\(current)")
        case .notListedYet(let current):
            return AppL10n.tr("当前版本 v%@ 尚未在当前地区 App Store 检索到上架记录，正式上架后将自动启用更新提醒。", "\(current)")
        case .incompatibleOS(let info, let currentOS):
            return AppL10n.tr("App Store 已发布 v%@，但需要 iOS / iPadOS %@ 或更高系统（当前系统为 %@）。", "\(info.version)", "\(info.minimumOsVersion ?? "")", "\(currentOS)")
        case .failed(let message):
            return message
        case .idle, .checking, .updateAvailable:
            if let last = updateManager.lastCheckedAt {
                let relative = AppUpdateRelativeDateFormatter.shared.localizedString(for: last, relativeTo: Date())
                return AppL10n.tr("通过 Apple App Store 官方接口静默检查更新（每 24 小时最多自动检查一次，上次检查：%@）。", "\(relative)")
            }
            return AppL10n.tr("通过 Apple App Store 官方接口检查更新，仅在有新版本时温和提示，不会打断日常操控。")
        }
    }
}
