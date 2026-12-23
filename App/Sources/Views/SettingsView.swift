import BLEHIDCore
import SwiftUI
import UIKit

struct SettingsView: View {
    var embeddedInSheet: Bool = false

    @EnvironmentObject private var controller: HIDDeviceController

    @AppStorage(AppSettingsKey.hidProfileKind) private var hidProfileKindRaw = AppSettingsDefault.hidProfileKind
    @AppStorage(AppSettingsKey.fabDockEdge) private var fabDockEdge = AppSettingsDefault.fabDockEdge
    @AppStorage(AppSettingsKey.fabEdgeFraction) private var fabEdgeFraction = AppSettingsDefault.fabEdgeFraction
    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.scrollSensitivity) private var scrollSensitivity = AppSettingsDefault.scrollSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.threeFingerDragEnabled) private var threeFingerDragEnabled = AppSettingsDefault.threeFingerDragEnabled
    @AppStorage(AppSettingsKey.fourFingerGesturesEnabled) private var fourFingerGesturesEnabled = AppSettingsDefault.fourFingerGesturesEnabled
    @AppStorage(AppSettingsKey.pinchToZoomEnabled) private var pinchToZoomEnabled = AppSettingsDefault.pinchToZoomEnabled
    @AppStorage(AppSettingsKey.keyboardInputStyle) private var keyboardInputStyleRaw = AppSettingsDefault.keyboardInputStyle
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform
    @AppStorage(AppSettingsKey.hapticsEnabled) private var hapticsEnabled = AppSettingsDefault.hapticsEnabled
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var gamepadMotionModeRaw = AppSettingsDefault.gamepadMotionMode
    @AppStorage(AppSettingsKey.gamepadMotionSensitivity) private var gamepadMotionSensitivity = AppSettingsDefault.gamepadMotionSensitivity
    @AppStorage(AppSettingsKey.gamepadGyroOnlyWhenAiming) private var gamepadGyroOnlyWhenAiming = AppSettingsDefault.gamepadGyroOnlyWhenAiming
    @AppStorage(AppSettingsKey.gamepadRumbleEnabled) private var gamepadRumbleEnabled = AppSettingsDefault.gamepadRumbleEnabled
    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseHorizontalFOV) private var airMouseHorizontalFOV = AppSettingsDefault.airMouseHorizontalFOV
    @AppStorage(AppSettingsKey.airMouseRelativeSensitivity) private var airMouseRelativeSensitivity = AppSettingsDefault.airMouseRelativeSensitivity
    @AppStorage(AppSettingsKey.airMouseSmoothing) private var airMouseSmoothing = AppSettingsDefault.airMouseSmoothing
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var airMouseShakeRecenter = AppSettingsDefault.airMouseShakeRecenter
    @AppStorage(AppSettingsKey.airMouseHoldToAim) private var airMouseHoldToAim = AppSettingsDefault.airMouseHoldToAim

    var body: some View {
        if embeddedInSheet {
            settingsForm
        } else {
            NavigationStack {
                settingsForm
                    .navigationTitle("设置")
            }
        }
    }

    private var settingsForm: some View {
        Form {
            Section {
                Picker("蓝牙外设形态", selection: $hidProfileKindRaw) {
                    ForEach(HIDDeviceProfileKind.allCases) { kind in
                        Text(kind.displayName).tag(kind.rawValue)
                    }
                }
                .onChange(of: hidProfileKindRaw) { _, newValue in
                    guard let kind = HIDDeviceProfileKind(rawValue: newValue) else { return }
                    controller.switchProfile(kind)
                }
            } header: {
                Text("蓝牙外设 Profile")
            } footer: {
                Text("默认「全平台键鼠与媒体」完美兼容 iPad、Mac、Windows 与 Linux；如需在 Mac/Win 上体验「绝对指哪打哪空鼠」，可切至「桌面增强」；进入游戏手柄时会自动切至无冲突的「纯游戏手柄」协议。")
            }

            Section("鼠标与触控板") {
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
                        ? "四指滑动（依设备类型执行快捷操作）"
                        : "三/四指滑动（依设备类型执行快捷操作）",
                    isOn: $fourFingerGesturesEnabled
                )
                Toggle("双指捏合缩放（放大 / 缩小）", isOn: $pinchToZoomEnabled)
            }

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
                Text("飞行键鼠 · 陀螺仪空鼠")
            } footer: {
                Text("「指哪打哪 · 绝对」使用 BLE HID Report ID 8（0..32767）绕过系统指针加速度，首次升级后需在主机端忽略并重新配对一次即可生效；多显示器场景可随时切至「多屏 · 相对」模式。")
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
                Text("键盘与设备类型")
            } footer: {
                Text("已连接主机会在「蓝牙连接 → 主机」识别并记住各自的设备类型（Mac / iPad / Windows / Android 平板 / Android 电视），切换主机时自动切换手势与快捷键；识别不准确时可手动选择，此处仅作未识别时的默认项。")
            }

            Section("游戏手柄 · 体感与震动") {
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

            Section("悬浮控制层与交互") {
                Button {
                    HapticFeedback.selection()
                    fabDockEdge = AppSettingsDefault.fabDockEdge
                    fabEdgeFraction = AppSettingsDefault.fabEdgeFraction
                } label: {
                    Label("重置悬浮按钮位置到右上角", systemImage: "arrow.up.right.square")
                }

                Toggle("按键触觉反馈", isOn: $hapticsEnabled)
            }

            Section("诊断与信息") {
                HStack {
                    Text("上报电量")
                    Spacer()
                    Text("\(controller.batteryLevel)%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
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
            }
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
                Button(copied ? "已复制" : "复制") {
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
