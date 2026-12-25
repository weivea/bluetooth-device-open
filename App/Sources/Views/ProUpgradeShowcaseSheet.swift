import SwiftUI
import UIKit

/// Slide anchor inside the Open Edition's Pro upgrade carousel (`ProUpgradeShowcaseSheet`).
/// Different feature hooks across the app open the carousel directly at the most relevant slide.
enum ProUpgradeSlide: Int, CaseIterable, Identifiable, Hashable {
    case smoothTrackpad = 0
    case directChineseTyping = 1
    case audioBridge = 2
    case clipboardAndMedia = 3
    case comparison = 4

    var id: Int { rawValue }
}

/// Centralized Pro edition deep-link / App Store endpoints for easy release configuration.
enum ProEditionLinks {
    /// Launches `BT 外设 Pro` directly if already installed on this iPhone / iPad.
    static let installedProAppURL = URL(string: "btdevices://")!
    /// Fallback web / App Store landing URL (replace with final App Store URL upon App Store submission).
    static let proLandingURL = URL(string: "https://github.com/weivea/bluetooth-device-open#pro-edition")!
}

/// Interactive horizontal paged carousel showcasing `BT 外设 Pro` capabilities from the GPL-3.0 Open Edition.
struct ProUpgradeShowcaseSheet: View {
    let initialSlide: ProUpgradeSlide
    let triggeredFeatureName: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var currentSlide: ProUpgradeSlide

