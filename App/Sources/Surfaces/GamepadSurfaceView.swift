import BLEHIDOpenCore
import SwiftUI
import UIKit

/// Full-screen physical-inspired BLE HID Gamepad surface supporting Xbox Series X|S,
/// Nintendo Switch (Dual Joy-Con), and PSP-3000 layouts with CoreMotion gyro/tilt
/// and CoreHaptics dual-motor rumble.
struct GamepadSurfaceView: View {
    var forcedPreset: GamepadPreset? = nil
    var activePanelTitle: String? = nil
    var availablePresets: [ModularPanelPreset] = []
    var activePresetID: String? = nil
    var onSelectPreset: ((String) -> Void)? = nil
    var onEditCustomPanel: (() -> Void)? = nil

    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var motion = GamepadMotionController()

    private var isDark: Bool { colorScheme == .dark }
    private var canvasBackground: Color { isDark ? Self.shellDark : Color(uiColor: .systemGroupedBackground) }
    private var hardwareInk: Color { isDark ? .white : .primary }
    private var hardwareSecondaryInk: Color { isDark ? Color.white.opacity(0.72) : .secondary }
    private var hardwareControlFill: Color { isDark ? Color.white.opacity(0.11) : Color.primary.opacity(0.08) }
    private var hardwareSubtleFill: Color { isDark ? Color.white.opacity(0.08) : Color.primary.opacity(0.05) }
    private var hardwareBorderColor: Color { isDark ? Color.white.opacity(0.16) : Color.primary.opacity(0.14) }
    private var hardwareCapFill: Color { isDark ? Color(red: 0.10, green: 0.11, blue: 0.13) : Color(uiColor: .systemBackground) }

    @AppStorage(AppSettingsKey.gamepadPreset) private var presetRaw = AppSettingsDefault.gamepadPreset
    @AppStorage(AppSettingsKey.switchNativeABLayout) private var switchNativeAB = AppSettingsDefault.switchNativeABLayout
    @AppStorage(AppSettingsKey.joyConLeftStickAxisMode) private var joyConLeftAxisModeRaw = AppSettingsDefault.joyConLeftStickAxisMode
    @AppStorage(AppSettingsKey.joyConRightStickAxisMode) private var joyConRightAxisModeRaw = AppSettingsDefault.joyConRightStickAxisMode
    @AppStorage(AppSettingsKey.joyConRightStickChannel) private var joyConRightChannelRaw = AppSettingsDefault.joyConRightStickChannel
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var motionModeRaw = AppSettingsDefault.gamepadMotionMode
    @AppStorage(AppSettingsKey.gamepadMotionSensitivity) private var motionSensitivity = AppSettingsDefault.gamepadMotionSensitivity
    @AppStorage(AppSettingsKey.gamepadGyroOnlyWhenAiming) private var gyroOnlyWhenAiming = AppSettingsDefault.gamepadGyroOnlyWhenAiming
    @AppStorage(AppSettingsKey.gamepadRumbleEnabled) private var rumbleEnabled = AppSettingsDefault.gamepadRumbleEnabled

    private var preset: GamepadPreset {
        forcedPreset ?? (GamepadPreset(rawValue: presetRaw) ?? .xbox)
    }

    private var motionMode: GamepadMotionMode {
        GamepadMotionMode(rawValue: motionModeRaw) ?? .off
    }

    // Authentic hardware color palette
    private static let shellDark = Color(red: 0.08, green: 0.09, blue: 0.11)
    private static let shellElevated = Color(red: 0.14, green: 0.15, blue: 0.18)
    private static let xboxGreen = Color(red: 0.09, green: 0.65, blue: 0.14)
    private static let xboxYellow = Color(red: 0.96, green: 0.78, blue: 0.18)
    private static let xboxBlue = Color(red: 0.18, green: 0.56, blue: 0.98)
    private static let xboxRed = Color(red: 0.92, green: 0.24, blue: 0.22)
    private static let joyConBlue = Color(red: 0.04, green: 0.72, blue: 0.90)
    private static let joyConRed = Color(red: 0.99, green: 0.25, blue: 0.20)
    private static let pspSilver = Color(red: 0.74, green: 0.77, blue: 0.82)
    private static let pspTriangle = Color(red: 0.24, green: 0.85, blue: 0.62)
    private static let pspCircle = Color(red: 0.98, green: 0.36, blue: 0.36)
    private static let pspCross = Color(red: 0.34, green: 0.62, blue: 1.00)
    private static let pspSquare = Color(red: 0.96, green: 0.45, blue: 0.74)

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let allowsPortrait = preset.supportsBothOrientations
            ZStack {
                canvasBackground.ignoresSafeArea()

                if forcedPreset != nil && !isLandscape && !allowsPortrait {
                    landscapeOnlyWaitingOverlay
                } else {
                    Group {
                        switch preset {
                        case .xbox:
                            xboxControllerShell(size: geo.size, isLandscape: true)
                        case .nintendoSwitch:
                            switchControllerShell(size: geo.size, isLandscape: true)
                        case .joyConLeft:
                            joyConSingleControllerShell(size: geo.size, side: .left, isLandscape: isLandscape)
                        case .joyConRight:
                            joyConSingleControllerShell(size: geo.size, side: .right, isLandscape: isLandscape)
                        case .psp:
                            pspControllerShell(size: geo.size, isLandscape: true)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onAppear {
            motion.bind(controller: controller)
            GamepadHapticsEngine.shared.prepare()
            syncMotionConfiguration()
            if forcedPreset != nil {
                AppOrientationDelegate.apply(orientationLock: preset.supportsBothOrientations ? nil : .landscape)
            }
        }
        .onChange(of: motionModeRaw) { syncMotionConfiguration() }
        .onChange(of: motionSensitivity) { syncMotionConfiguration() }
        .onChange(of: gyroOnlyWhenAiming) { syncMotionConfiguration() }
        .onDisappear {
            motion.stop()
            GamepadHapticsEngine.shared.stopRumble()
            controller.resetGamepad()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                motion.stop()
                GamepadHapticsEngine.shared.stopRumble()
                controller.resetGamepad()
            } else {
                GamepadHapticsEngine.shared.prepare()
                syncMotionConfiguration()
            }
        }
    }

    private func syncMotionConfiguration() {
        motion.configure(
            mode: motionMode,
            sensitivity: motionSensitivity,
            onlyWhenAiming: gyroOnlyWhenAiming
        )
    }

    // MARK: - 1. Xbox Series X|S Physical Shell

    private func xboxControllerShell(size: CGSize, isLandscape: Bool) -> some View {
        ZStack {
            // Carbon Black in Dark Mode, Robot White in Light Mode
            RoundedRectangle(cornerRadius: isLandscape ? 32 : 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color(red: 0.13, green: 0.14, blue: 0.17), Color(red: 0.08, green: 0.09, blue: 0.11)]
                            : [Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.89, green: 0.91, blue: 0.95)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: isLandscape ? 32 : 24, style: .continuous)
                        .strokeBorder(hardwareBorderColor, lineWidth: 1)
                )
                .padding(4)

            if isLandscape {
                xboxLandscapeBody(size: size)
            } else {
                xboxPortraitBody(size: size)
            }
        }
    }

