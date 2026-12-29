import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI
import UIKit

/// Rounded color-coded icon badge shared by Settings categories and iPad Control Center sidebar.
struct SettingsCategoryIconBadge: View {
    let symbol: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color.opacity(0.16))
                .frame(width: 30, height: 30)
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}

/// Root Settings view mirroring Pro's clean 1-screen Quick Feel Hero + 3 color-coded hardware engine subpages
/// + unified General & Diagnostics hub (strictly pure-BLE, zero Companion / Agent clutter).
struct SettingsView: View {
    var embeddedInSheet: Bool = false
    var onOpenProShowcase: ((ProUpgradeSlide) -> Void)? = nil

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var panelStore: ModularPanelStore
    @EnvironmentObject private var updateManager: AppUpdateManager
    @EnvironmentObject private var languageManager: AppLanguageManager

    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.hapticsEnabled) private var hapticsEnabled = AppSettingsDefault.hapticsEnabled
    @AppStorage(AppSettingsKey.threeFingerDragEnabled) private var threeFingerDragEnabled = AppSettingsDefault.threeFingerDragEnabled
    @AppStorage(AppSettingsKey.keyboardInputStyle) private var keyboardInputStyleRaw = AppSettingsDefault.keyboardInputStyle
    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var airMouseShakeRecenter = AppSettingsDefault.airMouseShakeRecenter
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var gamepadMotionModeRaw = AppSettingsDefault.gamepadMotionMode
    @AppStorage(AppSettingsKey.gamepadRumbleEnabled) private var gamepadRumbleEnabled = AppSettingsDefault.gamepadRumbleEnabled

    @State private var localProSlide: ProUpgradeSlide?

    private var trackpadSummary: String {
        let kbStyle = KeyboardInputStyle(rawValue: keyboardInputStyleRaw)?.title ?? AppL10n.tr("实体键盘")
        return "\(threeFingerDragEnabled ? AppL10n.tr("三指拖放开") : AppL10n.tr("三指拖放关")) · \(kbStyle)"
    }

    private var airMouseSummary: String {
        let mode = AirMouseTrackingMode(rawValue: airMouseModeRaw)?.shortTitle ?? AppL10n.tr("绝对指向")
        return "\(mode) · \(airMouseShakeRecenter ? AppL10n.tr("晃动回中开") : AppL10n.tr("晃动回中关"))"
    }

    private var gamepadSummary: String {
        let motion = GamepadMotionMode(rawValue: gamepadMotionModeRaw)?.shortLabel ?? AppL10n.tr("体感关")
        return "\(motion) · \(gamepadRumbleEnabled ? AppL10n.tr("双马达震动开") : AppL10n.tr("震动关"))"
    }

    private var healthIsOK: Bool {
        controller.bluetoothState == .poweredOn
    }

    var body: some View {
        if embeddedInSheet {
            settingsList
        } else {
            NavigationStack {
                settingsList
                    .navigationTitle("设置")
            }
        }
    }

    private var settingsList: some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        let champagne = Color(red: 0.95, green: 0.83, blue: 0.56)

        return List {
            if updateManager.hasUnignoredUpdate {
                Section {
                    AppUpdateBannerCard()
                }
            }

            // 0. Refreshed Pro Discovery Hero
            Section {
                Button {
                    HapticFeedback.selection()
                    if let onOpenProShowcase {
                        onOpenProShowcase(.whiteboardAndOverlay)
                    } else {
                        localProSlide = .whiteboardAndOverlay
                    }
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(LinearGradient(colors: [champagne, gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 38, height: 38)
                            Image(systemName: "crown.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.black.opacity(0.82))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("探索 BT 外设 Pro")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Text("灵感白板、AI Agent 主题面板、Mac/Win 120Hz 伴侣与无线耳麦")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        Spacer(minLength: 4)

                        Text("查看")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(gold.opacity(0.18)))
                            .foregroundStyle(gold)
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
            }

            // 1. Quick Feel Hero (Top 3 daily controls right on Screen 1)
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("光标移动速度", systemImage: "cursorarrow.motionlines")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text(String(format: "%.1fx", cursorSensitivity))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    Slider(value: $cursorSensitivity, in: AppSettingsDefault.cursorSensitivityRange, step: 0.1)
                }
                .padding(.vertical, 2)

                Toggle(isOn: $naturalScrolling) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("自然滚动方向")
                        Text("手指滑动方向与页面内容一致")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle("按键触觉反馈", isOn: $hapticsEnabled)

                Picker(selection: $languageManager.selectedLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeDisplayName).tag(lang)
                    }
                } label: {
                    Label("应用语言", systemImage: "globe")
                }
            } header: {
                Text("常用手感")
            }

            // 2. Three Color-Coded Pure-BLE Hardware Engine Subpages
            Section {
                NavigationLink {
                    TrackpadKeyboardSettingsView()
                } label: {
                    categoryRow(
                        title: AppL10n.tr("触控板与键盘"),
                        subtitle: trackpadSummary,
                        icon: "hand.draw.fill",
                        color: .blue
                    )
                }

                NavigationLink {
                    AirMouseSettingsView()
                } label: {
                    categoryRow(
                        title: AppL10n.tr("飞行空鼠"),
                        subtitle: airMouseSummary,
                        icon: "scope",
                        color: .cyan
                    )
                }

                NavigationLink {
                    GamepadSettingsView()
                } label: {
                    categoryRow(
                        title: AppL10n.tr("游戏手柄"),
                        subtitle: gamepadSummary,
                        icon: "gamecontroller.fill",
                        color: .green
                    )
                }
            } header: {
                Text("输入引擎")
            }

            // 3. Unified General & BLE Diagnostics Hub
            Section {
                NavigationLink {
                    GeneralAndDiagnosticsView(onOpenProShowcase: { slide in
                        if let onOpenProShowcase {
                            onOpenProShowcase(slide)
                        } else {
                            localProSlide = slide
                        }
                    })
                } label: {
                    HStack(spacing: 12) {
                        SettingsCategoryIconBadge(symbol: "waveform.path.ecg", color: .gray)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("通用与诊断")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("自动重连 · BLE 协议诊断 · 软件更新")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if updateManager.hasUnignoredUpdate {
                            Text("有新版本")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                                .foregroundStyle(Color.accentColor)
                        } else {
                            Text(healthIsOK ? AppL10n.tr("正常") : AppL10n.tr("需检查"))
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill((healthIsOK ? Color.green : Color.orange).opacity(0.14)))
                                .foregroundStyle(healthIsOK ? .green : .orange)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .sheet(item: $localProSlide) { slide in
            ProUpgradeShowcaseSheet(initialSlide: slide)
        }
    }

    private func categoryRow(title: String, subtitle: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            SettingsCategoryIconBadge(symbol: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Subpage 1: Trackpad & Keyboard

struct TrackpadKeyboardSettingsView: View {
    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.scrollSensitivity) private var scrollSensitivity = AppSettingsDefault.scrollSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.threeFingerDragEnabled) private var threeFingerDragEnabled = AppSettingsDefault.threeFingerDragEnabled
    @AppStorage(AppSettingsKey.fourFingerGesturesEnabled) private var fourFingerGesturesEnabled = AppSettingsDefault.fourFingerGesturesEnabled
    @AppStorage(AppSettingsKey.pinchToZoomEnabled) private var pinchToZoomEnabled = AppSettingsDefault.pinchToZoomEnabled
    @AppStorage(AppSettingsKey.keyboardInputStyle) private var keyboardInputStyleRaw = AppSettingsDefault.keyboardInputStyle
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    var body: some View {
        Form {
            Section("触控板手感与手势") {
                VStack(alignment: .leading) {
                    HStack {
                        Text("光标灵敏度")
                        Spacer()
                        Text(String(format: "%.1fx", cursorSensitivity))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $cursorSensitivity, in: AppSettingsDefault.cursorSensitivityRange, step: 0.1)
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("滚轮灵敏度")
                        Spacer()
                        Text(String(format: "%.1fx", scrollSensitivity))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $scrollSensitivity, in: AppSettingsDefault.scrollSensitivityRange, step: 0.1)
                }

                Toggle("自然滚动方向", isOn: $naturalScrolling)
                Toggle("三指拖放（类似 macOS 触控板）", isOn: $threeFingerDragEnabled)
                Toggle(
                    threeFingerDragEnabled
                        ? AppL10n.tr("四指滑动（依设备类型执行快捷操作）")
                        : AppL10n.tr("三/四指滑动（依设备类型执行快捷操作）"),
                    isOn: $fourFingerGesturesEnabled
                )
                Toggle("双指捏合缩放（放大 / 缩小）", isOn: $pinchToZoomEnabled)
            }

            Section {
                Picker("默认键盘样式", selection: $keyboardInputStyleRaw) {
                    ForEach(KeyboardInputStyle.allCases) { style in
                        Text(style.settingsTitle).tag(style.rawValue)
                    }
                }

                Picker("默认设备类型", selection: $shortcutPlatformRaw) {
                    ForEach(HostDeviceType.allCases) { deviceType in
                        Text(deviceType.displayName).tag(deviceType.rawValue)
                    }
                }
            } header: {
                Text("键盘与默认设备类型")
            } footer: {
                Text("已配对主机可在「我的设备」详情页单独指定系统类型，此处仅作未识别时的默认项。")
            }
        }
        .navigationTitle("触控板与键盘")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage 2: Air Mouse

struct AirMouseSettingsView: View {
    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseHorizontalFOV) private var airMouseHorizontalFOV = AppSettingsDefault.airMouseHorizontalFOV
    @AppStorage(AppSettingsKey.airMouseRelativeSensitivity) private var airMouseRelativeSensitivity = AppSettingsDefault.airMouseRelativeSensitivity
    @AppStorage(AppSettingsKey.airMouseSmoothing) private var airMouseSmoothing = AppSettingsDefault.airMouseSmoothing
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var airMouseShakeRecenter = AppSettingsDefault.airMouseShakeRecenter
    @AppStorage(AppSettingsKey.airMouseHoldToAim) private var airMouseHoldToAim = AppSettingsDefault.airMouseHoldToAim

    var body: some View {
        Form {
            Section {
                Picker("默认空鼠模式", selection: $airMouseModeRaw) {
                    ForEach(AirMouseTrackingMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("绝对指向视场角（单侧摆幅）")
                        Spacer()
                        Text("±\(Int((airMouseHorizontalFOV * 0.5).rounded()))°")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $airMouseHorizontalFOV, in: AppSettingsDefault.airMouseHorizontalFOVRange, step: 2)
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("相对空鼠灵敏度")
                        Spacer()
                        Text(String(format: "%.1fx", airMouseRelativeSensitivity))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $airMouseRelativeSensitivity, in: AppSettingsDefault.airMouseRelativeSensitivityRange, step: 0.1)
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("1€ 防抖平滑强度")
                        Spacer()
                        Text(String(format: "%.1f", airMouseSmoothing))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $airMouseSmoothing, in: AppSettingsDefault.airMouseSmoothingRange, step: 0.1)
                }

                Toggle("大幅晃动手机自动回中校准", isOn: $airMouseShakeRecenter)
                Toggle("按住屏幕按键才启用光标追踪", isOn: $airMouseHoldToAim)
            } header: {
                Text("陀螺仪飞行空鼠")
            } footer: {
                Text("连接 Mac / Windows 时自动支持「指哪打哪 · 绝对」指向；连接 iPad / Android 时自动使用「多屏 · 相对」模式。")
            }
        }
        .navigationTitle("飞行空鼠")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage 3: Gamepad

struct GamepadSettingsView: View {
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var gamepadMotionModeRaw = AppSettingsDefault.gamepadMotionMode
    @AppStorage(AppSettingsKey.gamepadMotionSensitivity) private var gamepadMotionSensitivity = AppSettingsDefault.gamepadMotionSensitivity
    @AppStorage(AppSettingsKey.gamepadGyroOnlyWhenAiming) private var gamepadGyroOnlyWhenAiming = AppSettingsDefault.gamepadGyroOnlyWhenAiming
    @AppStorage(AppSettingsKey.gamepadRumbleEnabled) private var gamepadRumbleEnabled = AppSettingsDefault.gamepadRumbleEnabled

    var body: some View {
        Form {
            Section("体感与双马达震动") {
                Picker("体感模式", selection: $gamepadMotionModeRaw) {
                    ForEach(GamepadMotionMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("体感灵敏度")
                        Spacer()
                        Text(String(format: "%.1fx", gamepadMotionSensitivity))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $gamepadMotionSensitivity, in: 0.4...2.2, step: 0.1)
                }

                Toggle("陀螺仪仅在按住 LT/ZL 瞄准时生效", isOn: $gamepadGyroOnlyWhenAiming)
                Toggle("双马达震动与机械触觉反馈", isOn: $gamepadRumbleEnabled)

                Button {
                    GamepadHapticsEngine.shared.playTestRumble()
                } label: {
                    Label("测试双马达震动（Taptic Engine）", systemImage: "waveform.path")
                }
                .disabled(!gamepadRumbleEnabled)
            }
        }
        .navigationTitle("游戏手柄")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Subpage 4: General, Compatibility & BLE Diagnostics

struct GeneralAndDiagnosticsView: View {
    var onOpenProShowcase: ((ProUpgradeSlide) -> Void)? = nil

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var panelStore: ModularPanelStore
    @EnvironmentObject private var languageManager: AppLanguageManager

    @AppStorage(AppSettingsKey.autoAdvertise) private var autoReconnectOnLaunch = AppSettingsDefault.autoAdvertise
    @AppStorage(AppSettingsKey.strictKeyboardMouseOnly) private var strictKeyboardMouseOnly = AppSettingsDefault.strictKeyboardMouseOnly
    @AppStorage(AppSettingsKey.fabDockEdge) private var fabDockEdge = AppSettingsDefault.fabDockEdge
    @AppStorage(AppSettingsKey.fabEdgeFraction) private var fabEdgeFraction = AppSettingsDefault.fabEdgeFraction

    @State private var showResetAllBuiltInAlert = false
    @State private var didResetAllBuiltInNotice = false
    @State private var showWindowsGuide = false

    var body: some View {
        Form {
            Section("连接与面板维护") {
                Toggle("启动时自动准备前台回连", isOn: $autoReconnectOnLaunch)

                Picker(selection: $languageManager.selectedLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeDisplayName).tag(lang)
                    }
                } label: {
                    Label("应用语言", systemImage: "globe")
                }

                Button {
                    HapticFeedback.selection()
                    fabDockEdge = AppSettingsDefault.fabDockEdge
                    fabEdgeFraction = AppSettingsDefault.fabEdgeFraction
                } label: {
                    Label("重置游戏手柄悬浮钮位置", systemImage: "arrow.up.right.square")
                }

                Button(role: .destructive) {
                    HapticFeedback.light()
                    showResetAllBuiltInAlert = true
                } label: {
                    HStack {
                        Label("恢复所有内置预设为出厂默认", systemImage: "arrow.counterclockwise")
                        Spacer()
                        if didResetAllBuiltInNotice {
                            Text("已恢复")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            Section {
                Toggle("极简纯键鼠兼容模式（不含媒体键）", isOn: $strictKeyboardMouseOnly)

                HStack {
                    Text("当前自动适配协议")
                    Spacer()
                    Text(controller.activeProfile.kind.shortName)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("上报电量")
                    Spacer()
                    Text("\(controller.batteryLevel)%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Button {
                    HapticFeedback.selection()
                    showWindowsGuide = true
                } label: {
                    Label("Windows 蓝牙断连自动唤醒助手指南", systemImage: "pc")
                }

                NavigationLink {
                    DiagnosticLogsView()
                } label: {
                    HStack {
                        Text("BLE HOGP 诊断日志")
                        Spacer()
                        Text("\(controller.diagnosticLogs.count)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("高级兼容与诊断")
            } footer: {
                Text("蓝牙协议会根据当前控制面与目标主机自动选择。仅在极少数 BIOS 或严格主机上才需开启极简纯键鼠模式。")
            }

            AppVersionAndUpdateSection(
                sectionTitle: AppL10n.tr("关于与软件更新"),
                appDisplayName: AppL10n.tr("BT 外设"),
                editionSubtitle: AppL10n.tr("GPL-3.0 开源纯蓝牙版")
            ) {
                if let onOpenProShowcase {
                    Button {
                        HapticFeedback.selection()
                        onOpenProShowcase(.comparison)
                    } label: {
                        Label("对比开源版与 BT 外设 Pro", systemImage: "crown.fill")
                    }
                }
            }
        }
        .navigationTitle("通用与诊断")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showWindowsGuide) {
            WindowsKeepAliveGuideSheet(mode: .recommended, hostDisplayName: nil)
                .environmentObject(controller)
        }
        .alert("恢复所有内置预设为出厂默认？", isPresented: $showResetAllBuiltInAlert) {
            Button("恢复出厂默认", role: .destructive) {
                HapticFeedback.medium()
                panelStore.resetAllBuiltInPresets()
                didResetAllBuiltInNotice = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将把所有系统内置面板还原为出厂布局；你创建的自定义面板完整保留。")
        }
    }
}

private struct DiagnosticLogsView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @State private var copied = false

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        List {
            if controller.diagnosticLogs.isEmpty {
                Text("暂无诊断日志")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(controller.diagnosticLogs.reversed()) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(entry.category)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                            Text(Self.timeFormatter.string(from: entry.timestamp))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(entry.message)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("诊断日志")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(copied ? AppL10n.tr("已复制") : AppL10n.tr("复制")) {
                    let dump = controller.diagnosticLogs
                        .map { "[\(Self.timeFormatter.string(from: $0.timestamp))] [\($0.category)] \($0.message)" }
                        .joined(separator: "\n")
                    UIPasteboard.general.string = dump
                    copied = true
                }
                .disabled(controller.diagnosticLogs.isEmpty)

                Button("清空", role: .destructive) {
                    controller.peripheral.clearDiagnosticLogs()
                    copied = false
                }
                .disabled(controller.diagnosticLogs.isEmpty)
            }
        }
    }
}