    init(initialSlide: ProUpgradeSlide = .smoothTrackpad, triggeredFeatureName: String? = nil) {
        self.initialSlide = initialSlide
        self.triggeredFeatureName = triggeredFeatureName
        _currentSlide = State(initialValue: initialSlide)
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
                        Text("「\(triggeredFeatureName)」为 BT 外设 Pro 专属伴侣能力")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Self.proGold.opacity(0.15)))
                    .padding(.top, 8)
                }

                // Interactive swipeable Pro carousel
                TabView(selection: $currentSlide) {
                    smoothTrackpadSlide
                        .tag(ProUpgradeSlide.smoothTrackpad)
                    directChineseTypingSlide
                        .tag(ProUpgradeSlide.directChineseTyping)
                    audioBridgeSlide
                        .tag(ProUpgradeSlide.audioBridge)
                    clipboardAndMediaSlide
                        .tag(ProUpgradeSlide.clipboardAndMedia)
                    comparisonSlide
                        .tag(ProUpgradeSlide.comparison)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.32, dampingFraction: 0.86), value: currentSlide)

                // Custom clickable pill page indicators + quick jump
                HStack(spacing: 7) {
                    ForEach(ProUpgradeSlide.allCases) { slide in
                        let isActive = (slide == currentSlide)
                        Capsule()
                            .fill(isActive ? Self.proGold : Color.secondary.opacity(0.28))
                            .frame(width: isActive ? 22 : 7, height: 7)
                            .onTapGesture {
                                HapticFeedback.selection()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    currentSlide = slide
                                }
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
        }
    }

    // MARK: - Slide 1: 120Hz Native Trackpad & Air Mouse Calibration

    private var smoothTrackpadSlide: some View {
        showcaseCard(
            badge: "USB / Wi-Fi / AWDL · <2ms",
            title: "120Hz 原生触控与飞鼠校准",
            subtitle: "突破纯蓝牙轮询速率限制，连上电脑伴侣即刻获得接近 MacBook 玻璃触控板的丝滑手感。",
            accent: .cyan,
            bullets: [
                ("hand.draw.fill", "原生级惯性滚动与双指无级连续捏合缩放"),
                ("scope", "飞行键鼠支持屏幕边缘自动校准，指哪打哪零偏移"),
                ("bolt.horizontal.fill", "支持 USB 有线 / Wi-Fi / Apple AWDL 自动优选，断网秒回纯蓝牙")
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.cyan.opacity(0.22), Color.indigo.opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 10) {
                    HStack(spacing: 16) {
                        metricBadge(value: "120 Hz", label: "触控采样", color: .cyan)
                        metricBadge(value: "< 2 ms", label: "超低延迟", color: .blue)
                        metricBadge(value: "无级缩放", label: "原生手势", color: .indigo)
                    }
                    HStack(spacing: 6) {
                        Image(systemName: "cable.connector")
                        Image(systemName: "wifi")
                        Image(systemName: "dot.radiowaves.left.and.right")
                        Text("USB · Wi-Fi · AWDL 自动无感切换")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 2: Direct Chinese & Voice Dictation

    private var directChineseTypingSlide: some View {
        showcaseCard(
            badge: "告别英文键位限制",
            title: "中文与语音听写毫秒直输",
            subtitle: "标准蓝牙键盘受限于 HID 扫描码只能发送英文字母；Pro 伴侣让你直接用手机中文输入法与语音听写打字到电脑。",
            accent: .blue,
            bullets: [
                ("character.bubble.fill", "原生支持拼音、五笔、手写、Emoji 与中文标点直出"),
                ("mic.badge.plus", "直接调用 iPhone 语音听写，边说边实时输入到电脑文档"),
                ("lock.shield.fill", "遇电脑密码框自动保护并切换纯蓝牙安全键位")
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.blue.opacity(0.20), Color.purple.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Text("你好，直接输入中文与语音 🚀")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground)))
                    }
                    HStack(spacing: 8) {
                        Label("手机输入", systemImage: "iphone")
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.blue)
                        Label("电脑光标实时上屏", systemImage: "laptopcomputer")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 3: Full-Duplex Wireless Headset & Mic + Live Activity

    private var audioBridgeSlide: some View {
        showcaseCard(
            badge: "Opus 160k · 免驱动听音 · 灵动岛",
            title: "手机与 AirPods 变身电脑耳麦",
            subtitle: "无需频繁在电脑和手机间来回切换蓝牙耳机，电脑声音直传手机耳机，手机麦克风反向回传开会语音。",
            accent: .teal,
            bullets: [
                ("headphones", "全双工耳麦桥接 + 免装驱动 Process Tap 听音 + Opus 160kbps 省流抗抖"),
                ("waveform.circle.fill", "支持自适应抗抖动缓冲、后台保活与灵动岛实时状态指示"),
                ("mic.slash.fill", "一键麦克风静音，手机端即刻调控电脑听感")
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
                    // Mini Dynamic Island visual preview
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

                    Text("支持灵动岛实时状态指示 · 后台播放不中断")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 4: Clipboard, Camera OCR, Voice Memo & File Transfer

    private var clipboardAndMediaSlide: some View {
        showcaseCard(
            badge: "跨设备演示与生产力套件",
            title: "激光笔批注 · 应用感知 · 双向传文件",
            subtitle: "把 iPhone 升级为电脑的演示激光笔、实时桌面矢量批注白板、应用联动副屏与双向隔空传输中心。",
            accent: .purple,
            bullets: [
                ("flashlight.on.fill", "全屏演示激光点、可滑调聚光灯与实时桌面 10× 缩放矢量屏幕批注"),
                ("app.badge.checkmark.fill", "应用感知自动切换控制面板，配合电脑前台窗口瞬切预设"),
                ("tray.and.arrow.down.fill", "Mac 菜单栏拖文件秒传手机收件箱，支持双向剪贴板、拍照 OCR 与录音")
            ]
        ) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.purple.opacity(0.20), Color.pink.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                HStack(spacing: 10) {
                    miniFeaturePill(icon: "flashlight.on.fill", label: "激光批注", color: .red)
                    miniFeaturePill(icon: "app.badge.checkmark.fill", label: "应用感知", color: .blue)
                    miniFeaturePill(icon: "tray.and.arrow.down.fill", label: "双向传文件", color: .purple)
                    miniFeaturePill(icon: "text.viewfinder", label: "OCR 识字", color: .indigo)
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 126)
        }
    }

    // MARK: - Slide 5: Open Edition vs Pro Edition Comparison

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
                        Text("开源版永久免费纯蓝牙 · Pro 版解锁伴侣全家桶")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 0) {
                    comparisonRow("核心功能", open: "BT 外设", pro: "BT 外设 Pro", isHeader: true)
                    Divider()
                    comparisonRow("纯蓝牙键鼠 / 飞鼠 / 影音演示", open: "✓", pro: "✓")
                    Divider()
                    comparisonRow("Xbox / Switch / Joy-Con / PSP 手柄", open: "✓", pro: "✓")
                    Divider()
                    comparisonRow("全组件自定义面板 / Taptic 旋钮 / iPad 适配", open: "✓", pro: "✓")
                    Divider()
                    comparisonRow("120Hz 原生触控板 & 飞鼠边缘校准", open: "—", pro: "★ 专属")
                    Divider()
                    comparisonRow("中文输入法 & 语音听写毫秒直输", open: "—", pro: "★ 专属")
                    Divider()
                    comparisonRow("演示激光笔 / 聚光灯 & 实时桌面矢量批注", open: "—", pro: "★ 专属")
                    Divider()
                    comparisonRow("应用感知自动切换面板", open: "—", pro: "★ 专属")
                    Divider()
                    comparisonRow("无线耳麦（Opus / 免驱动听音）+ 灵动岛", open: "—", pro: "★ 专属")
                    Divider()
                    comparisonRow("双向剪贴板 / 拍照 OCR / 菜单栏拖拽传文件", open: "—", pro: "★ 专属")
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
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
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
                    Text(isProInstalled ? "打开已安装的 BT 外设 Pro" : "获取 BT 外设 Pro")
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