    private func xboxLandscapeBody(size: CGSize) -> some View {
        let isExpanded = size.height > 480
        let stickSize = min(isExpanded ? 154 : 108, max(84, size.height * (isExpanded ? 0.27 : 0.29)))
        let dpadSize = min(isExpanded ? 138 : 98, max(78, size.height * (isExpanded ? 0.25 : 0.265)))
        let faceBtn = min(isExpanded ? 58 : 44, max(36, size.height * (isExpanded ? 0.105 : 0.12)))

        return VStack(spacing: 4) {
            // Top stacked shoulders: Left [LT / LB] — Center Xbox Guide — Right [RT / RB] (cleared of top-right FAB)
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 4) {
                    AnalogTriggerButton(title: "LT", value: controller.gamepadState.leftTrigger, tint: Self.xboxGreen) {
                        controller.setLeftTrigger($0)
                    }
                    .frame(width: 96, height: 34)

                    hardwarePill("LB", button: .leftShoulder, activeColor: Self.xboxGreen, width: 96, height: 24, fontSize: 11)
                }

                Spacer(minLength: 6)

                // Authentic center Xbox Guide jewel + View / Share / Menu directly beneath
                VStack(spacing: 5) {
                    xboxGuideJewel(diameter: 38)
                    HStack(spacing: 10) {
                        hardwareIconCircle("square.on.square", label: "View", button: .select, activeColor: Self.xboxGreen, size: 28)
                        shareIconCircle("square.and.arrow.up", label: "Share", activeColor: Self.xboxGreen, size: 26, square: false)
                        hardwareIconCircle("line.3.horizontal", label: "Menu", button: .start, activeColor: Self.xboxGreen, size: 28)
                    }
                }
                .padding(.top, 2)

                Spacer(minLength: 6)

                VStack(spacing: 4) {
                    AnalogTriggerButton(title: "RT", value: controller.gamepadState.rightTrigger, tint: Self.xboxGreen) {
                        controller.setRightTrigger($0)
                    }
                    .frame(width: 96, height: 34)

                    hardwarePill("RB", button: .rightShoulder, activeColor: Self.xboxGreen, width: 96, height: 24, fontSize: 11)
                }
                // Explicit top-right clearance so default floating settings button never overlaps RT/RB
                .padding(.trailing, 52)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            // Main asymmetric Xbox ergonomics with generous bottom clearance above the Home Indicator:
            // Left Wing: Upper-Outer LS (+ press-and-drag L3 beside it) + Lower-Inner Hybrid Dish D-Pad
            // Center: Compact console preset & motion HUD
            // Right Wing: Upper-Outer Y/X/B/A + Lower-Inner RS (+ press-and-drag R3 beside it, never pinned to bottom edge)
            HStack(alignment: .center, spacing: 8) {
                // Left Wing (diagonal asymmetric)
                ZStack {
                    ClickableThumbstickCluster(
                        label: "LS",
                        clickLabel: "L3",
                        accent: Self.xboxGreen,
                        pillActiveColor: Self.xboxGreen,
                        stickSize: stickSize,
                        pillPlacement: .trailing,
                        isExternallyClicked: controller.gamepadState.buttons.contains(.leftThumb),
                        onClickChange: { pressed in
                            controller.setGamepadButton(.leftThumb, pressed: pressed)
                        },
                        onStickChange: { x, y in
                            motion.updateManualLeftStick(x: x, y: y)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, 10)
                    .padding(.top, 2)

                    DPadControl(activeDirection: controller.gamepadState.hat, accent: Self.xboxGreen, style: .xboxDish) { dir in
                        controller.setGamepadHat(dir)
                    }
                    .frame(width: dpadSize, height: dpadSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 6)
                    .padding(.bottom, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Compact Center Console HUD (Preset + Gyro/Tilt + Rumble)
                centerConsoleHUD(compact: true)
                    .frame(width: min(176, size.width * 0.23))

                // Right Wing (diagonal asymmetric mirror)
                ZStack {
                    faceDiamond(
                        top: ("Y", .north, Self.xboxYellow),
                        left: ("X", .west, Self.xboxBlue),
                        right: ("B", .east, Self.xboxRed),
                        bottom: ("A", .south, Self.xboxGreen),
                        buttonSize: faceBtn,
                        hardwareBlackCap: true
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 10)
                    .padding(.top, 2)

                    ClickableThumbstickCluster(
                        label: "RS",
                        clickLabel: "R3",
                        accent: Self.xboxGreen,
                        pillActiveColor: Self.xboxGreen,
                        stickSize: stickSize,
                        pillPlacement: .trailing,
                        isExternallyClicked: controller.gamepadState.buttons.contains(.rightThumb),
                        onClickChange: { pressed in
                            controller.setGamepadButton(.rightThumb, pressed: pressed)
                        },
                        onStickChange: { x, y in
                            motion.updateManualRightStick(x: x, y: y)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 6)
                    .padding(.bottom, 10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 22)
        }
    }

    private func xboxPortraitBody(size: CGSize) -> some View {
        VStack(spacing: 12) {
            centerConsoleHUD(compact: false)
                .padding(.trailing, 50)

            HStack(spacing: 10) {
                VStack(spacing: 4) {
                    AnalogTriggerButton(title: "LT", value: controller.gamepadState.leftTrigger, tint: Self.xboxGreen) {
                        controller.setLeftTrigger($0)
                    }
                    .frame(width: 82, height: 34)
                    hardwarePill("LB", button: .leftShoulder, activeColor: Self.xboxGreen, width: 82, height: 26, fontSize: 11)
                }

                Spacer()

                VStack(spacing: 6) {
                    xboxGuideJewel(diameter: 40)
                    HStack(spacing: 8) {
                        hardwareIconCircle("square.on.square", label: "View", button: .select, activeColor: Self.xboxGreen, size: 28)
                        shareIconCircle("square.and.arrow.up", label: "Share", activeColor: Self.xboxGreen, size: 26, square: false)
                        hardwareIconCircle("line.3.horizontal", label: "Menu", button: .start, activeColor: Self.xboxGreen, size: 28)
                    }
                }

                Spacer()

                VStack(spacing: 4) {
                    AnalogTriggerButton(title: "RT", value: controller.gamepadState.rightTrigger, tint: Self.xboxGreen) {
                        controller.setRightTrigger($0)
                    }
                    .frame(width: 82, height: 34)
                    hardwarePill("RB", button: .rightShoulder, activeColor: Self.xboxGreen, width: 82, height: 26, fontSize: 11)
                }
            }

            HStack {
                ClickableThumbstickCluster(
                    label: "LS",
                    clickLabel: "L3",
                    accent: Self.xboxGreen,
                    pillActiveColor: Self.xboxGreen,
                    stickSize: 122,
                    pillPlacement: .bottom,
                    isExternallyClicked: controller.gamepadState.buttons.contains(.leftThumb),
                    onClickChange: { pressed in
                        controller.setGamepadButton(.leftThumb, pressed: pressed)
                    },
                    onStickChange: { x, y in
                        motion.updateManualLeftStick(x: x, y: y)
                    }
                )
                Spacer()
                faceDiamond(
                    top: ("Y", .north, Self.xboxYellow),
                    left: ("X", .west, Self.xboxBlue),
                    right: ("B", .east, Self.xboxRed),
                    bottom: ("A", .south, Self.xboxGreen),
                    buttonSize: 48,
                    hardwareBlackCap: true
                )
            }

            Spacer(minLength: 4)

            HStack {
                DPadControl(activeDirection: controller.gamepadState.hat, accent: Self.xboxGreen, style: .xboxDish) { dir in
                    controller.setGamepadHat(dir)
                }
                .frame(width: 118, height: 118)
                Spacer()
                ClickableThumbstickCluster(
                    label: "RS",
                    clickLabel: "R3",
                    accent: Self.xboxGreen,
                    pillActiveColor: Self.xboxGreen,
                    stickSize: 122,
                    pillPlacement: .top,
                    isExternallyClicked: controller.gamepadState.buttons.contains(.rightThumb),
                    onClickChange: { pressed in
                        controller.setGamepadButton(.rightThumb, pressed: pressed)
                    },
                    onStickChange: { x, y in
                        motion.updateManualRightStick(x: x, y: y)
                    }
                )
            }

            Text("横屏旋转可还原 1:1 实体 Xbox 手柄握持布局")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(14)
    }

    private func xboxGuideJewel(diameter: CGFloat) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(.home)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.45, intensity: 0.85) }
                controller.setGamepadButton(.home, pressed: pressed)
            }
        ) {
            Circle()
                .fill(
                    RadialGradient(
                        colors: isPressed ? [Self.xboxGreen, Self.xboxGreen.opacity(0.7)] : [Color(white: 0.25), Color(white: 0.12)],
                        center: .center,
                        startRadius: 2,
                        endRadius: diameter * 0.55
                    )
                )
                .overlay(Circle().strokeBorder(isPressed ? Color.white : Self.xboxGreen.opacity(0.8), lineWidth: 1.5))
                .shadow(color: Self.xboxGreen.opacity(isPressed ? 0.8 : 0.35), radius: 8)
                .overlay {
                    Image(systemName: "xbox.logo")
                        .font(.system(size: diameter * 0.46, weight: .bold))
                        .foregroundStyle(isPressed ? .white : Color.white.opacity(0.92))
                }
        }
        .frame(width: diameter, height: diameter)
    }

    // MARK: - 2. Nintendo Switch Handheld Shell (Authentic Blue Joy-Con L | Black Screen | Red Joy-Con R)

    private func switchControllerShell(size: CGSize, isLandscape: Bool) -> some View {
        let topBtn: GamepadButtons = switchNativeAB ? .north : .west
        let leftBtn: GamepadButtons = switchNativeAB ? .west : .north
        let rightBtn: GamepadButtons = switchNativeAB ? .east : .south
        let bottomBtn: GamepadButtons = switchNativeAB ? .south : .east

        if isLandscape {
            let isExpanded = size.height > 480
            let joyConWidth = min(isExpanded ? 290 : 215, max(168, size.width * 0.29))
            let stickSize = min(isExpanded ? 148 : 104, max(82, size.height * (isExpanded ? 0.25 : 0.29)))
            let dpadSize = min(isExpanded ? 142 : 106, max(84, size.height * (isExpanded ? 0.25 : 0.30)))
            let faceBtn = min(isExpanded ? 54 : 38, max(32, size.height * (isExpanded ? 0.095 : 0.105)))

            return AnyView(
                HStack(spacing: 6) {
                    // LEFT JOY-CON (Neon Blue, authentic vertical column: ZL/L -> (-) -> Left Stick -> 4-dot D-Pad -> Square Capture)
                    ZStack {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 34,
                            bottomTrailingRadius: 10,
                            topTrailingRadius: 10,
                            style: .continuous
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.joyConBlue, Color(red: 0.02, green: 0.58, blue: 0.78)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 34,
                                bottomLeadingRadius: 34,
                                bottomTrailingRadius: 10,
                                topTrailingRadius: 10,
                                style: .continuous
                            )
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                        )

                        VStack(spacing: 6) {
                            // Top shoulders + inner-right Minus button
                            HStack(spacing: 6) {
                                switchTriggerShoulder("ZL", isLeft: true, width: 58)
                                switchShoulder("L", button: .leftShoulder, width: 52)
                                Spacer(minLength: 2)
                                switchSmallButton("minus", label: "-", button: .select, square: false)
                            }
                            .padding(.horizontal, 10)
                            .padding(.top, 8)

                            // Upper-center Left Stick (press-and-drag L3 button OR double-tap-hold stick moves LS while clicking!)
                            ClickableThumbstickCluster(
                                label: "L",
                                clickLabel: "L3",
                                accent: .white,
                                pillActiveColor: .black,
                                stickSize: stickSize,
                                pillPlacement: .trailing,
                                isExternallyClicked: controller.gamepadState.buttons.contains(.leftThumb),
                                onClickChange: { pressed in
                                    controller.setGamepadButton(.leftThumb, pressed: pressed)
                                },
                                onStickChange: { x, y in
                                    motion.updateManualLeftStick(x: x, y: y)
                                }
                            )

                            Spacer(minLength: 2)

                            // Directly below Left Stick: Joy-Con 4 discrete circular directional buttons
                            DPadControl(activeDirection: controller.gamepadState.hat, accent: .white, style: .joyConDots) { dir in
                                controller.setGamepadHat(dir)
                            }
                            .frame(width: dpadSize, height: dpadSize)

                            // Bottom-inner Square Capture Button
                            HStack {
                                Spacer()
                                shareIconCircle("camera.metering.center.weighted", label: AppL10n.tr("截图"), activeColor: .white, size: 28, square: true)
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 14)
                        }
                    }
                    .frame(width: joyConWidth)

                    // CENTER SWITCH SCREEN BEZEL (Zero clutter, hosts preset switcher, A/B mode, Gyro HUD & Rumble)
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isDark ? Color(red: 0.05, green: 0.06, blue: 0.08) : Color(uiColor: .secondarySystemGroupedBackground))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(hardwareBorderColor, lineWidth: 1.5)
                            )

                        VStack(spacing: 10) {
                            Text("NINTENDO SWITCH")
                                .font(.caption2.monospaced().weight(.bold))
                                .tracking(2)
                                .foregroundStyle(hardwareSecondaryInk)

                            centerConsoleHUD(compact: false)

                            Button {
                                GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.8, intensity: 0.6)
                                controller.resetGamepad()
                                switchNativeAB.toggle()
                            } label: {
                                Label(
                                    switchNativeAB ? AppL10n.tr("键位：任天堂原生（右 A 确认）") : AppL10n.tr("键位：PC 通用（下 B 位确认）"),
                                    systemImage: "arrow.left.arrow.right"
                                )
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(hardwareControlFill))
                                .foregroundStyle(hardwareInk)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    // RIGHT JOY-CON (Neon Red, authentic vertical column: R/ZR -> (+) -> X/Y/A/B -> Right Stick -> Circle Home)
                    ZStack {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 10,
                            bottomLeadingRadius: 10,
                            bottomTrailingRadius: 34,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                        .fill(
                            LinearGradient(
                                colors: [Self.joyConRed, Color(red: 0.84, green: 0.14, blue: 0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 10,
                                bottomLeadingRadius: 10,
                                bottomTrailingRadius: 34,
                                topTrailingRadius: 34,
                                style: .continuous
                            )
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                        )

                        VStack(spacing: 6) {
                            // Inner-left Plus button + top shoulders (shifted left of top-right FAB so ZR is NEVER blocked)
                            HStack(spacing: 5) {
                                switchSmallButton("plus", label: "+", button: .start, square: false)
                                switchShoulder("R", button: .rightShoulder, width: 46)
                                switchTriggerShoulder("ZR", isLeft: false, width: 48)
                                Spacer(minLength: 42)
                            }
                            .padding(.leading, 8)
                            .padding(.top, 8)

                            // Upper-center Nintendo X / Y / A / B black circular buttons
                            faceDiamond(
                                top: ("X", topBtn, .white),
                                left: ("Y", leftBtn, .white),
                                right: ("A", rightBtn, .white),
                                bottom: ("B", bottomBtn, .white),
                                buttonSize: faceBtn,
                                hardwareBlackCap: true
                            )

                            Spacer(minLength: 2)

                            // Directly below ABXY: Right Stick (press-and-drag R3 button OR double-tap-hold stick moves RS while clicking!)
                            ClickableThumbstickCluster(
                                label: "R",
                                clickLabel: "R3",
                                accent: .white,
                                pillActiveColor: .black,
                                stickSize: stickSize,
                                pillPlacement: .leading,
                                isExternallyClicked: controller.gamepadState.buttons.contains(.rightThumb),
                                onClickChange: { pressed in
                                    controller.setGamepadButton(.rightThumb, pressed: pressed)
                                },
                                onStickChange: { x, y in
                                    motion.updateManualRightStick(x: x, y: y)
                                }
                            )

                            // Bottom-inner Circle Home Button
                            HStack {
                                switchSmallButton("house.fill", label: "Home", button: .home, square: false)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 14)
                        }
                    }
                    .frame(width: joyConWidth)
                }
                .padding(6)
            )
        } else {
            return AnyView(
                VStack(spacing: 12) {
                    centerConsoleHUD(compact: false)
                        .padding(.trailing, 50)

                    HStack(spacing: 10) {
                        // Blue Left Joy-Con Card
                        VStack(spacing: 14) {
                            HStack(spacing: 6) {
                                switchTriggerShoulder("ZL", isLeft: true, width: 54)
                                switchShoulder("L", button: .leftShoulder, width: 48)
                                Spacer()
                                switchSmallButton("minus", label: "-", button: .select, square: false)
                            }

                            Spacer(minLength: 4)

                            ClickableThumbstickCluster(
                                label: "L",
                                clickLabel: "L3",
                                accent: .white,
                                pillActiveColor: .black,
                                stickSize: 114,
                                pillPlacement: .bottom,
                                isExternallyClicked: controller.gamepadState.buttons.contains(.leftThumb),
                                onClickChange: { pressed in
                                    controller.setGamepadButton(.leftThumb, pressed: pressed)
                                },
                                onStickChange: { x, y in
                                    motion.updateManualLeftStick(x: x, y: y)
                                }
                            )

                            Spacer(minLength: 4)

                            DPadControl(activeDirection: controller.gamepadState.hat, accent: .white, style: .joyConDots) { dir in
                                controller.setGamepadHat(dir)
                            }
                            .frame(width: 122, height: 122)

                            Spacer(minLength: 4)

                            HStack {
                                Spacer()
                                shareIconCircle("camera.metering.center.weighted", label: AppL10n.tr("截图"), activeColor: .white, size: 28, square: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .fill(Self.joyConBlue)
                        )

                        // Red Right Joy-Con Card
                        VStack(spacing: 14) {
                            HStack(spacing: 6) {
                                switchSmallButton("plus", label: "+", button: .start, square: false)
                                Spacer()
                                switchShoulder("R", button: .rightShoulder, width: 48)
                                switchTriggerShoulder("ZR", isLeft: false, width: 54)
                            }

                            Spacer(minLength: 4)

                            faceDiamond(
                                top: ("X", topBtn, .white),
                                left: ("Y", leftBtn, .white),
                                right: ("A", rightBtn, .white),
                                bottom: ("B", bottomBtn, .white),
                                buttonSize: 42,
                                hardwareBlackCap: true
                            )

                            Spacer(minLength: 4)

                            ClickableThumbstickCluster(
                                label: "R",
                                clickLabel: "R3",
                                accent: .white,
                                pillActiveColor: .black,
                                stickSize: 114,
                                pillPlacement: .top,
                                isExternallyClicked: controller.gamepadState.buttons.contains(.rightThumb),
                                onClickChange: { pressed in
                                    controller.setGamepadButton(.rightThumb, pressed: pressed)
                                },
                                onStickChange: { x, y in
                                    motion.updateManualRightStick(x: x, y: y)
                                }
                            )

                            Spacer(minLength: 4)

                            HStack {
                                switchSmallButton("house.fill", label: "Home", button: .home, square: false)
                                Spacer()
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .fill(Self.joyConRed)
                        )
                    }
                }
                .padding(10)
            )
        }
    }

    private func switchShoulder(_ title: String, button: GamepadButtons, width: CGFloat) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.78, intensity: 0.65) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Text(title)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Capsule().fill(isPressed ? Color.white : Color.black.opacity(0.72))
                )
                .foregroundStyle(isPressed ? .black : .white)
        }
        .frame(width: width, height: 30)
    }

    private func switchTriggerShoulder(_ title: String, isLeft: Bool, width: CGFloat) -> some View {
        let isPressed = isLeft ? controller.gamepadState.isLeftTriggerPressed : controller.gamepadState.isRightTriggerPressed
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.65, intensity: 0.72) }
                if isLeft {
                    controller.setLeftTrigger(pressed ? 1.0 : 0.0)
                } else {
                    controller.setRightTrigger(pressed ? 1.0 : 0.0)
                }
            }
        ) {
            Text(title)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Capsule().fill(isPressed ? Color.white : Color.black.opacity(0.72))
                )
                .foregroundStyle(isPressed ? .black : .white)
        }
        .frame(width: width, height: 30)
    }

    private func switchSmallButton(_ symbol: String, label: String, button: GamepadButtons, square: Bool) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Group {
                if square {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isPressed ? Color.white : Color.black.opacity(0.78))
                } else {
                    Circle()
                        .fill(isPressed ? Color.white : Color.black.opacity(0.78))
                }
            }
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isPressed ? .black : .white)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityLabel(label)
    }

    // MARK: - 2B. Standalone Joy-Con (L) [Neon Blue] & Joy-Con (R) [Neon Red] — Vertical & Horizontal 1:1 Authentic Shells

    private static let joyConRailBlack = Color(red: 0.10, green: 0.11, blue: 0.13)
    private static let joyConRailBevel = Color(red: 0.19, green: 0.20, blue: 0.23)

    private func joyConAxisMode(for side: JoyConSide) -> JoyConStickAxisMode {
        let raw = (side == .left) ? joyConLeftAxisModeRaw : joyConRightAxisModeRaw
        return JoyConStickAxisMode(rawValue: raw) ?? .screenAligned
    }

    private func setJoyConAxisMode(_ mode: JoyConStickAxisMode, for side: JoyConSide) {
        if side == .left {
            joyConLeftAxisModeRaw = mode.rawValue
        } else {
            joyConRightAxisModeRaw = mode.rawValue
        }
        controller.resetGamepad()
    }

    private var joyConRightChannel: JoyConStickChannel {
        JoyConStickChannel(rawValue: joyConRightChannelRaw) ?? .auto
    }

    private func joyConSingleControllerShell(size: CGSize, side: JoyConSide, isLandscape: Bool) -> some View {
        let isLeft = (side == .left)
        let axisMode = joyConAxisMode(for: side)
        let usesRightStick = isLeft ? false : joyConRightChannel.resolvedUsesRightStick(side: .right, isHorizontal: isLandscape)

        if isLandscape {
            return AnyView(
                joyConHorizontalBody(
                    size: size,
                    side: side,
                    axisMode: axisMode,
                    usesRightStick: usesRightStick
                )
            )
        } else {
            return AnyView(
                joyConVerticalBody(
                    size: size,
                    side: side,
                    axisMode: axisMode,
                    usesRightStick: usesRightStick
                )
            )
        }
    }

    /// 1:1 Authentic Horizontal Single Joy-Con:
    /// - Joy-Con (L) = Upright Left Joy-Con rotated 90° CCW (Rail on TOP, SL left / SR right, L/ZL on left curved edge,
    ///   vertical `−` at top-left, Left Stick left-outer, 4 directional dots with outward arrows ▲/◀/▶/▼ right-inner, Square Capture at top-right).
    /// - Joy-Con (R) = Upright Right Joy-Con rotated 90° CW (Rail on TOP, SL left / SR right, R/ZR on right curved edge,
    ///   Circle Home at top-left, Right Stick left-inner, ABXY rotated 90° CW [Top=Y, Left=B, Right=X, Bottom=A] right-outer, `+` at top-right).
    private func joyConHorizontalBody(
        size: CGSize,
        side: JoyConSide,
        axisMode: JoyConStickAxisMode,
        usesRightStick: Bool
    ) -> some View {
        let isLeft = (side == .left)
        let primaryColor = isLeft ? Self.joyConBlue : Self.joyConRed
        let gradientBottom = isLeft
            ? Color(red: 0.02, green: 0.56, blue: 0.78)
            : Color(red: 0.80, green: 0.14, blue: 0.12)

        let topBtn: GamepadButtons = switchNativeAB ? .north : .west
        let leftBtn: GamepadButtons = switchNativeAB ? .west : .north
        let rightBtn: GamepadButtons = switchNativeAB ? .east : .south
        let bottomBtn: GamepadButtons = switchNativeAB ? .south : .east

        let isExpanded = size.height > 480
        let railHeight: CGFloat = isExpanded ? 46 : 38
        let stickSize = min(isExpanded ? 176 : 126, max(98, size.height * (isExpanded ? 0.32 : 0.35)))
        let faceBtn = min(isExpanded ? 62 : 46, max(38, size.height * (isExpanded ? 0.115 : 0.125)))
        let thumbBtn: GamepadButtons = usesRightStick ? .rightThumb : .leftThumb
        let shoulders = JoyConShoulderMapping.mapping(for: side)

        let shellShape = UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: 48,
            bottomTrailingRadius: 48,
            topTrailingRadius: 16,
            style: .continuous
        )

        return ZStack {
            // Iconic asymmetric Joy-Con silhouette: flat top rail + deep rounded bottom grip, clipped flush
            VStack(spacing: 0) {
                // Authentic Top Matte-Black Slide Rail: [SL] — [Subtle embossed label] — [SR] (cleared of top-right FAB)
                ZStack {
                    HStack(spacing: 12) {
                        joyConRailButton("SL", output: shoulders.sl, width: isExpanded ? 116 : 94, height: railHeight - 10)
                        Spacer(minLength: 8)
                        joyConRailButton("SR", output: shoulders.sr, width: isExpanded ? 116 : 94, height: railHeight - 10)
                            .padding(.trailing, 54)
                    }
                    .padding(.horizontal, 18)

                    Text(isLeft ? "JOY-CON (L)" : "JOY-CON (R)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.6)
                        .foregroundStyle(Color.white.opacity(0.32))
                        .allowsHitTesting(false)
                }
                .frame(height: railHeight)
                .background(
                    Self.joyConRailBlack
                        .overlay(
                            Rectangle()
                                .fill(Self.joyConRailBevel)
                                .frame(height: 1.5),
                            alignment: .bottom
                        )
                )

                // Front face + authentic outer curved edge L/ZL (Left) or R/ZR (Right)
                ZStack {
                    // Authentic top-left & top-right system buttons directly below the black rail
                    VStack {
                        HStack {
                            if isLeft {
                                joyConMinusButton(verticalBar: true)
                                Spacer()
                                joyConCaptureButton
                            } else {
                                joyConHomeButton
                                Spacer()
                                joyConPlusButton
                            }
                        }
                        .padding(.horizontal, isLeft ? 48 : 44)
                        .padding(.top, 8)
                        Spacer()
                    }

                    // Main controls row with wide flank positioning and compact option cluster floating in the center empty space
                    let outerFlankGap = min(isExpanded ? 74 : 46, max(24, size.width * 0.052))
                    let innerFlankGap = min(isExpanded ? 116 : 80, max(52, size.width * 0.092))

                    HStack(alignment: .center, spacing: 0) {
                        // Left Joy-Con outer curved side edge: L & ZL (former top edge rotated 90° CCW)
                        if isLeft {
                            VStack(spacing: 8) {
                                joyConSideEdgeButton("L", output: shoulders.outerShoulder, width: 32, height: 56)
                                joyConSideEdgeButton("ZL", output: shoulders.outerTrigger, width: 32, height: 64)
                            }
                            .padding(.leading, 10)
                        }

                        Color.clear
                            .frame(width: isLeft ? outerFlankGap : innerFlankGap, height: 1)

                        ClickableThumbstickCluster(
                            label: isLeft ? "L" : "R",
                            clickLabel: usesRightStick ? "R3" : "L3",
                            accent: .white,
                            pillActiveColor: .black,
                            stickSize: stickSize,
                            pillPlacement: .bottom,
                            isExternallyClicked: controller.gamepadState.buttons.contains(thumbBtn),
                            onClickChange: { pressed in
                                controller.setGamepadButton(thumbBtn, pressed: pressed)
                            },
                            onStickChange: { x, y in
                                emitJoyConStick(x: x, y: y, side: side, isHorizontal: true, axisMode: axisMode, usesRightStick: usesRightStick)
                            }
                        )

                        Spacer(minLength: 18)

                        // Compact floating option cluster tucked cleanly in the center empty area
                        joyConCenterControlCluster(
                            side: side,
                            isHorizontal: true,
                            axisMode: axisMode,
                            usesRightStick: usesRightStick
                        )

                        Spacer(minLength: 18)

                        // Right-side 4 Circular Face Buttons
                        Group {
                            if isLeft {
                                // Joy-Con (L) rotated 90° CCW: outward directional triangles point UP/LEFT/RIGHT/DOWN!
                                faceDiamond(
                                    top: ("▲", topBtn, .white),
                                    left: ("◀", leftBtn, .white),
                                    right: ("▶", rightBtn, .white),
                                    bottom: ("▼", bottomBtn, .white),
                                    buttonSize: faceBtn,
                                    hardwareBlackCap: true
                                )
                            } else {
                                // Joy-Con (R) rotated 90° CW: real physical sideways ABXY positions (Top=Y, Left=B, Right=X, Bottom=A)!
                                faceDiamond(
                                    top: ("Y", topBtn, .white),
                                    left: ("B", leftBtn, .white),
                                    right: ("X", rightBtn, .white),
                                    bottom: ("A", bottomBtn, .white),
                                    buttonSize: faceBtn,
                                    hardwareBlackCap: true
                                )
                            }
                        }

                        Color.clear
                            .frame(width: isLeft ? innerFlankGap : outerFlankGap, height: 1)

                        // Right Joy-Con outer curved side edge: R & ZR (former top edge rotated 90° CW)
                        if !isLeft {
                            VStack(spacing: 8) {
                                joyConSideEdgeButton("R", output: shoulders.outerShoulder, width: 32, height: 56)
                                joyConSideEdgeButton("ZR", output: shoulders.outerTrigger, width: 32, height: 64)
                            }
                            .padding(.trailing, 10)
                        }
                    }
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(
                LinearGradient(
                    colors: [primaryColor, gradientBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(shellShape)
            .overlay(shellShape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1.5))
            .padding(6)
        }
    }

    /// 1:1 Authentic Vertical Single Joy-Con (Portrait one-handed or dual-phone pair):
    /// - Joy-Con (L): Curved left grip, flat right matte-black rail [SL top / 4 LEDs / SR bottom],
    ///   ZL/L top-left shoulders, horizontal `−` top-right, Left Stick upper-center, 4-dot D-Pad lower-center,
    ///   Square Capture bottom-right.
    /// - Joy-Con (R): Flat left matte-black rail [SR top / 4 LEDs / SL bottom], curved right grip,
    ///   ZR/R top shoulders (cleared of FAB), `+` top-left, X/Y/A/B upper-center, Right Stick lower-center,
    ///   Circle Home bottom-left.
    private func joyConVerticalBody(
        size: CGSize,
        side: JoyConSide,
        axisMode: JoyConStickAxisMode,
        usesRightStick: Bool
    ) -> some View {
        let isLeft = (side == .left)
        let primaryColor = isLeft ? Self.joyConBlue : Self.joyConRed
        let gradientBottom = isLeft
            ? Color(red: 0.02, green: 0.56, blue: 0.78)
            : Color(red: 0.80, green: 0.14, blue: 0.12)

        let topBtn: GamepadButtons = switchNativeAB ? .north : .west
        let leftBtn: GamepadButtons = switchNativeAB ? .west : .north
        let rightBtn: GamepadButtons = switchNativeAB ? .east : .south
        let bottomBtn: GamepadButtons = switchNativeAB ? .south : .east

        let bodyWidth = min(size.width - 20, max(286, size.height * 0.44))
        let railWidth: CGFloat = 34
        let stickSize = min(148, max(112, bodyWidth * 0.40))
        let dpadSize = min(156, max(124, bodyWidth * 0.44))
        let faceBtn = min(54, max(44, bodyWidth * 0.155))
        let thumbBtn: GamepadButtons = usesRightStick ? .rightThumb : .leftThumb
        let shoulders = JoyConShoulderMapping.mapping(for: side)

        let shellShape = UnevenRoundedRectangle(
            topLeadingRadius: isLeft ? 54 : 14,
            bottomLeadingRadius: isLeft ? 54 : 14,
            bottomTrailingRadius: isLeft ? 14 : 54,
            topTrailingRadius: isLeft ? 14 : 54,
            style: .continuous
        )

        let railView = VStack(spacing: 12) {
            Spacer(minLength: 44)
            // Authentic real hardware rail order:
            // Joy-Con (L) right rail: SL top, SR bottom.
            // Joy-Con (R) left rail:  SR top, SL bottom (becomes SL left / SR right when rotated 90° CW!).
            if isLeft {
                joyConRailButton("SL", output: shoulders.sl, width: railWidth - 6, height: 76)
            } else {
                joyConRailButton("SR", output: shoulders.sr, width: railWidth - 6, height: 76)
            }

            Spacer(minLength: 24)

            if isLeft {
                joyConRailButton("SR", output: shoulders.sr, width: railWidth - 6, height: 76)
            } else {
                joyConRailButton("SL", output: shoulders.sl, width: railWidth - 6, height: 76)
            }
            Spacer(minLength: 44)
        }
        .frame(width: railWidth)
        .background(
            Self.joyConRailBlack
                .overlay(
                    Rectangle()
                        .fill(Self.joyConRailBevel)
                        .frame(width: 1.5),
                    alignment: isLeft ? .leading : .trailing
                )
        )

        let faceColumn = VStack(spacing: 10) {
            // Top curved outer shoulder triggers (cleared of top-right floating FAB, collision-free from SL/SR)
            HStack(spacing: 8) {
                if isLeft {
                    joyConTopShoulderPill("ZL", output: shoulders.outerTrigger, width: 68)
                    joyConTopShoulderPill("L", output: shoulders.outerShoulder, width: 64)
                    Spacer(minLength: 8)
                } else {
                    Spacer(minLength: 4)
                    joyConTopShoulderPill("R", output: shoulders.outerShoulder, width: 60)
                    joyConTopShoulderPill("ZR", output: shoulders.outerTrigger, width: 64)
                    Spacer(minLength: 46)
                }
            }
            .padding(.top, 14)
            .padding(.horizontal, 14)

            // Upper inner system button: Joy-Con L has horizontal `−` top-right; Joy-Con R has `+` top-left
            HStack {
                if isLeft {
                    Spacer()
                    joyConMinusButton(verticalBar: false)
                } else {
                    joyConPlusButton
                    Spacer()
                }
            }
            .padding(.horizontal, 14)

            Color.clear.frame(height: 10)

            // Authentic Joy-Con vertical order with compact option cluster floating cleanly in the center gap:
            // Joy-Con (L): Stick on TOP, options in middle gap, 4-dot D-Pad on BOTTOM
            // Joy-Con (R): X/Y/A/B on TOP, options in middle gap, Stick on BOTTOM
            if isLeft {
                ClickableThumbstickCluster(
                    label: "L",
                    clickLabel: "L3",
                    accent: .white,
                    pillActiveColor: .black,
                    stickSize: stickSize,
                    pillPlacement: .bottom,
                    isExternallyClicked: controller.gamepadState.buttons.contains(.leftThumb),
                    onClickChange: { pressed in
                        controller.setGamepadButton(.leftThumb, pressed: pressed)
                    },
                    onStickChange: { x, y in
                        emitJoyConStick(x: x, y: y, side: .left, isHorizontal: false, axisMode: axisMode, usesRightStick: false)
                    }
                )

                Spacer(minLength: 12)

                joyConCenterControlCluster(
                    side: .left,
                    isHorizontal: false,
                    axisMode: axisMode,
                    usesRightStick: false
                )

                Spacer(minLength: 12)

                DPadControl(activeDirection: controller.gamepadState.hat, accent: .white, style: .joyConDots) { dir in
                    controller.setGamepadHat(dir)
                }
                .frame(width: dpadSize, height: dpadSize)
            } else {
                faceDiamond(
                    top: ("X", topBtn, .white),
                    left: ("Y", leftBtn, .white),
                    right: ("A", rightBtn, .white),
                    bottom: ("B", bottomBtn, .white),
                    buttonSize: faceBtn,
                    hardwareBlackCap: true
                )

                Spacer(minLength: 12)

                joyConCenterControlCluster(
                    side: .right,
                    isHorizontal: false,
                    axisMode: axisMode,
                    usesRightStick: usesRightStick
                )

                Spacer(minLength: 12)

                ClickableThumbstickCluster(
                    label: "R",
                    clickLabel: usesRightStick ? "R3" : "L3",
                    accent: .white,
                    pillActiveColor: .black,
                    stickSize: stickSize,
                    pillPlacement: .bottom,
                    isExternallyClicked: controller.gamepadState.buttons.contains(thumbBtn),
                    onClickChange: { pressed in
                        controller.setGamepadButton(thumbBtn, pressed: pressed)
                    },
                    onStickChange: { x, y in
                        emitJoyConStick(x: x, y: y, side: .right, isHorizontal: false, axisMode: axisMode, usesRightStick: usesRightStick)
                    }
                )
            }

            Color.clear.frame(height: 10)

            // Lower inner system button: Joy-Con L has Square Capture bottom-right; Joy-Con R has Circle Home bottom-left
            HStack {
                if isLeft {
                    Spacer()
                    joyConCaptureButton
                } else {
                    joyConHomeButton
                    Spacer()
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        return HStack(spacing: 0) {
            if !isLeft { railView }
            faceColumn
            if isLeft { railView }
        }
        .background(
            LinearGradient(
                colors: [primaryColor, gradientBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(shellShape)
        .overlay(shellShape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1.5))
        .frame(width: bodyWidth)
        .frame(maxHeight: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emitJoyConStick(
        x: Double,
        y: Double,
        side: JoyConSide,
        isHorizontal: Bool,
        axisMode: JoyConStickAxisMode,
        usesRightStick: Bool
    ) {
        let mapped = axisMode.transform(x: x, y: y, side: side, isHorizontal: isHorizontal)
        if usesRightStick {
            motion.updateManualRightStick(x: mapped.x, y: mapped.y)
        } else {
            motion.updateManualLeftStick(x: mapped.x, y: mapped.y)
        }
    }

    /// Compact 2-row frosted control cluster placed directly inside the center empty space
    /// between the stick and face/directional buttons (keeping left/right thumb zones wide apart
    /// and leaving the bottom edge clear of the Home Indicator).
    private func joyConCenterControlCluster(
        side: JoyConSide,
        isHorizontal: Bool,
        axisMode: JoyConStickAxisMode,
        usesRightStick: Bool
    ) -> some View {
        let isLeft = (side == .left)
        return VStack(spacing: 7) {
            // Row 1: Preset switcher + Stick Axis Mode
            HStack(spacing: 6) {
                if forcedPreset != nil, let onSelectPreset, !availablePresets.isEmpty {
                    Menu {
                        ForEach(availablePresets) { panel in
                            Button {
                                HapticFeedback.selection()
                                onSelectPreset(panel.id)
                            } label: {
                                if panel.id == activePresetID {
                                    Label(panel.name, systemImage: "checkmark")
                                } else {
                                    Label(panel.name, systemImage: panel.systemImage)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isLeft ? "Joy-Con L" : "Joy-Con R")
                                .font(.caption2.weight(.bold))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                        .foregroundStyle(.white)
                    }
                }

                Menu {
                    ForEach(JoyConStickAxisMode.allCases, id: \.self) { mode in
                        Button {
                            HapticFeedback.selection()
                            setJoyConAxisMode(mode, for: side)
                        } label: {
                            if mode == axisMode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .font(.system(size: 9, weight: .bold))
                        Text(axisMode.shortLabel)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(
                            axisMode == .screenAligned
                                ? Color.white.opacity(0.14)
                                : Color.orange.opacity(0.75)
                        )
                    )
                    .foregroundStyle(.white)
                }
            }

            // Row 2: [Joy-Con R stick channel] + Motion + Rumble + [Confirm button swap]
            HStack(spacing: 6) {
                if !isLeft {
                    Menu {
                        ForEach(JoyConStickChannel.allCases, id: \.self) { channel in
                            Button {
                                HapticFeedback.selection()
                                joyConRightChannelRaw = channel.rawValue
                                controller.resetGamepad()
                            } label: {
                                if channel == joyConRightChannel {
                                    Label(channel.title, systemImage: "checkmark")
                                } else {
                                    Text(channel.title)
                                }
                            }
                        }
                    } label: {
                        Text(usesRightStick ? AppL10n.tr("输出:RS") : AppL10n.tr("输出:LS"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(.white)
                    }
                }

                Button {
                    HapticFeedback.selection()
                    let modes = GamepadMotionMode.allCases
                    if let idx = modes.firstIndex(of: motionMode) {
                        motionModeRaw = modes[(idx + 1) % modes.count].rawValue
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "gyroscope")
                            .font(.caption2.weight(.bold))
                        if motionMode != .off {
                            Text(motionMode.shortLabel)
                                .font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(motionMode == .off ? Color.white.opacity(0.12) : Color.accentColor.opacity(0.75))
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(motionMode.shortLabel)

                Button {
                    rumbleEnabled.toggle()
                    if rumbleEnabled { GamepadHapticsEngine.shared.playTestRumble() }
                } label: {
                    Image(systemName: rumbleEnabled ? "iphone.radiowaves.left.and.right" : "bell.slash")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(rumbleEnabled ? Self.xboxGreen.opacity(0.45) : Color.white.opacity(0.12))
                        )
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                if isHorizontal || !isLeft {
                    Button {
                        GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.8, intensity: 0.6)
                        controller.resetGamepad()
                        switchNativeAB.toggle()
                    } label: {
                        Text(switchNativeAB ? AppL10n.tr("右确认") : AppL10n.tr("下确认"))
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.42))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                )
        )
    }

    // MARK: - Authentic Joy-Con Hardware Micro-Components

    private func isJoyConShoulderPressed(_ output: JoyConShoulderOutput) -> Bool {
        switch output {
        case .button(let btn):
            return controller.gamepadState.buttons.contains(btn)
        case .leftTrigger:
            return controller.gamepadState.isLeftTriggerPressed
        case .rightTrigger:
            return controller.gamepadState.isRightTriggerPressed
        }
    }

    private func setJoyConShoulderOutput(_ output: JoyConShoulderOutput, pressed: Bool) {
        switch output {
        case .button(let btn):
            controller.setGamepadButton(btn, pressed: pressed)
        case .leftTrigger:
            controller.setLeftTrigger(pressed ? 1.0 : 0.0)
        case .rightTrigger:
            controller.setRightTrigger(pressed ? 1.0 : 0.0)
        }
    }

    private func joyConRailButton(_ title: String, output: JoyConShoulderOutput, width: CGFloat, height: CGFloat) -> some View {
        let isPressed = isJoyConShoulderPressed(output)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.82, intensity: 0.68) }
                setJoyConShoulderOutput(output, pressed: pressed)
            }
        ) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isPressed ? Color.white : Color(red: 0.21, green: 0.22, blue: 0.26))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isPressed ? Color.white : Color.white.opacity(0.18), lineWidth: 1)
                )
                .overlay {
                    Text(title)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(isPressed ? .black : Color.white.opacity(0.92))
                }
        }
        .frame(width: width, height: height)
    }

    private func joyConTopShoulderPill(_ title: String, output: JoyConShoulderOutput, width: CGFloat) -> some View {
        let isPressed = isJoyConShoulderPressed(output)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.72, intensity: 0.68) }
                setJoyConShoulderOutput(output, pressed: pressed)
            }
        ) {
            Text(title)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(isPressed ? Color.white : Color.black.opacity(0.72)))
                .foregroundStyle(isPressed ? .black : .white)
        }
        .frame(width: width, height: 30)
    }

    private func joyConSideEdgeButton(_ title: String, output: JoyConShoulderOutput, width: CGFloat, height: CGFloat) -> some View {
        let isPressed = isJoyConShoulderPressed(output)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.72, intensity: 0.68) }
                setJoyConShoulderOutput(output, pressed: pressed)
            }
        ) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isPressed ? Color.white : Color.black.opacity(0.68))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                )
                .overlay {
                    Text(title)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isPressed ? .black : .white)
                }
        }
        .frame(width: width, height: height)
    }

    /// Authentic matte-black `−` bar (horizontal in upright Joy-Con L; rotated vertical in 90° CCW horizontal Joy-Con L).
    private func joyConMinusButton(verticalBar: Bool) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(.select)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadButton(.select, pressed: pressed)
            }
        ) {
            ZStack {
                Color.clear
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(isPressed ? Color.white : Color(red: 0.11, green: 0.12, blue: 0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.9)
                    )
                    .shadow(color: .black.opacity(0.38), radius: 2, y: 1)
                    .frame(width: verticalBar ? 7.5 : 22, height: verticalBar ? 22 : 7.5)
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("-")
    }

    /// Authentic matte-black `+` cross button on Joy-Con (R).
    private var joyConPlusButton: some View {
        let isPressed = controller.gamepadState.buttons.contains(.start)
        let fill = isPressed ? Color.white : Color(red: 0.11, green: 0.12, blue: 0.14)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadButton(.start, pressed: pressed)
            }
        ) {
            ZStack {
                Color.clear
                ZStack {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(fill)
                        .frame(width: 22, height: 7.5)
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(fill)
                        .frame(width: 7.5, height: 22)
                }
                .shadow(color: .black.opacity(0.42), radius: 2, y: 1)
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("+")
    }

    /// Authentic square matte-black Capture button with inset circle on Joy-Con (L).
    private var joyConCaptureButton: some View {
        let isPressed = controller.gamepadState.sharePressed
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadShare(pressed: pressed)
            }
        ) {
            ZStack {
                Color.clear
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isPressed ? Color.white : Color(red: 0.11, green: 0.12, blue: 0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(isPressed ? Color.black.opacity(0.65) : Color.white.opacity(0.55), lineWidth: 1.5)
                            .frame(width: 12, height: 12)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .frame(width: 28, height: 28)
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("截图")
    }

    /// Authentic circular HOME button with metallic light-grey bezel ring on Joy-Con (R).
    private var joyConHomeButton: some View {
        let isPressed = controller.gamepadState.buttons.contains(.home)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadButton(.home, pressed: pressed)
            }
        ) {
            ZStack {
                Color.clear
                Circle()
                    .fill(Color(white: 0.68))
                    .frame(width: 30, height: 30)
                    .shadow(color: .black.opacity(0.42), radius: 2, y: 1)
                    .overlay {
                        Circle()
                            .fill(isPressed ? Color.white : Color(red: 0.11, green: 0.12, blue: 0.14))
                            .frame(width: 24, height: 24)
                            .overlay {
                                Image(systemName: "house.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isPressed ? .black : .white)
                            }
                    }
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("Home")
    }

    // MARK: - 3. PSP-3000 Piano-Black & Silver Physical Shell

    private func pspControllerShell(size: CGSize, isLandscape: Bool) -> some View {
        ZStack {
            // Piano-Black in Dark Mode, Pearl-Silver in Light Mode
            RoundedRectangle(cornerRadius: isLandscape ? 42 : 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color(red: 0.11, green: 0.12, blue: 0.15), Color(red: 0.04, green: 0.05, blue: 0.07)]
                            : [Color(red: 0.94, green: 0.95, blue: 0.98), Color(red: 0.84, green: 0.87, blue: 0.91)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: isLandscape ? 42 : 28, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Self.pspSilver.opacity(0.9), hardwareBorderColor, Self.pspSilver.opacity(0.8)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2.5
                        )
                )
                .padding(5)

            if isLandscape {
                pspLandscapeBody(size: size)
            } else {
                pspPortraitBody(size: size)
            }
        }
    }

    private func pspLandscapeBody(size: CGSize) -> some View {
        let isExpanded = size.height > 480
        let sideWidth = min(isExpanded ? 265 : 195, max(156, size.width * (isExpanded ? 0.25 : 0.24)))
        let dpadSize = min(isExpanded ? 158 : 118, max(92, size.height * (isExpanded ? 0.30 : 0.34)))
        let nubSize = min(isExpanded ? 114 : 84, max(66, size.height * (isExpanded ? 0.22 : 0.24)))
        let faceBtn = min(isExpanded ? 62 : 46, max(38, size.height * (isExpanded ? 0.12 : 0.13)))

        return VStack(spacing: 6) {
            // Top iconic wide crystal L / R shoulders (R shifted clear of top-right FAB)
            HStack {
                pspCrystalShoulder("L", button: .leftShoulder, width: 136)
                Spacer()
                Text("S O N Y  ·  P S P")
                    .font(.caption2.monospaced().weight(.bold))
                    .tracking(2)
                    .foregroundStyle(Self.pspSilver.opacity(0.65))
                Spacer()
                pspCrystalShoulder("R", button: .rightShoulder, width: 136)
                    .padding(.trailing, 52)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)

            // Main body: [Left: Vertical D-Pad OVER Analog Nub] | [Center: 16:9 XMB-styled Screen] | [Right: Large △□○×]
            HStack(spacing: 10) {
                // Authentic PSP Left Grip: D-Pad strictly ABOVE Analog Nub
                VStack(spacing: 10) {
                    DPadControl(activeDirection: controller.gamepadState.hat, accent: Self.pspCross, style: .pspSplit) { dir in
                        controller.setGamepadHat(dir)
                    }
                    .frame(width: dpadSize, height: dpadSize)

                    ThumbstickControl(label: "NUB", accent: Self.pspCross, isPSPNub: true, darkHardware: true) { x, y in
                        motion.updateManualLeftStick(x: x, y: y)
                    }
                    .frame(width: nubSize, height: nubSize)
                }
                .frame(width: sideWidth)
                .frame(maxHeight: .infinity)

                // Center PSP Screen Area (XMB dark wave in Dark Mode, frosty XMB blue in Light Mode)
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isDark
                                    ? [Color(red: 0.05, green: 0.09, blue: 0.18), Color(red: 0.03, green: 0.05, blue: 0.10)]
                                    : [Color(red: 0.90, green: 0.93, blue: 0.98), Color(red: 0.83, green: 0.88, blue: 0.96)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Self.pspSilver.opacity(isDark ? 0.35 : 0.65), lineWidth: 1.5)
                        )

                    centerConsoleHUD(compact: false)
                        .padding(10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Authentic PSP Right Grip: Large PlayStation △ □ ○ × crystal buttons
                VStack {
                    faceDiamond(
                        top: ("△", .north, Self.pspTriangle),
                        left: ("□", .west, Self.pspSquare),
                        right: ("○", .east, Self.pspCircle),
                        bottom: ("×", .south, Self.pspCross),
                        buttonSize: faceBtn,
                        hardwareBlackCap: true
                    )
                }
                .frame(width: sideWidth)
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 12)

            // Authentic PSP-3000 bottom slim silver-trimmed control strip
            pspBottomStrip
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
        }
    }

    private func pspPortraitBody(size: CGSize) -> some View {
        VStack(spacing: 12) {
            centerConsoleHUD(compact: false)
                .padding(.trailing, 50)

            HStack {
                pspCrystalShoulder("L", button: .leftShoulder, width: 112)
                Spacer()
                Text("PSP")
                    .font(.caption.monospaced().weight(.bold))
                    .tracking(4)
                    .foregroundStyle(Self.pspSilver.opacity(0.75))
                Spacer()
                pspCrystalShoulder("R", button: .rightShoulder, width: 112)
            }

            HStack(alignment: .center) {
                // Authentic PSP vertical Left column: D-Pad directly above Analog Nub
                VStack(spacing: 18) {
                    DPadControl(activeDirection: controller.gamepadState.hat, accent: Self.pspCross, style: .pspSplit) { dir in
                        controller.setGamepadHat(dir)
                    }
                    .frame(width: 136, height: 136)

                    ThumbstickControl(label: "NUB", accent: Self.pspCross, isPSPNub: true, darkHardware: true) { x, y in
                        motion.updateManualLeftStick(x: x, y: y)
                    }
                    .frame(width: 102, height: 102)
                }

                Spacer()

                faceDiamond(
                    top: ("△", .north, Self.pspTriangle),
                    left: ("□", .west, Self.pspSquare),
                    right: ("○", .east, Self.pspCircle),
                    bottom: ("×", .south, Self.pspCross),
                    buttonSize: 52,
                    hardwareBlackCap: true
                )
            }
            .padding(.horizontal, 8)

            Spacer(minLength: 4)

            pspBottomStrip
        }
        .padding(14)
    }

    private func pspCrystalShoulder(_ title: String, button: GamepadButtons, width: CGFloat) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.72, intensity: 0.65) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            isPressed
                                ? Self.pspCross
                                : Color.white.opacity(0.14)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Self.pspSilver.opacity(0.65), lineWidth: 1.2)
                )
                .foregroundStyle(.white)
        }
        .frame(width: width, height: 32)
    }

    private var pspBottomStrip: some View {
        HStack(spacing: 8) {
            hardwarePill("PS", button: .home, activeColor: Self.pspCross, width: 46, height: 24, fontSize: 10)
            Spacer(minLength: 4)
            pspMediaPill("VOL -", usage: .volumeDown)
            pspMediaPill("VOL +", usage: .volumeUp)
            pspMediaPill("♪", usage: .mute)
            Spacer(minLength: 4)
            hardwarePill("SELECT", button: .select, activeColor: Self.pspCross, width: 56, height: 24, fontSize: 10)
            hardwarePill("START", button: .start, activeColor: Self.pspCross, width: 54, height: 24, fontSize: 10)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.06))
                .overlay(Capsule().strokeBorder(Self.pspSilver.opacity(0.35), lineWidth: 1))
        )
    }

    private func pspMediaPill(_ title: String, usage: ConsumerUsage) -> some View {
        HIDHoldActionTouchView(
            action: .consumer(usage),
            hapticStyle: .none,
            onPressDown: {
                GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.45)
            }
        ) { isPressed in
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(Capsule().fill(isPressed ? Self.pspCross : hardwareControlFill))
                .foregroundStyle(isPressed ? .white : hardwareInk)
                .scaleEffect(isPressed ? 0.94 : 1.0)
                .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(title)
    }

    // MARK: - Center Console HUD (Preset + Live Gyro/Tilt + Rumble)

    private var landscapeOnlyWaitingOverlay: some View {
        VStack(spacing: 16) {
            Image(systemName: "iphone.landscape")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(hardwareInk.opacity(0.88))
            Text("\(activePanelTitle ?? preset.title) · 仅支持横屏")
                .font(.headline.weight(.bold))
                .foregroundStyle(hardwareInk)
            Text("正在切换至横屏整机手柄视图，请横持设备以获得完整摇杆与肩键手感。")
                .font(.caption)
                .foregroundStyle(hardwareSecondaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            HStack(spacing: 10) {
                Button {
                    HapticFeedback.selection()
                    AppOrientationDelegate.apply(landscapeOnly: true)
                } label: {
                    Label("立即横屏", systemImage: "rotate.right")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                if let onSelectPreset {
                    Button {
                        HapticFeedback.selection()
                        onSelectPreset(ModularPanelPreset.comboBuiltInID)
                    } label: {
                        Text("切回键鼠一体")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(hardwareControlFill))
                            .foregroundStyle(hardwareInk)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func centerConsoleHUD(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 10) {
            if forcedPreset != nil, let onSelectPreset, !availablePresets.isEmpty {
                HStack(spacing: 6) {
                    Menu {
                        ForEach(availablePresets) { panel in
                            Button {
                                HapticFeedback.selection()
                                onSelectPreset(panel.id)
                            } label: {
                                if panel.id == activePresetID {
                                    Label(panel.name, systemImage: "checkmark")
                                } else {
                                    Label(panel.name, systemImage: panel.systemImage)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "gamecontroller.fill")
                                .font(.caption2)
                            Text(activePanelTitle ?? preset.title)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(hardwareSecondaryInk)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(Capsule().fill(hardwareControlFill))
                        .overlay(Capsule().strokeBorder(hardwareBorderColor, lineWidth: 0.9))
                        .foregroundStyle(hardwareInk)
                    }

                    if let onEditCustomPanel {
                        Button {
                            HapticFeedback.selection()
                            onEditCustomPanel()
                        } label: {
                            Image(systemName: "slider.horizontal.2.square.on.square")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.purple.opacity(isDark ? 0.32 : 0.16)))
                                .overlay(Capsule().strokeBorder(Color.purple.opacity(0.65), lineWidth: 0.9))
                                .foregroundStyle(isDark ? .white : .purple)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Picker("手柄预设", selection: $presetRaw) {
                    ForEach(GamepadPreset.allCases) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: presetRaw) {
                    HapticFeedback.selection()
                    controller.resetGamepad()
                }
            }

            // Motion & Rumble quick pills
            HStack(spacing: 6) {
                Button {
                    HapticFeedback.selection()
                    let modes = GamepadMotionMode.allCases
                    if let idx = modes.firstIndex(of: motionMode) {
                        motionModeRaw = modes[(idx + 1) % modes.count].rawValue
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "gyroscope")
                            .font(.caption2)
                        Text(motionMode.shortLabel)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(
                        Capsule()
                            .fill(motionMode == .off ? hardwareSubtleFill : Color.accentColor.opacity(isDark ? 0.28 : 0.18))
                    )
                    .overlay(
                        Capsule().strokeBorder(motionMode == .off ? hardwareBorderColor : Color.accentColor, lineWidth: 1)
                    )
                    .foregroundStyle(motionMode == .off ? hardwareSecondaryInk : (isDark ? .white : .accentColor))
                }
                .buttonStyle(.plain)

                Button {
                    rumbleEnabled.toggle()
                    if rumbleEnabled {
                        GamepadHapticsEngine.shared.playTestRumble()
                    }
                } label: {
                    Image(systemName: rumbleEnabled ? "iphone.radiowaves.left.and.right" : "bell.slash")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(rumbleEnabled ? Self.xboxGreen.opacity(isDark ? 0.28 : 0.18) : hardwareSubtleFill)
                        )
                        .overlay(
                            Capsule().strokeBorder(rumbleEnabled ? Self.xboxGreen : hardwareBorderColor, lineWidth: 1)
                        )
                        .foregroundStyle(rumbleEnabled ? (isDark ? .white : Self.xboxGreen) : hardwareSecondaryInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(rumbleEnabled ? AppL10n.tr("关闭震动反馈") : AppL10n.tr("开启震动反馈"))
            }

            if motionMode != .off {
                // Live mini IMU attitude indicator + center calibration button
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(hardwareSubtleFill)
                            .overlay(Circle().strokeBorder(hardwareBorderColor, lineWidth: 1))
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 8, height: 8)
                            .offset(
                                x: motion.previewVector.x * 11,
                                y: motion.previewVector.y * 11
                            )
                    }
                    .frame(width: 30, height: 30)

                    if motionMode == .tiltSteer {
                        Button("校准水平") {
                            motion.calibrateCenter()
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                    } else {
                        Button(gyroOnlyWhenAiming ? AppL10n.tr("按LT瞄准") : AppL10n.tr("常开陀螺")) {
                            HapticFeedback.selection()
                            gyroOnlyWhenAiming.toggle()
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Shared Reusable Hardware Face & Pill Buttons

    private func faceDiamond(
        top: (String, GamepadButtons, Color),
        left: (String, GamepadButtons, Color),
        right: (String, GamepadButtons, Color),
        bottom: (String, GamepadButtons, Color),
        buttonSize: CGFloat,
        hardwareBlackCap: Bool
    ) -> some View {
        let gap: CGFloat = 5
        return VStack(spacing: gap) {
            hardwareFaceCap(top.0, button: top.1, tint: top.2, size: buttonSize, blackCap: hardwareBlackCap)
            HStack(spacing: buttonSize + gap * 2) {
                hardwareFaceCap(left.0, button: left.1, tint: left.2, size: buttonSize, blackCap: hardwareBlackCap)
                hardwareFaceCap(right.0, button: right.1, tint: right.2, size: buttonSize, blackCap: hardwareBlackCap)
            }
            hardwareFaceCap(bottom.0, button: bottom.1, tint: bottom.2, size: buttonSize, blackCap: hardwareBlackCap)
        }
    }

    private func hardwareFaceCap(
        _ title: String,
        button: GamepadButtons,
        tint: Color,
        size: CGFloat,
        blackCap: Bool
    ) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.78, intensity: 0.65) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Text(title)
                .font(.system(size: size * 0.42, weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Circle()
                        .fill(
                            isPressed
                                ? tint
                                : (blackCap
                                    ? hardwareCapFill
                                    : tint.opacity(0.20))
                        )
                        .shadow(color: .black.opacity(isDark ? 0.45 : 0.16), radius: 4, x: 0, y: 2)
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isPressed ? Color.white.opacity(0.85) : tint.opacity(0.65),
                            lineWidth: 1.5
                        )
                )
                .foregroundStyle(isPressed ? (tint == .white ? .black : .white) : tint)
                .scaleEffect(isPressed ? 0.91 : 1.0)
        }
        .frame(width: size, height: size)
    }

    private func hardwarePill(
        _ title: String,
        button: GamepadButtons,
        activeColor: Color,
        width: CGFloat,
        height: CGFloat,
        fontSize: CGFloat
    ) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.75, intensity: 0.58) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Text(title)
                .font(.system(size: fontSize, weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    Capsule()
                        .fill(isPressed ? activeColor : hardwareControlFill)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isPressed ? Color.white.opacity(0.6) : hardwareBorderColor, lineWidth: 1)
                )
                .foregroundStyle(isPressed ? .white : hardwareInk)
        }
        .frame(width: width, height: height)
    }

    private func hardwareIconCircle(
        _ systemImage: String,
        label: String,
        button: GamepadButtons,
        activeColor: Color,
        size: CGFloat
    ) -> some View {
        let isPressed = controller.gamepadState.buttons.contains(button)
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.50) }
                controller.setGamepadButton(button, pressed: pressed)
            }
        ) {
            Circle()
                .fill(isPressed ? activeColor : hardwareControlFill)
                .overlay(Circle().strokeBorder(hardwareBorderColor, lineWidth: 1))
                .overlay {
                    Image(systemName: systemImage)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(isPressed ? .white : hardwareInk)
                }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(label)
    }

    private func shareIconCircle(
        _ systemImage: String,
        label: String,
        activeColor: Color,
        size: CGFloat,
        square: Bool
    ) -> some View {
        let isPressed = controller.gamepadState.sharePressed
        return MultiTouchPadButton(
            isPressed: isPressed,
            onPressChange: { pressed in
                if pressed { GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.55) }
                controller.setGamepadShare(pressed: pressed)
            }
        ) {
            Group {
                if square {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isPressed ? activeColor : Color.black.opacity(0.78))
                } else {
                    Circle()
                        .fill(isPressed ? activeColor : hardwareControlFill)
                        .overlay(Circle().strokeBorder(hardwareBorderColor, lineWidth: 1))
                }
            }
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(
                        square
                            ? (isPressed && activeColor == .white ? .black : .white)
                            : (isPressed ? (activeColor == .white ? .black : .white) : hardwareInk)
                    )
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(label)
    }
}

// MARK: - Analog Linear Trigger (Xbox LT / RT)

struct AnalogTriggerButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let value: UInt16
    let tint: Color
    let onChange: (Double) -> Void

    private var ratio: CGFloat {
        CGFloat(value) / CGFloat(GamepadReport.triggerMax)
    }

    var body: some View {
        let isDark = (colorScheme == .dark)
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isDark ? Color.white.opacity(0.10) : Color.primary.opacity(0.08))
                .overlay(alignment: .bottom) {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(tint.opacity(0.88))
                            .frame(height: geo.size.height * ratio)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(value > 0 ? tint : (isDark ? Color.white.opacity(0.20) : Color.primary.opacity(0.16)), lineWidth: 1.2)
                )

            HStack(spacing: 3) {
                Text(title)
                    .font(.caption.weight(.bold))
                if value > 0 && value < GamepadReport.triggerMax {
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                }
            }
            .foregroundStyle(ratio > 0.45 || isDark ? .white : .primary)
            .allowsHitTesting(false)

            AnalogTriggerReceiver { normalized in
                onChange(normalized)
            }
        }
    }
}

