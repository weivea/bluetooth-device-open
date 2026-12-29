import BLEHIDOpenCore
import SwiftUI
import UIKit

/// Sleek frosted floating keyboard trigger button shared by both Combo (键鼠一体) and Air Mouse (飞行键鼠).
struct FloatingKeyboardButton: View {
    var accentColor: Color = .blue
    let action: () -> Void

    var body: some View {
        Button {
            HapticFeedback.selection()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text("键盘")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(accentColor.gradient)
                    .shadow(color: accentColor.opacity(0.38), radius: 10, x: 0, y: 4)
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("弹出全功能蓝牙键盘")
    }
}

/// Slide-up full-featured Bluetooth keyboard overlay shared by Combo (键鼠一体) and Air Mouse (飞行键鼠).
///
/// Defaults to the complete self-drawn physical QWERTY keyboard (including F1–F12, Ins/PrtSc,
/// Home/End/PgUp/PgDn, Caps Lock with green LED, all US symbols, modifiers, and arrows),
/// with one-tap switching to boxless system `UIKeyInput` direct typing, clipboard send, and
/// active dismissal via the top-right collapse button or tapping the dimmed backdrop.
struct FullKeyboardOverlayView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var keystrokeEcho = KeystrokeEchoState()

    @Binding var isPresented: Bool
    var subtitleNotice: String? = nil

    @AppStorage(AppSettingsKey.keyboardInputStyle) private var inputStyleRaw = AppSettingsDefault.keyboardInputStyle
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var isDirectKeyboardActive = false
    @State private var showProChineseHook = false

    private var inputStyle: KeyboardInputStyle {
        KeyboardInputStyle(rawValue: inputStyleRaw) ?? .physicalBoard
    }

    private var platform: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private func resolveIsLandscape(fallbackSize: CGSize) -> Bool {
        if verticalSizeClass == .compact {
            return true
        }
        // Always derive orientation from the keyboard-unaffected window/screen bounds so taller
        // system keyboards (e.g. Emoji + Search bar on iOS 18–27) never shrink `geo.size.height`
        // below `geo.size.width` and falsely flip portrait into landscape!
        if let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene) {
            let bounds = windowScene.coordinateSpace.bounds
            return bounds.width > bounds.height
        }
        return fallbackSize.width > fallbackSize.height
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = resolveIsLandscape(fallbackSize: geo.size)
            ZStack(alignment: .bottom) {
                // Dimmed scrim: tapping anywhere above the keyboard collapses it cleanly
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        dismissKeyboard()
                    }

