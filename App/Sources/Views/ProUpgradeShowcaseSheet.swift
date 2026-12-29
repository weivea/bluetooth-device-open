import SwiftUI
import UIKit

/// Slide anchor inside the Open Edition's Pro upgrade carousel (`ProUpgradeShowcaseSheet`).
/// Different feature hooks across the app open the carousel directly at the most relevant slide.
enum ProUpgradeSlide: Int, CaseIterable, Identifiable, Hashable {
    case whiteboardAndOverlay = 0
    case agentCustomPanels = 1
    case smoothTrackpad = 2
    case audioBridge = 3
    case clipboardAndMedia = 4
    case comparison = 5

    var id: Int { rawValue }
}

/// Centralized Pro edition deep-link / App Store endpoints for easy release configuration.
enum ProEditionLinks {
    /// Launches `BT 外设 Pro` directly if already installed on this iPhone / iPad.
    static let installedProAppURL = URL(string: "btdevices://")!
    /// Fallback web / App Store landing URL (replace with final App Store URL upon App Store submission).
    static let proLandingURL = URL(string: "https://github.com/weivea/bluetooth-device-open#pro-edition")!
}

/// Interactive horizontal paged carousel showcasing the latest `BT 外设 Pro` capabilities
/// (Whiteboard & single-window capture, AI Agent custom themed panels, Mac + Windows 120Hz Companion,
/// full-duplex wireless headset + Dynamic Island, and bidirectional file drop).
struct ProUpgradeShowcaseSheet: View {
    let initialSlide: ProUpgradeSlide
    let triggeredFeatureName: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private static let slideCount = ProUpgradeSlide.allCases.count
    private static let ringCopies = 5
    private static let middleRingOffset = (ringCopies / 2) * slideCount
    private static let totalVirtualSlots = slideCount * ringCopies

    @State private var virtualIndex: Int
    @State private var recenterTask: Task<Void, Never>?

    init(initialSlide: ProUpgradeSlide = .whiteboardAndOverlay, triggeredFeatureName: String? = nil) {
        self.initialSlide = initialSlide
        self.triggeredFeatureName = triggeredFeatureName
        _virtualIndex = State(initialValue: Self.middleRingOffset + initialSlide.rawValue)
    }

    private var currentSlide: ProUpgradeSlide {
        let count = Self.slideCount
        let normalized = ((virtualIndex % count) + count) % count
        return ProUpgradeSlide(rawValue: normalized) ?? .whiteboardAndOverlay
    }