private struct AnalogTriggerReceiver: UIViewRepresentable {
    let onChange: (Double) -> Void

    func makeUIView(context: Context) -> AnalogTriggerUIView {
        let view = AnalogTriggerUIView()
        view.onChange = onChange
        return view
    }

    func updateUIView(_ uiView: AnalogTriggerUIView, context: Context) {
        uiView.onChange = onChange
    }

    @MainActor
    final class AnalogTriggerUIView: UIView {
        var onChange: (Double) -> Void = { _ in }
        private var activeTouch: UITouch?
        private var startY: CGFloat = 0
        private var hasDragged = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = false
            isExclusiveTouch = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activeTouch == nil, let touch = touches.first else { return }
            activeTouch = touch
            startY = touch.location(in: self).y
            hasDragged = false
            GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.45, intensity: 0.72)
            onChange(1.0)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            let dy = activeTouch.location(in: self).y - startY
            if !hasDragged && abs(dy) < 10 { return }
            hasDragged = true
            let travel: CGFloat = 70.0
            let normalized = min(1.0, max(0.05, 0.55 + Double(dy / travel) * 0.55))
            onChange(normalized)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            hasDragged = false
            onChange(0.0)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            hasDragged = false
            onChange(0.0)
        }
    }
}

// MARK: - Native Concurrent Multi-Touch Building Blocks