                keyboardSheetPanel(size: geo.size, isLandscape: isLandscape)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-previewSystemKeyboard") {
                inputStyleRaw = KeyboardInputStyle.systemDirect.rawValue
            } else if args.contains("-previewPhysicalKeyboard") {
                inputStyleRaw = KeyboardInputStyle.physicalBoard.rawValue
            }
            #endif
            if inputStyle == .systemDirect {
                isDirectKeyboardActive = true
            }
        }
        .onDisappear {
            isDirectKeyboardActive = false
        }
        .onChange(of: inputStyleRaw) { _, newRaw in
            let next = KeyboardInputStyle(rawValue: newRaw) ?? .physicalBoard
            isDirectKeyboardActive = (next == .systemDirect)
        }
        .sheet(isPresented: $showProChineseHook) {
            ProUpgradeShowcaseSheet(
                initialSlide: .smoothTrackpad,
                triggeredFeatureName: AppL10n.tr("全语种系统输入法与语音直输")
            )
        }
    }

    private func keyboardSheetPanel(size: CGSize, isLandscape: Bool) -> some View {
        let physicalHeight: CGFloat = isLandscape
            ? min(296, max(230, size.height - 102))
            : min(360, max(306, size.height * 0.48))

        return VStack(spacing: isLandscape ? 6 : 8) {
            // Drag handle bar (only in portrait to save vertical height in landscape)
            if !isLandscape {
                Capsule()
                    .fill(Color.secondary.opacity(0.35))
                    .frame(width: 38, height: 4)
                    .padding(.top, 6)
            }

            // Header: airy portrait layout + explicit 54pt right clearance in landscape for top-right Settings FAB
            headerBar(isLandscape: isLandscape)
                .padding(.top, isLandscape ? 6 : 0)
                .padding(.trailing, isLandscape ? 54 : 0)

            // In landscape, subtitleNotice is rendered inline inside headerBar to save vertical space above the system keyboard
            if !isLandscape, let subtitleNotice {
                HStack(spacing: 5) {
                    Image(systemName: "pause.circle.fill")
                        .font(.caption2)
                    Text(subtitleNotice)
                        .font(.caption2.weight(.medium))
                }
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }

            if isLandscape {
                // Single unified scrollable utility bar in landscape keeps the 60% board tall and spacious
                landscapeUnifiedStrip
            } else {
                // Two distinct airy strips in portrait
                shortcutsStrip
                functionAndExtendedKeysStrip
            }

            // Main Keyboard Body
            switch inputStyle {
            case .physicalBoard:
                PhysicalKeyboardView(echo: keystrokeEcho)
                    .frame(height: physicalHeight)
            case .systemDirect:
                // Use AnyLayout so DirectTypingControlBar keeps a single stable SwiftUI identity
                // across orientation/height changes and never tears down the active system keyboard.
                let containerLayout = isLandscape
                    ? AnyLayout(HStackLayout(spacing: 6))
                    : AnyLayout(VStackLayout(spacing: 6))
                containerLayout {
                    if isLandscape {
                        systemQuickNavKeys(expandToFill: false)
                    }
                    DirectTypingControlBar(
                        isKeyboardActive: $isDirectKeyboardActive,
                        echo: keystrokeEcho,
                        idlePrompt: isLandscape ? AppL10n.tr("轻点唤起系统键盘") : AppL10n.tr("轻点唤起系统键盘直输"),
                        activePrompt: AppL10n.tr("系统键盘直输中 · 敲击即同步"),
                        compact: isLandscape,
                        showClipboardButton: false
                    )
                    if !isLandscape {
                        systemQuickNavKeys(expandToFill: true)
                    }
                }
                .padding(.vertical, isLandscape ? 2 : 0)
                .padding(.top, isLandscape ? 0 : 2)
            }
        }
        .padding(.horizontal, isLandscape ? 10 : 8)
        .padding(.bottom, isLandscape ? 6 : 8)
        .frame(width: size.width)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
                style: .continuous
            )
            .fill(Color(uiColor: .systemBackground))
            .shadow(color: .black.opacity(0.28), radius: 20, x: 0, y: -6)
        )
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
                style: .continuous
            )
            .strokeBorder(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.8)
            .allowsHitTesting(false)
        }
    }

    private func headerBar(isLandscape: Bool) -> some View {
        HStack(spacing: 8) {
            // Host Caps Lock LED capsule
            ledMini("CAPS", active: controller.hostLEDState.contains(.capsLock))
                .padding(.horizontal, 9)
                .frame(height: 30)
                .background(Capsule().fill(Color(uiColor: .secondarySystemBackground)))

            if isLandscape, subtitleNotice != nil {
                HStack(spacing: 4) {
                    Image(systemName: "pause.circle.fill")
                        .font(.caption2)
                    Text("空鼠已冻结")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.orange)
                .padding(.horizontal, 8)
                .frame(height: 30)
                .background(Capsule().fill(Color.orange.opacity(0.14)))
            }

            if !keystrokeEcho.displayText.isEmpty {
                Text(keystrokeEcho.displayText)
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .frame(maxWidth: 110)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .transition(.opacity)
            }

            Spacer(minLength: 4)

            // Tasteful Pro feature hook right where users wish for native Chinese & Voice Dictation typing
            Button {
                HapticFeedback.selection()
                showProChineseHook = true
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text("全语种/语音")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .frame(height: 30)
                .background(Capsule().fill(Color(red: 0.84, green: 0.67, blue: 0.34).opacity(0.16)))
                .foregroundStyle(Color(red: 0.72, green: 0.54, blue: 0.18))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("了解 BT 外设 Pro 全语种系统输入法与语音直输功能")

            // Compact single-pill style toggle (~74pt instead of 146pt segmented control!)
            Button {
                HapticFeedback.selection()
                let next: KeyboardInputStyle = (inputStyle == .physicalBoard) ? .systemDirect : .physicalBoard
                inputStyleRaw = next.rawValue
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: inputStyle == .physicalBoard ? "keyboard" : "textformat.abc")
                        .font(.caption2.weight(.semibold))
                    Text(inputStyle == .physicalBoard ? AppL10n.tr("切换系统键盘") : AppL10n.tr("切换实体键盘"))
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(
                    Capsule()
                        .fill(Color(uiColor: .secondarySystemBackground))
                )
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("切换实体键盘与系统键盘")

            Button {
                sendClipboardDirect()
            } label: {
                Image(systemName: "doc.on.clipboard")
                    .font(.caption.weight(.semibold))
                    .frame(width: 34, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )
                    .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("发送手机剪贴板内容")

            Button {
                dismissKeyboard()
            } label: {
                Label("收起", systemImage: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.15))
                    )
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收起全功能键盘")
        }
        .frame(minHeight: isLandscape ? 36 : 34)
        .animation(.easeInOut(duration: 0.16), value: keystrokeEcho.displayText)
    }

    private var landscapeUnifiedStrip: some View {
        let extendedKeys: [(String, HIDHoldAction)] = [
            ("Fn", .consumer(.acKeyboardLayoutSelect)),
            ("Del", .key(.forwardDelete)), ("Home", .key(.home)), ("End", .key(.end)), ("PgUp", .key(.pageUp)), ("PgDn", .key(.pageDown)),
            ("F1", .key(.f1)), ("F2", .key(.f2)), ("F3", .key(.f3)), ("F4", .key(.f4)), ("F5", .key(.f5)), ("F6", .key(.f6)),
            ("F7", .key(.f7)), ("F8", .key(.f8)), ("F9", .key(.f9)), ("F10", .key(.f10)), ("F11", .key(.f11)), ("F12", .key(.f12)),
            ("Ins", .key(.insert)), ("PrtSc", .key(.printScreen))
        ]
        let appSwitchAction: HIDHoldAction = platform == .androidTablet
            ? .shortcut(keyCode: .tab, modifiers: .leftGUI)
            : .shortcut(keyCode: .tab, modifiers: platform.appSwitchModifier)
        let appSwitchTitle = platform == .androidTablet ? AppL10n.tr("多任务") : AppL10n.tr("切应用")

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                platformToggleChip

                shortcutChip(AppL10n.tr("复制"), icon: "doc.on.doc", action: .shortcut(keyCode: .c, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("粘贴"), icon: "doc.on.clipboard", action: .shortcut(keyCode: .v, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("撤销"), icon: "arrow.uturn.backward", action: .shortcut(keyCode: .z, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("全选"), icon: "selection.pin.in.out", action: .shortcut(keyCode: .a, modifiers: platform.primaryModifier))
                shortcutChip(appSwitchTitle, icon: "rectangle.stack", action: appSwitchAction)

                Divider()
                    .frame(height: 18)

                ForEach(extendedKeys, id: \.0) { label, action in
                    extendedKeyPill(label, action: action)
                }
            }
        }
    }

    private var shortcutsStrip: some View {
        let appSwitchAction: HIDHoldAction = platform == .androidTablet
            ? .shortcut(keyCode: .tab, modifiers: .leftGUI)
            : .shortcut(keyCode: .tab, modifiers: platform.appSwitchModifier)
        let appSwitchTitle = platform == .androidTablet ? AppL10n.tr("多任务") : AppL10n.tr("切应用")

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                platformToggleChip

                shortcutChip(AppL10n.tr("复制"), icon: "doc.on.doc", action: .shortcut(keyCode: .c, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("粘贴"), icon: "doc.on.clipboard", action: .shortcut(keyCode: .v, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("剪切"), icon: "scissors", action: .shortcut(keyCode: .x, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("撤销"), icon: "arrow.uturn.backward", action: .shortcut(keyCode: .z, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("全选"), icon: "selection.pin.in.out", action: .shortcut(keyCode: .a, modifiers: platform.primaryModifier))
                shortcutChip(AppL10n.tr("查找"), icon: "magnifyingglass", action: .shortcut(keyCode: .f, modifiers: platform.primaryModifier))
                shortcutChip(appSwitchTitle, icon: "rectangle.stack", action: appSwitchAction)
                if !controller.effectiveModifiers.isEmpty {
                    Button("重置修饰") {
                        HapticFeedback.selection()
                        controller.clearAllModifiers()
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.accentColor.opacity(0.18)))
                    .foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private var functionAndExtendedKeysStrip: some View {
        let keys: [(String, HIDHoldAction)] = [
            ("Fn", .consumer(.acKeyboardLayoutSelect)),
            ("Del", .key(.forwardDelete)), ("Home", .key(.home)), ("End", .key(.end)), ("PgUp", .key(.pageUp)), ("PgDn", .key(.pageDown)),
            ("F1", .key(.f1)), ("F2", .key(.f2)), ("F3", .key(.f3)), ("F4", .key(.f4)),
            ("F5", .key(.f5)), ("F6", .key(.f6)), ("F7", .key(.f7)), ("F8", .key(.f8)),
            ("F9", .key(.f9)), ("F10", .key(.f10)), ("F11", .key(.f11)), ("F12", .key(.f12)),
            ("Ins", .key(.insert)), ("PrtSc", .key(.printScreen)), ("Pause", .key(.pause))
        ]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(keys, id: \.0) { label, action in
                    extendedKeyPill(label, action: action)
                }
            }
        }
    }

    private func systemQuickNavKeys(expandToFill: Bool) -> some View {
        let keys: [(title: String?, symbol: String?, label: String, code: HIDKeyCode, minWidth: CGFloat)] = [
            ("Esc", nil, "Esc", .escape, 42),
            ("Tab", nil, "Tab", .tab, 42),
            ("-", nil, "-", .minus, 34),
            ("=", nil, "=", .equal, 34),
            (nil, "arrow.left", "←", .leftArrow, 36),
            (nil, "arrow.right", "→", .rightArrow, 36)
        ]

        return HStack(spacing: 5) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                HIDHoldActionTouchView(
                    action: .key(key.code),
                    onPressDown: { keystrokeEcho.recordBadge(key.label) }
                ) { isPressed in
                    Group {
                        if let symbol = key.symbol {
                            Image(systemName: symbol)
                                .font(.caption.weight(.semibold))
                        } else if let title = key.title {
                            Text(title)
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: expandToFill ? .infinity : nil)
                    .frame(minWidth: expandToFill ? nil : key.minWidth, minHeight: 32, maxHeight: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isPressed ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isPressed ? Color.accentColor : Color(uiColor: .separator).opacity(0.28),
                                lineWidth: 0.7
                            )
                    )
                    .foregroundStyle(isPressed ? .white : .primary)
                    .scaleEffect(isPressed ? 0.95 : 1.0)
                    .animation(.easeOut(duration: 0.08), value: isPressed)
                }
                .frame(maxWidth: expandToFill ? .infinity : nil)
                .frame(minWidth: expandToFill ? nil : key.minWidth, minHeight: 32, maxHeight: 32)
                .accessibilityLabel(key.label)
            }
        }
    }

    private func extendedKeyPill(_ label: String, action: HIDHoldAction) -> some View {
        HIDHoldActionTouchView(
            action: action,
            onPressDown: { keystrokeEcho.recordBadge(label) }
        ) { isPressed in
            Text(label)
                .font(.caption2.monospaced().weight(.semibold))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isPressed ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isPressed ? Color.accentColor : Color(uiColor: .separator).opacity(0.35),
                            lineWidth: 0.6
                        )
                )
                .foregroundStyle(isPressed ? .white : .primary)
                .scaleEffect(isPressed ? 0.95 : 1.0)
                .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(label)
    }

    private func ledMini(_ label: String, active: Bool) -> some View {
        HStack(spacing: 3) {
            Circle()
                .fill(active ? Color.green : Color.secondary.opacity(0.3))
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(active ? .primary : .secondary)
        }
    }

    private var platformToggleChip: some View {
        let current = platform
        let isApple = current.usesAppleModifiers
        return Menu {
            ForEach(HostDeviceType.allCases) { type in
                Button {
                    HapticFeedback.selection()
                    if let targetID = controller.activeHost?.id ?? controller.focusedHostID {
                        controller.setHostDeviceType(type, for: targetID)
                    }
                    shortcutPlatformRaw = type.rawValue
                    keystrokeEcho.recordBadge(type.displayName)
                } label: {
                    if type == current {
                        Label(type.displayName, systemImage: "checkmark")
                    } else {
                        Label(type.displayName, systemImage: type.systemImage)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: current.systemImage)
                    .font(.caption2.weight(.bold))
                Text(current.shortName)
                    .font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isApple ? Color.blue.opacity(0.16) : Color.teal.opacity(0.18))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isApple ? Color.blue.opacity(0.45) : Color.teal.opacity(0.45), lineWidth: 0.8)
            )
            .foregroundStyle(isApple ? .blue : .teal)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换目标设备类型：当前 \(current.displayName)")
    }

    private func shortcutChip(_ title: String, icon: String, action: HIDHoldAction) -> some View {
        HIDHoldActionTouchView(
            action: action,
            onPressDown: { keystrokeEcho.recordBadge(title) }
        ) { isPressed in
            Label(title, systemImage: icon)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isPressed ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
                )
                .foregroundStyle(isPressed ? .white : .primary)
                .scaleEffect(isPressed ? 0.95 : 1.0)
                .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(title)
    }

    private func sendClipboardDirect() {
        guard let raw = UIPasteboard.general.string, !raw.isEmpty else {
            HapticFeedback.selection()
            keystrokeEcho.recordBadge(AppL10n.tr("剪贴板空"))
            return
        }
        let sendable = raw.filter { USKeyboardLayout.keyStroke(for: $0) != nil }
        guard !sendable.isEmpty else {
            HapticFeedback.selection()
            keystrokeEcho.recordBadge(AppL10n.tr("无ASCII"))
            return
        }
        HapticFeedback.light()
        controller.typeText(sendable)
        keystrokeEcho.recordBadge(AppL10n.tr("发%@字", "\(sendable.count)"))
    }

    private func dismissKeyboard() {
        HapticFeedback.selection()
        isDirectKeyboardActive = false
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isPresented = false
        }
    }
}