    private static let proGold = Color(red: 0.84, green: 0.67, blue: 0.34)
    private static let proChampagne = Color(red: 0.95, green: 0.83, blue: 0.56)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let triggeredFeatureName, !triggeredFeatureName.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "crown.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Self.proGold)
                        Text("「\(triggeredFeatureName)」为 BT 外设 Pro 专属能力")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Self.proGold.opacity(0.15)))
                    .padding(.top, 8)
                }

                TabView(selection: $virtualIndex) {
                    ForEach(0..<Self.totalVirtualSlots, id: \.self) { slot in
                        slideView(for: ProUpgradeSlide(rawValue: slot % Self.slideCount) ?? .whiteboardAndOverlay)
                            .tag(slot)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .onChange(of: virtualIndex) { _, newValue in
                    scheduleSilentRecenterIfNeeded(for: newValue)
                }

                HStack(spacing: 7) {
                    ForEach(ProUpgradeSlide.allCases) { slide in
                        let isActive = (slide == currentSlide)
                        Capsule()
                            .fill(isActive ? Self.proGold : Color.secondary.opacity(0.28))
                            .frame(width: isActive ? 22 : 7, height: 7)
                            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: currentSlide)
                            .onTapGesture {
                                HapticFeedback.selection()
                                jumpToSlide(slide)
                            }
                    }
                }
                .padding(.vertical, 10)

                bottomCTABar
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("BT 外设 Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .onDisappear {
                recenterTask?.cancel()
                recenterTask = nil
            }
        }
    }

    @ViewBuilder
    private func slideView(for slide: ProUpgradeSlide) -> some View {
        switch slide {
        case .whiteboardAndOverlay:
            whiteboardAndOverlaySlide
        case .agentCustomPanels:
            agentCustomPanelsSlide
        case .smoothTrackpad:
            smoothTrackpadSlide
        case .audioBridge:
            audioBridgeSlide
        case .clipboardAndMedia:
            clipboardAndMediaSlide
        case .comparison:
            comparisonSlide
        }
    }

    /// Keeps swiping seamless in both directions forever by silently recentering back to the
    /// middle ring after the native paging deceleration finishes (zero visual jump or flicker).
    private func scheduleSilentRecenterIfNeeded(for slot: Int) {
        recenterTask?.cancel()
        let count = Self.slideCount
        let middleStart = Self.middleRingOffset
        let middleEnd = middleStart + count
        guard slot < middleStart || slot >= middleEnd else { return }

        let target = middleStart + (((slot % count) + count) % count)
        recenterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled, virtualIndex == slot else { return }
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                virtualIndex = target
            }
        }
    }

    private func jumpToSlide(_ slide: ProUpgradeSlide) {
        recenterTask?.cancel()
        let count = Self.slideCount
        let currentLogical = currentSlide.rawValue
        let delta = slide.rawValue - currentLogical
        let candidate = virtualIndex + delta
        let target: Int
        if candidate >= count && candidate < Self.totalVirtualSlots - count {
            target = candidate
        } else {
            target = Self.middleRingOffset + slide.rawValue
        }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
            virtualIndex = target
        }
    }

    // MARK: - Slide 1: 「灵感白板」& Live Laser / Screen Annotation Studio

    private var whiteboardAndOverlaySlide: some View {
        showcaseCard(
            badge: AppL10n.tr("灵感白板 · 单窗口抓屏 · 激光批注"),
            title: AppL10n.tr("手绘白板与电脑实时批注工作室"),
            subtitle: AppL10n.tr("专为汇报演示、远程协作与 AI Agent 视觉沟通打造：抓电脑指定 App 窗口或手绘草图，16 工具精准标注后一键自动粘贴至电脑。"),
            accent: .indigo,
            bullets: [
                ("scribble.variable", AppL10n.tr("灵感白板支持 5 种底图（空白/点阵/横线/黑板、电脑整屏、指定 App 窗口、相册、拍照）与裁剪旋转")),
                ("number.circle.fill", AppL10n.tr("升级版共享矢量画板：双向箭头、①②③ 编号图钉、气泡备注、马赛克、高亮聚光框与一键自动粘贴")),
                ("flashlight.on.fill", AppL10n.tr("全屏 120Hz 演示激光笔、聚光灯与 10× 实时桌面镜像矢量批注（Mac & Windows 均支持）"))
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.indigo.opacity(0.22), Color.blue.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                HStack(spacing: 10) {
                    miniFeaturePill(icon: "scribble.variable", label: AppL10n.tr("灵感白板"), color: .indigo)
                    miniFeaturePill(icon: "macwindow.on.rectangle", label: AppL10n.tr("单窗口抓屏"), color: .blue)
                    miniFeaturePill(icon: "number.circle.fill", label: AppL10n.tr("编号批注"), color: .orange)
                    miniFeaturePill(icon: "flashlight.on.fill", label: AppL10n.tr("激光笔"), color: .red)
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 2: AI Agent Custom Themed Panels & App Auto-Switch

    private var agentCustomPanelsSlide: some View {
        showcaseCard(
            badge: AppL10n.tr("本地 HTTP API · 1:1 视觉预览 · 零云端存储"),
            title: AppL10n.tr("让 AI Agent 帮你定制专属主题面板"),
            subtitle: AppL10n.tr("一句话让 Cursor / Copilot / Claude 为你的 iPhone / iPad 生成 IP 主题壁纸、微质感按钮、透明图标与多步宏，并随电脑前台应用自动切换。"),
            accent: .purple,
            bullets: [
                ("wand.and.stars", AppL10n.tr("Mac & Windows 伴侣内置默认关闭的本地网关（127.0.0.1），手机端可一键遥控开关")),
                ("photo.artframe", AppL10n.tr("支持主题壁纸、6 种微质感按钮、透明 PNG 图标与 1:1 PNG 视觉预渲染自检")),
                ("app.badge.checkmark.fill", AppL10n.tr("应用感知自动切换控制面，配合电脑前台软件瞬切专属布局；删改强制手机授权确认"))
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.purple.opacity(0.22), Color.pink.opacity(0.15)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        metricBadge(value: AppL10n.tr("IP 换肤"), label: AppL10n.tr("壁纸与微质感"), color: .purple)
                        metricBadge(value: "1:1 PNG", label: AppL10n.tr("Agent 预览"), color: .indigo)
                        metricBadge(value: AppL10n.tr("应用联动"), label: AppL10n.tr("自动切面板"), color: .pink)
                    }
                    HStack(spacing: 6) {
                        Image(systemName: "lock.shield.fill")
                        Text("配置仅存于本机设备 · 敏感删除强制手机弹窗确认")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 3: Mac & Windows Dual-Platform 120Hz Companion & Full System IME / Voice Input

    private var smoothTrackpadSlide: some View {
        showcaseCard(
            badge: AppL10n.tr("Mac & Windows 双伴侣 · USB / Wi-Fi / AWDL"),
            title: AppL10n.tr("120Hz 原生触控与全语种语音直输"),
            subtitle: AppL10n.tr("突破标准蓝牙 HID 的英文键位与轮询率限制，Mac 与 Windows 伴侣通过端到端加密通道带来原生触控板手感与完整系统输入法直输。"),
            accent: .cyan,
            bullets: [
                ("character.bubble.fill", AppL10n.tr("直接用 iPhone 多语言系统输入法、手写、Emoji 与语音听写实时打字到 Mac / Windows 光标处")),
                ("hand.draw.fill", AppL10n.tr("120Hz 原生惯性滚动、连续双指捏合与飞鼠屏幕边缘校准，支持 USB / Wi-Fi / AWDL 三波优选")),
                ("person.2.wave.2.fill", AppL10n.tr("支持 iPhone + iPad 多设备并发会话隔离与密码框安全兜底，断网秒切纯蓝牙零卡键"))
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.cyan.opacity(0.22), Color.blue.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        metricBadge(value: "120 Hz", label: AppL10n.tr("原生触控"), color: .cyan)
                        metricBadge(value: AppL10n.tr("系统输入法/语音"), label: AppL10n.tr("毫秒直输"), color: .blue)
                        metricBadge(value: AppL10n.tr("双端支持"), label: "Mac & Win", color: .indigo)
                    }
                    HStack(spacing: 6) {
                        Image(systemName: "cable.connector")
                        Image(systemName: "wifi")
                        Image(systemName: "dot.radiowaves.left.and.right")
                        Text("TLS 1.3 加密 · 跨版本协议平滑兼容")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 4: Full-Duplex Wireless Headset & Mic + Dynamic Island

    private var audioBridgeSlide: some View {
        showcaseCard(
            badge: AppL10n.tr("桌面统一授权 · Opus 160k · 灵动岛"),
            title: AppL10n.tr("手机与 AirPods 变身电脑无线耳麦"),
            subtitle: AppL10n.tr("桌面端一键开启「允许手机端接管麦克风与音频输出」，手机按需开关无线听音与无线麦克风，多设备独占防冲突。"),
            accent: .teal,
            bullets: [
                ("headphones", AppL10n.tr("支持 Mac 免驱 Process Tap / 虚拟耳麦驱动，以及 Windows 免驱 WASAPI Loopback 与单应用混音台")),
                ("waveform.circle.fill", AppL10n.tr("Opus 48kHz 160kbps 抗抖动与 PCM16 无损双编码，支持后台保活与灵动岛实时状态指示")),
                ("arrow.counterclockwise.circle.fill", AppL10n.tr("断线 7 秒自动恢复桌面原默认声卡，关闭桌面总开关立即停流还原，零音频残留"))
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.teal.opacity(0.22), Color.green.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "airpodspro")
                            .foregroundStyle(.green)
                        Text("无线耳麦桥接中")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                        Image(systemName: "waveform")
                            .foregroundStyle(.teal)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.black.opacity(0.88)))

                    Text("支持灵动岛实时状态 · 听音与开麦独立按需接管")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 5: Bidirectional Clipboard, Camera OCR & Menu Bar File Drop

    private var clipboardAndMediaSlide: some View {
        showcaseCard(
            badge: AppL10n.tr("局域网高速直传 · 零压缩"),
            title: AppL10n.tr("双向剪贴板 · 拍照 OCR · 拖拽秒传文件"),
            subtitle: AppL10n.tr("手机拍完照或扫完文档自动贴进电脑输入框，电脑拖文件到顶部菜单栏伴侣图标即可秒传手机收件箱。"),
            accent: .orange,
            bullets: [
                ("doc.on.clipboard.fill", AppL10n.tr("按需双向手动收发剪贴板文字与高清图片，不后台偷读隐私剪贴板")),
                ("text.viewfinder", AppL10n.tr("手机拍照、录像、录音（.m4a）与端侧扫描 OCR 识字直传并自动粘贴到电脑")),
                ("tray.and.arrow.down.fill", AppL10n.tr("Mac 菜单栏图标与 Windows 伴侣主窗口支持拖拽文件直传至手机/iPad 收件箱"))
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.orange.opacity(0.20), Color.pink.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                HStack(spacing: 10) {
                    miniFeaturePill(icon: "doc.on.clipboard.fill", label: AppL10n.tr("双向剪贴板"), color: .blue)
                    miniFeaturePill(icon: "camera.fill", label: AppL10n.tr("拍照直贴"), color: .orange)
                    miniFeaturePill(icon: "text.viewfinder", label: AppL10n.tr("扫描 OCR"), color: .indigo)
                    miniFeaturePill(icon: "tray.and.arrow.down.fill", label: AppL10n.tr("拖拽快传"), color: .purple)
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 6: Open Edition vs Pro Edition Comparison

    private var comparisonSlide: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [Self.proChampagne, Self.proGold], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 40, height: 40)
                        Image(systemName: "crown.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.black.opacity(0.82))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("开源版 vs BT 外设 Pro")
                            .font(.headline.weight(.bold))
                        Text("开源版永久免费纯蓝牙 · Pro 版解锁伴侣与 AI 面板全家桶")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 0) {
                    comparisonRow(AppL10n.tr("核心功能"), open: AppL10n.tr("BT 外设"), pro: AppL10n.tr("BT 外设 Pro"), isHeader: true)
                    Divider()
                    comparisonRow(AppL10n.tr("纯蓝牙键鼠 / 飞鼠 / 影音演示 / 5 套游戏手柄"), open: "✓", pro: "✓")
                    Divider()
                    comparisonRow(AppL10n.tr("自定义面板 / 子面板 / 跨系统分组 / 深浅色适配"), open: "✓", pro: "✓")
                    Divider()
                    comparisonRow(AppL10n.tr("灵感白板 + 电脑整屏/单窗口抓取与 16 工具批注"), open: "—", pro: AppL10n.tr("★ 专属"))
                    Divider()
                    comparisonRow(AppL10n.tr("AI Agent 定制 IP 主题壁纸面板 & 应用自动切换"), open: "—", pro: AppL10n.tr("★ 专属"))
                    Divider()
                    comparisonRow(AppL10n.tr("Mac & Win 120Hz 伴侣 / 全语种语音直输 / 飞鼠校准"), open: "—", pro: AppL10n.tr("★ 专属"))
                    Divider()
                    comparisonRow(AppL10n.tr("120Hz 演示激光笔 / 聚光灯 / 实时桌面屏幕批注"), open: "—", pro: AppL10n.tr("★ 专属"))
                    Divider()
                    comparisonRow(AppL10n.tr("全双工无线耳麦（Opus / 免驱听音）+ 灵动岛"), open: "—", pro: AppL10n.tr("★ 专属"))
                    Divider()
                    comparisonRow(AppL10n.tr("双向剪贴板 / 拍照 OCR / 菜单栏拖拽传文件"), open: "—", pro: AppL10n.tr("★ 专属"))
                }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(uiColor: .secondarySystemGroupedBackground)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Self.proGold.opacity(0.32), lineWidth: 1))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Reusable Slide Template & Bottom CTA

    private func showcaseCard<Illustration: View>(
        badge: String,
        title: String,
        subtitle: String,
        accent: Color,
        bullets: [(String, String)],
        @ViewBuilder illustration: () -> Illustration
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                illustration()

                Text(badge)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent.opacity(0.15)))
                    .foregroundStyle(accent)

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.title3.weight(.bold))
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(bullets.enumerated()), id: \.offset) { _, bullet in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: bullet.0)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(accent)
                                .frame(width: 22)
                            Text(bullet.1)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    private func metricBadge(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(uiColor: .secondarySystemGroupedBackground)))
    }

    private func miniFeaturePill(icon: String, label: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(uiColor: .secondarySystemGroupedBackground)))
    }

    private func comparisonRow(_ feature: String, open: String, pro: String, isHeader: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(feature)
                .font(isHeader ? .caption.weight(.bold) : .caption)
                .foregroundStyle(isHeader ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(open)
                .font(isHeader ? .caption2.weight(.bold) : .caption.weight(.semibold))
                .foregroundStyle(open == "✓" ? .green : .secondary)
                .frame(width: 58, alignment: .center)
            Text(pro)
                .font(isHeader ? .caption2.weight(.bold) : .caption.weight(.bold))
                .foregroundStyle(pro.contains("★") ? Self.proGold : (pro == "✓" ? .green : .primary))
                .frame(width: 72, alignment: .center)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isHeader ? 9 : 10)
        .background(isHeader ? Color(uiColor: .tertiarySystemFill).opacity(0.6) : Color.clear)
    }

    private var bottomCTABar: some View {
        let isProInstalled = UIApplication.shared.canOpenURL(ProEditionLinks.installedProAppURL)
        return VStack(spacing: 6) {
            Button {
                HapticFeedback.medium()
                if isProInstalled {
                    openURL(ProEditionLinks.installedProAppURL)
                } else {
                    openURL(ProEditionLinks.proLandingURL)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isProInstalled ? "arrow.up.forward.app.fill" : "crown.fill")
                        .font(.subheadline.weight(.bold))
                    Text(isProInstalled ? AppL10n.tr("打开已安装的 BT 外设 Pro") : AppL10n.tr("获取 BT 外设 Pro"))
                        .font(.subheadline.weight(.bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Self.proChampagne, Self.proGold],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
                .foregroundStyle(.black.opacity(0.86))
            }
            .buttonStyle(.plain)

            Text("当前为 GPL-3.0 开源纯蓝牙版 · Pro 版由独立开发者维护，升级即支持持续开发")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Divider() }
    }
}