struct MultiTouchPadButton<Label: View>: View {
    let isPressed: Bool
    let onPressChange: (Bool) -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        ZStack {
            label()
                .allowsHitTesting(false)
            TouchPressReceiver(onPressChange: onPressChange)
        }
    }
}

private struct TouchPressReceiver: UIViewRepresentable {
    let onPressChange: (Bool) -> Void

    func makeUIView(context: Context) -> TouchPressUIView {
        let view = TouchPressUIView()
        view.onPressChange = onPressChange
        return view
    }

    func updateUIView(_ uiView: TouchPressUIView, context: Context) {
        uiView.onPressChange = onPressChange
    }

    @MainActor
    final class TouchPressUIView: UIView {
        var onPressChange: (Bool) -> Void = { _ in }
        private var activeTouch: UITouch?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = false
            isExclusiveTouch = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activeTouch == nil, let touch = touches.first else { return }
            activeTouch = touch
            onPressChange(true)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            onPressChange(false)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            onPressChange(false)
        }
    }
}

enum StickClickPillPlacement {
    case leading
    case trailing
    case top
    case bottom
}

/// Unifies a thumbstick (`LS`/`RS`) with its clickable stick pill (`L3`/`R3`) using `ThumbstickClickCoordinator`:
/// - Press & drag directly on `L3`/`R3` -> holds click DOWN while steering the stick 360° (stick cap follows visually!).
/// - Double-tap & hold directly on the stick cap -> holds click DOWN while steering 360°.
/// - Multi-touch holding `L3`/`R3` with one finger while steering the stick with another finger works concurrently.
struct ClickableThumbstickCluster: View {
    let label: String
    let clickLabel: String
    let accent: Color
    let pillActiveColor: Color
    let stickSize: CGFloat
    var pillPlacement: StickClickPillPlacement = .trailing
    let isExternallyClicked: Bool
    let onClickChange: (Bool) -> Void
    let onStickChange: (Double, Double) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var coordinator = ThumbstickClickCoordinator()

    private var effectiveClicked: Bool {
        isExternallyClicked || coordinator.isClickPressed
    }

    private func syncOutputs(previousClick: Bool) {
        let nextClick = coordinator.isClickPressed
        if nextClick != previousClick {
            onClickChange(nextClick)
        }
        let vec = coordinator.effectiveVector
        onStickChange(vec.x, vec.y)
    }

    var body: some View {
        let stick = ThumbstickControl(
            label: label,
            clickedLabel: clickLabel,
            accent: accent,
            isClicked: effectiveClicked,
            externalOffset: (coordinator.isButtonHeld && coordinator.isButtonDragging)
                ? CGPoint(x: coordinator.buttonDragVector.x, y: coordinator.buttonDragVector.y)
                : nil,
            externalActive: coordinator.isButtonHeld && coordinator.isButtonDragging,
            onClickChange: { pressed in
                let prev = coordinator.isClickPressed
                coordinator.setStickClickHeld(pressed)
                syncOutputs(previousClick: prev)
            },
            onChange: { _, _ in },
            onStateUpdate: { x, y, active in
                let prev = coordinator.isClickPressed
                coordinator.updateStick(x: x, y: y, active: active)
                syncOutputs(previousClick: prev)
            }
        )
        .frame(width: stickSize, height: stickSize)

        let dragRadius = max(28.0, Double(stickSize) * 0.36)
        let pill = StickClickDragPill(
            title: clickLabel,
            isPressed: effectiveClicked,
            activeColor: pillActiveColor,
            dragRadius: dragRadius,
            onBeginPress: {
                let prev = coordinator.isClickPressed
                coordinator.beginButtonPress()
                syncOutputs(previousClick: prev)
            },
            onDragOffset: { dx, dy in
                let prev = coordinator.isClickPressed
                coordinator.updateButtonDrag(dx: dx, dy: dy, radius: dragRadius)
                syncOutputs(previousClick: prev)
            },
            onEndPress: {
                let prev = coordinator.isClickPressed
                coordinator.endButtonPress()
                syncOutputs(previousClick: prev)
            }
        )

        Group {
            switch pillPlacement {
            case .leading:
                HStack(spacing: 6) {
                    pill
                    stick
                }
            case .trailing:
                HStack(spacing: 6) {
                    stick
                    pill
                }
            case .top:
                VStack(spacing: 5) {
                    pill
                    stick
                }
            case .bottom:
                VStack(spacing: 5) {
                    stick
                    pill
                }
            }
        }
        .onDisappear {
            let prev = coordinator.isClickPressed
            coordinator.reset()
            syncOutputs(previousClick: prev)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                let prev = coordinator.isClickPressed
                coordinator.reset()
                syncOutputs(previousClick: prev)
            }
        }
    }
}

private struct StickClickDragPill: View {
    let title: String
    let isPressed: Bool
    let activeColor: Color
    let dragRadius: Double
    let onBeginPress: () -> Void
    let onDragOffset: (Double, Double) -> Void
    let onEndPress: () -> Void

    var body: some View {
        ZStack {
            Capsule()
                .fill(isPressed ? activeColor : Color.white.opacity(0.14))
                .overlay(
                    Capsule()
                        .strokeBorder(isPressed ? Color.white.opacity(0.85) : Color.white.opacity(0.24), lineWidth: 1.1)
                )
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .allowsHitTesting(false)

            StickClickDragReceiver(
                onBeginPress: onBeginPress,
                onDragOffset: onDragOffset,
                onEndPress: onEndPress
            )
        }
        .frame(width: 44, height: 24)
        .accessibilityLabel("\(title) 按下并拖动可同时操控摇杆")
    }
}

private struct StickClickDragReceiver: UIViewRepresentable {
    let onBeginPress: () -> Void
    let onDragOffset: (Double, Double) -> Void
    let onEndPress: () -> Void

    func makeUIView(context: Context) -> StickClickDragUIView {
        let view = StickClickDragUIView()
        view.onBeginPress = onBeginPress
        view.onDragOffset = onDragOffset
        view.onEndPress = onEndPress
        return view
    }

    func updateUIView(_ uiView: StickClickDragUIView, context: Context) {
        uiView.onBeginPress = onBeginPress
        uiView.onDragOffset = onDragOffset
        uiView.onEndPress = onEndPress
    }

    @MainActor
    final class StickClickDragUIView: UIView {
        var onBeginPress: () -> Void = {}
        var onDragOffset: (Double, Double) -> Void = { _, _ in }
        var onEndPress: () -> Void = {}

        private var activeTouch: UITouch?
        private var startPoint: CGPoint = .zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = false
            isExclusiveTouch = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activeTouch == nil, let touch = touches.first else { return }
            activeTouch = touch
            startPoint = touch.location(in: window ?? self)
            GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.88, intensity: 0.78)
            onBeginPress()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            let loc = activeTouch.location(in: window ?? self)
            onDragOffset(Double(loc.x - startPoint.x), Double(loc.y - startPoint.y))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            onEndPress()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            onEndPress()
        }
    }
}

struct ThumbstickControl: View {
    let label: String
    var clickedLabel: String? = nil
    let accent: Color
    var isPSPNub: Bool = false
    var darkHardware: Bool = true
    var isClicked: Bool = false
    var externalOffset: CGPoint? = nil
    var externalActive: Bool = false
    var onClickChange: ((Bool) -> Void)? = nil
    let onChange: (Double, Double) -> Void
    var onStateUpdate: ((Double, Double, Bool) -> Void)? = nil

    @State private var normalizedOffset: CGPoint = .zero
    @State private var isActive = false

    private var displayedOffset: CGPoint {
        isActive ? normalizedOffset : (externalOffset ?? normalizedOffset)
    }

    private var displayedActive: Bool {
        isActive || externalActive
    }

    var body: some View {
        GeometryReader { geo in
            let diameter = min(geo.size.width, geo.size.height)
            let knobDiameter = diameter * (isPSPNub ? 0.54 : 0.48)
            let maxTravel = (diameter - knobDiameter) * 0.5

            ZStack {
                // Recessed socket ring
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.black.opacity(0.85), Color.black.opacity(0.55)],
                            center: .center,
                            startRadius: diameter * 0.1,
                            endRadius: diameter * 0.5
                        )
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isClicked
                                    ? Color.orange
                                    : (displayedActive ? accent.opacity(0.85) : Color.white.opacity(0.16)),
                                lineWidth: (displayedActive || isClicked) ? 2.2 : 1.2
                            )
                    )

                // Textured thumbstick cap (visibly depresses when L3/R3 clicked and follows L3/R3 press-drag too)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: isClicked
                                ? [accent.opacity(0.85), accent.opacity(0.45)]
                                : (displayedActive
                                    ? [Color(white: 0.28), Color(white: 0.13)]
                                    : [Color(white: 0.22), Color(white: 0.09)]),
                            center: .topLeading,
                            startRadius: 2,
                            endRadius: knobDiameter * 0.65
                        )
                    )
                    .frame(width: knobDiameter, height: knobDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isClicked ? Color.white : (displayedActive ? accent : Color.white.opacity(isPSPNub ? 0.35 : 0.22)),
                                style: StrokeStyle(lineWidth: isClicked ? 2.2 : 1.8, dash: isPSPNub ? [3, 2] : [])
                            )
                    )
                    .shadow(color: .black.opacity(0.6), radius: isClicked ? 2 : 6, x: 0, y: isClicked ? 1 : 3)
                    .overlay {
                        Text(isClicked ? (clickedLabel ?? "\(label)3") : label)
                            .font(.system(size: isPSPNub ? 9 : 11, weight: .bold))
                            .foregroundStyle(isClicked ? .black : (displayedActive ? accent : Color.white.opacity(0.55)))
                    }
                    .scaleEffect(isClicked ? 0.90 : 1.0)
                    .offset(
                        x: displayedOffset.x * maxTravel,
                        y: displayedOffset.y * maxTravel
                    )
                    .animation(.interactiveSpring(response: 0.12, dampingFraction: 0.80), value: displayedOffset)
                    .animation(.easeOut(duration: 0.09), value: isClicked)

                ThumbstickTouchReceiver(
                    onUpdate: { point, active in
                        isActive = active
                        normalizedOffset = point
                        if let onStateUpdate {
                            onStateUpdate(Double(point.x), Double(point.y), active)
                        } else {
                            onChange(Double(point.x), Double(point.y))
                        }
                    },
                    onClickChange: onClickChange
                )
            }
            .frame(width: diameter, height: diameter)
        }
    }
}

private struct ThumbstickTouchReceiver: UIViewRepresentable {
    let onUpdate: (CGPoint, Bool) -> Void
    var onClickChange: ((Bool) -> Void)? = nil

    func makeUIView(context: Context) -> ThumbstickTouchUIView {
        let view = ThumbstickTouchUIView()
        view.onUpdate = onUpdate
        view.onClickChange = onClickChange
        return view
    }

    func updateUIView(_ uiView: ThumbstickTouchUIView, context: Context) {
        uiView.onUpdate = onUpdate
        uiView.onClickChange = onClickChange
    }

    @MainActor
    final class ThumbstickTouchUIView: UIView {
        var onUpdate: (CGPoint, Bool) -> Void = { _, _ in }
        var onClickChange: ((Bool) -> Void)?
        private var activeTouch: UITouch?
        private var startPoint: CGPoint = .zero
        private var startTime: TimeInterval = 0
        private var maxTravel: CGFloat = 0
        private var lastTapEndTime: TimeInterval = 0
        private var isClickHeld = false
        private var pulseTask: Task<Void, Never>?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = false
            isExclusiveTouch = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activeTouch == nil, let touch = touches.first else { return }
            activeTouch = touch
            startPoint = touch.location(in: self)
            startTime = touch.timestamp
            maxTravel = 0

            // Double-tap & hold on the thumbstick engages continuous L3/R3 click while moving!
            if onClickChange != nil && (touch.timestamp - lastTapEndTime) <= 0.34 {
                pulseTask?.cancel()
                isClickHeld = true
                GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.90, intensity: 0.80)
                onClickChange?(true)
            }

            // Do not snap axis to extreme if tapping the center cap; emit smoothly once offset > tiny deadzone.
            emit(for: touch, active: true)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            let loc = activeTouch.location(in: self)
            maxTravel = max(maxTravel, hypot(loc.x - startPoint.x, loc.y - startPoint.y))
            emit(for: activeTouch, active: true)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            let duration = activeTouch.timestamp - startTime
            self.activeTouch = nil
            onUpdate(.zero, false)

            if isClickHeld {
                isClickHeld = false
                onClickChange?(false)
                lastTapEndTime = 0
                return
            }

            // Quick single tap on the thumbstick cap fires a crisp L3/R3 click pulse.
            if let onClickChange, maxTravel <= 10.0 && duration <= 0.24 {
                lastTapEndTime = activeTouch.timestamp
                GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.90, intensity: 0.78)
                pulseTask?.cancel()
                onClickChange(true)
                pulseTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 90_000_000)
                    guard !Task.isCancelled else { return }
                    onClickChange(false)
                }
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let activeTouch, touches.contains(activeTouch) else { return }
            self.activeTouch = nil
            onUpdate(.zero, false)
            if isClickHeld {
                isClickHeld = false
                onClickChange?(false)
            }
        }

        private func emit(for touch: UITouch, active: Bool) {
            let radius = max(1, min(bounds.width, bounds.height) * 0.36)
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let location = touch.location(in: self)
            var dx = (location.x - center.x) / radius
            var dy = (location.y - center.y) / radius
            let dist = hypot(dx, dy)
            // Tiny inner deadzone so tapping the center cap for L3/R3 does not nudge the camera/character.
            if onClickChange != nil && dist < 0.14 && maxTravel < 6.0 {
                onUpdate(.zero, active)
                return
            }
            if dist > 1.0 {
                dx /= dist
                dy /= dist
            }
            onUpdate(CGPoint(x: dx, y: dy), active)
        }
    }
}

enum DPadVisualStyle {
    case xboxDish
    case joyConDots
    case pspSplit
}

struct DPadControl: View {
    @Environment(\.colorScheme) private var colorScheme
    let activeDirection: GamepadHatDirection
    let accent: Color
    let style: DPadVisualStyle
    let onChange: (GamepadHatDirection) -> Void

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let armWidth = size * 0.30
            ZStack {
                switch style {
                case .xboxDish:
                    // Authentic Xbox Series X|S faceted circular hybrid D-Pad dish (Carbon Black / Robot White)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: isDark
                                    ? [Color(white: 0.16), Color(white: 0.08)]
                                    : [Color(white: 0.90), Color(white: 0.80)],
                                center: .center,
                                startRadius: 4,
                                endRadius: size * 0.5
                            )
                        )
                        .overlay(Circle().strokeBorder(isDark ? Color.white.opacity(0.18) : Color.primary.opacity(0.16), lineWidth: 1.5))

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isDark ? Color(white: 0.22) : Color(white: 0.96))
                        .frame(width: armWidth, height: size * 0.78)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isDark ? Color(white: 0.22) : Color(white: 0.96))
                        .frame(width: size * 0.78, height: armWidth)
                    Circle()
                        .fill(isDark ? Color(white: 0.13) : Color(white: 0.85))
                        .frame(width: armWidth * 0.7, height: armWidth * 0.7)

                    directionGlyph("chevron.up", active: isUpActive).offset(y: -size * 0.28)
                    directionGlyph("chevron.down", active: isDownActive).offset(y: size * 0.28)
                    directionGlyph("chevron.left", active: isLeftActive).offset(x: -size * 0.28)
                    directionGlyph("chevron.right", active: isRightActive).offset(x: size * 0.28)

                case .joyConDots:
                    let dotSize = size * 0.30
                    joyConDot("arrowtriangle.up.fill", active: isUpActive, size: dotSize).offset(y: -size * 0.31)
                    joyConDot("arrowtriangle.down.fill", active: isDownActive, size: dotSize).offset(y: size * 0.31)
                    joyConDot("arrowtriangle.left.fill", active: isLeftActive, size: dotSize).offset(x: -size * 0.31)
                    joyConDot("arrowtriangle.right.fill", active: isRightActive, size: dotSize).offset(x: size * 0.31)

                case .pspSplit:
                    Circle()
                        .fill(isDark ? Color.black.opacity(0.45) : Color.primary.opacity(0.08))
                        .overlay(Circle().strokeBorder(isDark ? Color.white.opacity(0.10) : Color.primary.opacity(0.12), lineWidth: 1))
                    let petalW = size * 0.28
                    let petalH = size * 0.31
                    pspPetal("arrowtriangle.up.fill", active: isUpActive, width: petalW, height: petalH).offset(y: -size * 0.28)
                    pspPetal("arrowtriangle.down.fill", active: isDownActive, width: petalW, height: petalH).offset(y: size * 0.28)
                    pspPetal("arrowtriangle.left.fill", active: isLeftActive, width: petalH, height: petalW).offset(x: -size * 0.28)
                    pspPetal("arrowtriangle.right.fill", active: isRightActive, width: petalH, height: petalW).offset(x: size * 0.28)
                }

                ThumbstickTouchReceiver { point, active in
                    if !active {
                        onChange(.centered)
                    } else {
                        let next = GamepadHatDirection(dx: Double(point.x), dy: Double(point.y), deadzone: 0.22)
                        if next != activeDirection && next != .centered {
                            GamepadHapticsEngine.shared.playButtonClick(sharpness: 0.85, intensity: 0.45)
                        }
                        onChange(next)
                    }
                }
            }
            .frame(width: size, height: size)
        }
    }

    private func joyConDot(_ symbol: String, active: Bool, size: CGFloat) -> some View {
        Circle()
            .fill(active ? Color.white : Color(red: 0.11, green: 0.12, blue: 0.14))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(active ? .black : Color.white.opacity(0.8))
            }
    }

    private func pspPetal(_ symbol: String, active: Bool, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(active ? accent : (isDark ? Color(red: 0.14, green: 0.15, blue: 0.18) : Color(uiColor: .systemBackground)))
            .frame(width: width, height: height)
            .shadow(color: .black.opacity(isDark ? 0.45 : 0.15), radius: 3, x: 0, y: 2)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isDark ? Color.white.opacity(0.22) : Color.primary.opacity(0.16), lineWidth: 1)
            )
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(active ? .white : (isDark ? Color.white.opacity(0.75) : .primary))
            }
    }

    private var isUpActive: Bool {
        activeDirection == .up || activeDirection == .upLeft || activeDirection == .upRight
    }

    private var isDownActive: Bool {
        activeDirection == .down || activeDirection == .downLeft || activeDirection == .downRight
    }

    private var isLeftActive: Bool {
        activeDirection == .left || activeDirection == .upLeft || activeDirection == .downLeft
    }

    private var isRightActive: Bool {
        activeDirection == .right || activeDirection == .upRight || activeDirection == .downRight
    }

    private func directionGlyph(_ name: String, active: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(active ? accent : (isDark ? Color.white.opacity(0.65) : Color.primary.opacity(0.65)))
    }
}
