import BLEHIDOpenCore
import SwiftUI
import UIKit

/// Self-drawn full-featured physical QWERTY hardware keyboard (zero system keyboard pop-up).
///
/// Adapts between a complete 10-column portrait keyboard (with every desktop alphanumeric,
/// symbol, modifier, Caps Lock, navigation, and arrow key) and a full 60% mechanical layout
/// in landscape, with live Shift legend switching, green Caps LED, and hold-to-repeat keys.
struct PhysicalKeyboardView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @ObservedObject var echo: KeystrokeEchoState
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    private var isMacPlatform: Bool {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw).usesAppleModifiers
    }

    private var isShifted: Bool {
        controller.effectiveModifiers.contains(.leftShift) || controller.effectiveModifiers.contains(.rightShift)
    }

    private var isCapsOn: Bool {
        controller.hostLEDState.contains(.capsLock)
    }

    private var showsUppercaseLetters: Bool {
        isShifted != isCapsOn
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            Group {
                if isLandscape {
                    landscapeSixtyPercentBoard(size: geo.size)
                } else {
                    portraitBoard(size: geo.size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func unitWidth(totalWidth: CGFloat, units: CGFloat, keyCount: Int, spacing: CGFloat) -> CGFloat {
        let usable = max(60, totalWidth - spacing * CGFloat(max(0, keyCount - 1)))
        return usable / max(1, units)
    }

    // MARK: - Complete Portrait 7-Row Full-Function Keyboard (every key >= 34pt wide)

    private func portraitBoard(size: CGSize) -> some View {
        let rowSpacing: CGFloat = 6
        let keySpacing: CGFloat = 4
        let w = size.width
        let rowHeight = max(38, min(48, (size.height - rowSpacing * 6) / 6.85))

        let u10 = unitWidth(totalWidth: w, units: 10, keyCount: 10, spacing: keySpacing)
        let uRow2 = unitWidth(totalWidth: w - 16, units: 9, keyCount: 9, spacing: keySpacing)
        let uRow3 = unitWidth(totalWidth: w, units: 9.9, keyCount: 9, spacing: keySpacing)
        let uRow5 = unitWidth(totalWidth: w, units: 9.0, keyCount: 8, spacing: keySpacing)
        let uRow6 = unitWidth(totalWidth: w, units: 9.5, keyCount: 5, spacing: keySpacing)

        return VStack(spacing: rowSpacing) {
            // Row 0: Numbers 1..0 (10 keys, >=34pt each)
            HStack(spacing: keySpacing) {
                charKey("1", shifted: "!", .digit1, width: u10)
                charKey("2", shifted: "@", .digit2, width: u10)
                charKey("3", shifted: "#", .digit3, width: u10)
                charKey("4", shifted: "$", .digit4, width: u10)
                charKey("5", shifted: "%", .digit5, width: u10)
                charKey("6", shifted: "^", .digit6, width: u10)
                charKey("7", shifted: "&", .digit7, width: u10)
                charKey("8", shifted: "*", .digit8, width: u10)
                charKey("9", shifted: "(", .digit9, width: u10)
                charKey("0", shifted: ")", .digit0, width: u10)
            }
            .frame(height: rowHeight * 0.92)

            // Row 1: Q..P (10 keys)
            HStack(spacing: keySpacing) {
                letterKey("q", .q, width: u10)
                letterKey("w", .w, width: u10)
                letterKey("e", .e, width: u10)
                letterKey("r", .r, width: u10)
                letterKey("t", .t, width: u10)
                letterKey("y", .y, width: u10)
                letterKey("u", .u, width: u10)
                letterKey("i", .i, width: u10)
                letterKey("o", .o, width: u10)
                letterKey("p", .p, width: u10)
            }
            .frame(height: rowHeight)

            // Row 2: A..L (9 keys, gentle natural stagger)
            HStack(spacing: keySpacing) {
                letterKey("a", .a, width: uRow2)
                letterKey("s", .s, width: uRow2)
                letterKey("d", .d, width: uRow2)
                letterKey("f", .f, width: uRow2)
                letterKey("g", .g, width: uRow2)
                letterKey("h", .h, width: uRow2)
                letterKey("j", .j, width: uRow2)
                letterKey("k", .k, width: uRow2)
                letterKey("l", .l, width: uRow2)
            }
            .padding(.horizontal, 8)
            .frame(height: rowHeight)

            // Row 3: Shift + Z..M + Backspace (9 keys)
            HStack(spacing: keySpacing) {
                modifierKey("⇧", .leftShift, width: uRow3 * 1.45)
                letterKey("z", .z, width: uRow3)
                letterKey("x", .x, width: uRow3)
                letterKey("c", .c, width: uRow3)
                letterKey("v", .v, width: uRow3)
                letterKey("b", .b, width: uRow3)
                letterKey("n", .n, width: uRow3)
                letterKey("m", .m, width: uRow3)
                repeatableActionKey(icon: "delete.left", badge: "⌫", code: .backspace, width: uRow3 * 1.45)
            }
            .frame(height: rowHeight)

            // Row 4: All 10 primary US punctuation keys cleanly aligned on the 10-column grid
            HStack(spacing: keySpacing) {
                charKey("-", shifted: "_", .minus, width: u10)
                charKey("=", shifted: "+", .equal, width: u10)
                charKey("[", shifted: "{", .leftBracket, width: u10)
                charKey("]", shifted: "}", .rightBracket, width: u10)
                charKey("\\", shifted: "|", .backslash, width: u10)
                charKey(";", shifted: ":", .semicolon, width: u10)
                charKey("'", shifted: "\"", .quote, width: u10)
                charKey(",", shifted: "<", .comma, width: u10)
                charKey(".", shifted: ">", .period, width: u10)
                charKey("/", shifted: "?", .slash, width: u10)
            }
            .frame(height: rowHeight * 0.92)

            // Row 5: Esc, Tab, Caps (with LED), `, and 4-Way Arrows (8 spacious keys, 37-52pt each)
            HStack(spacing: keySpacing) {
                actionKey("Esc", code: .escape, width: uRow5 * 1.15)
                actionKey("Tab", code: .tab, width: uRow5 * 1.15)
                capsLockKey(width: uRow5 * 1.35)
                charKey("`", shifted: "~", .grave, width: uRow5 * 0.95)
                repeatableActionKey(icon: "arrow.left", badge: "←", code: .leftArrow, width: uRow5 * 1.1)
                repeatableActionKey(icon: "arrow.up", badge: "↑", code: .upArrow, width: uRow5 * 1.1)
                repeatableActionKey(icon: "arrow.down", badge: "↓", code: .downArrow, width: uRow5 * 1.1)
                repeatableActionKey(icon: "arrow.right", badge: "→", code: .rightArrow, width: uRow5 * 1.1)
            }
            .frame(height: rowHeight * 0.95)

            // Row 6: Spacious Modifiers + Wide Space + Return (5 ergonomic bottom keys)
            HStack(spacing: keySpacing) {
                modifierKey("Ctrl", .leftControl, width: uRow6 * 1.25)
                modifierKey("Alt", .leftAlt, width: uRow6 * 1.15)
                modifierKey(isMacPlatform ? "⌘" : "Win", .leftGUI, width: uRow6 * 1.15)
                repeatableActionKey(title: "Space", badge: "␣", code: .space, width: uRow6 * 3.95)
                actionKey("↵", code: .return, accent: true, width: uRow6 * 2.0)
            }
            .frame(height: rowHeight)
        }
    }

    // MARK: - Landscape Full 60% Physical Keyboard

    private func landscapeSixtyPercentBoard(size: CGSize) -> some View {
        let rowSpacing: CGFloat = 6
        let keySpacing: CGFloat = 5
        let w = size.width
        let rowHeight = max(40, min(60, (size.height - rowSpacing * 4) / 5.0))

        let u0 = unitWidth(totalWidth: w, units: 14.85, keyCount: 14, spacing: keySpacing)
        let u1 = unitWidth(totalWidth: w, units: 14.8, keyCount: 14, spacing: keySpacing)
        let u2 = unitWidth(totalWidth: w, units: 14.8, keyCount: 13, spacing: keySpacing)
        let u3 = unitWidth(totalWidth: w, units: 14.55, keyCount: 13, spacing: keySpacing)
        let u4 = unitWidth(totalWidth: w, units: 14.0, keyCount: 8, spacing: keySpacing)

        return VStack(spacing: rowSpacing) {
            // Row 0: Esc + 1..0 - = Backspace
            HStack(spacing: keySpacing) {
                actionKey("Esc", code: .escape, width: u0 * 1.15)
                charKey("1", shifted: "!", .digit1, width: u0)
                charKey("2", shifted: "@", .digit2, width: u0)
                charKey("3", shifted: "#", .digit3, width: u0)
                charKey("4", shifted: "$", .digit4, width: u0)
                charKey("5", shifted: "%", .digit5, width: u0)
                charKey("6", shifted: "^", .digit6, width: u0)
                charKey("7", shifted: "&", .digit7, width: u0)
                charKey("8", shifted: "*", .digit8, width: u0)
                charKey("9", shifted: "(", .digit9, width: u0)
                charKey("0", shifted: ")", .digit0, width: u0)
                charKey("-", shifted: "_", .minus, width: u0)
                charKey("=", shifted: "+", .equal, width: u0)
                repeatableActionKey(icon: "delete.left", badge: "⌫", code: .backspace, width: u0 * 1.7)
            }
            .frame(height: rowHeight)

            // Row 1: Tab + Q..P [ ] \
            HStack(spacing: keySpacing) {
                actionKey("Tab", code: .tab, width: u1 * 1.4)
                letterKey("q", .q, width: u1)
                letterKey("w", .w, width: u1)
                letterKey("e", .e, width: u1)
                letterKey("r", .r, width: u1)
                letterKey("t", .t, width: u1)
                letterKey("y", .y, width: u1)
                letterKey("u", .u, width: u1)
                letterKey("i", .i, width: u1)
                letterKey("o", .o, width: u1)
                letterKey("p", .p, width: u1)
                charKey("[", shifted: "{", .leftBracket, width: u1)
                charKey("]", shifted: "}", .rightBracket, width: u1)
                charKey("\\", shifted: "|", .backslash, width: u1 * 1.4)
            }
            .frame(height: rowHeight)

            // Row 2: Caps + A..L ; ' Return
            HStack(spacing: keySpacing) {
                capsLockKey(width: u2 * 1.65)
                letterKey("a", .a, width: u2)
                letterKey("s", .s, width: u2)
                letterKey("d", .d, width: u2)
                letterKey("f", .f, width: u2)
                letterKey("g", .g, width: u2)
                letterKey("h", .h, width: u2)
                letterKey("j", .j, width: u2)
                letterKey("k", .k, width: u2)
                letterKey("l", .l, width: u2)
                charKey(";", shifted: ":", .semicolon, width: u2)
                charKey("'", shifted: "\"", .quote, width: u2)
                actionKey("Return ↵", code: .return, accent: true, width: u2 * 2.15)
            }
            .frame(height: rowHeight)

            // Row 3: Shift + Z..M , . / + Up + Del
            HStack(spacing: keySpacing) {
                modifierKey("⇧ Shift", .leftShift, width: u3 * 2.1)
                letterKey("z", .z, width: u3)
                letterKey("x", .x, width: u3)
                letterKey("c", .c, width: u3)
                letterKey("v", .v, width: u3)
                letterKey("b", .b, width: u3)
                letterKey("n", .n, width: u3)
                letterKey("m", .m, width: u3)
                charKey(",", shifted: "<", .comma, width: u3)
                charKey(".", shifted: ">", .period, width: u3)
                charKey("/", shifted: "?", .slash, width: u3)
                repeatableActionKey(icon: "arrow.up", badge: "↑", code: .upArrow, width: u3 * 1.15)
                actionKey("Del", code: .forwardDelete, width: u3 * 1.3)
            }
            .frame(height: rowHeight)

            // Row 4: Ctrl Alt Cmd Space ` Left Down Right
            HStack(spacing: keySpacing) {
                modifierKey("Ctrl", .leftControl, width: u4 * 1.35)
                modifierKey("Alt", .leftAlt, width: u4 * 1.25)
                modifierKey(isMacPlatform ? "⌘ Cmd" : "Win", .leftGUI, width: u4 * 1.45)
                repeatableActionKey(title: "Space", badge: "␣", code: .space, width: u4 * 5.5)
                charKey("`", shifted: "~", .grave, width: u4 * 1.0)
                repeatableActionKey(icon: "arrow.left", badge: "←", code: .leftArrow, width: u4 * 1.15)
                repeatableActionKey(icon: "arrow.down", badge: "↓", code: .downArrow, width: u4 * 1.15)
                repeatableActionKey(icon: "arrow.right", badge: "→", code: .rightArrow, width: u4 * 1.15)
            }
            .frame(height: rowHeight)
        }
    }

    // MARK: - Keycap Builders

    private func letterKey(_ lower: String, _ code: HIDKeyCode, width: CGFloat) -> some View {
        let label = showsUppercaseLetters ? lower.uppercased() : lower
        return PhysicalKeyCap(
            title: label,
            secondaryLabel: nil,
            icon: nil,
            style: .standard,
            keyWidth: width
        ) {
            HapticFeedback.light()
            controller.pressKey(code)
            echo.recordTyped(label)
        }
    }

    private func charKey(
        _ normal: String,
        shifted: String,
        _ code: HIDKeyCode,
        width: CGFloat
    ) -> some View {
        let primary = isShifted ? shifted : normal
        let secondary = isShifted ? normal : shifted
        return PhysicalKeyCap(
            title: primary,
            secondaryLabel: secondary,
            icon: nil,
            style: .standard,
            keyWidth: width
        ) {
            HapticFeedback.light()
            controller.pressKey(code)
            echo.recordTyped(primary)
        }
    }

    private func actionKey(
        _ title: String,
        shifted: String? = nil,
        code: HIDKeyCode,
        accent: Bool = false,
        highlighted: Bool = false,
        width: CGFloat
    ) -> some View {
        let label = (isShifted && shifted != nil) ? (shifted ?? title) : title
        let style: PhysicalKeyCap.Style = (accent || highlighted) ? .accent : .utility
        return PhysicalKeyCap(
            title: label,
            secondaryLabel: nil,
            icon: nil,
            style: style,
            keyWidth: width
        ) {
            HapticFeedback.light()
            controller.pressKey(code)
            echo.recordBadge(label)
        }
    }

    private func capsLockKey(width: CGFloat) -> some View {
        PhysicalHoldableKeyCap(
            title: "Caps",
            isLEDActive: isCapsOn,
            keyWidth: width,
            onPressDown: {
                HapticFeedback.light()
                controller.beginHoldKey(.capsLock)
                echo.recordBadge("Caps")
            },
            onPressUp: {
                controller.endHoldKey(.capsLock)
            }
        )
    }

    private func modifierKey(
        _ title: String,
        _ modifier: KeyboardModifiers,
        width: CGFloat
    ) -> some View {
        PhysicalModifierKeyCap(
            title: title,
            isHeld: controller.heldModifiers.contains(modifier),
            keyWidth: width,
            onPressDown: {
                HapticFeedback.light()
                controller.setHeldModifier(modifier, pressed: true)
            },
            onPressUp: {
                controller.setHeldModifier(modifier, pressed: false)
            }
        )
    }

    private func repeatableActionKey(
        title: String? = nil,
        icon: String? = nil,
        badge: String,
        code: HIDKeyCode,
        width: CGFloat
    ) -> some View {
        PhysicalRepeatableKeyCap(
            title: title,
            icon: icon,
            keyWidth: width
        ) {
            HapticFeedback.light()
            controller.pressKey(code)
            if code == .backspace {
                echo.recordBackspace()
            } else if code == .space {
                echo.recordTyped(" ")
            } else {
                echo.recordBadge(badge)
            }
        }
    }
}

// MARK: - Multi-Touch Hardware Key Trigger

/// UIKit touch receiver with `isMultipleTouchEnabled = true` and `isExclusiveTouch = false`
/// so users can hold physical modifiers (Shift / Ctrl / Alt / Cmd) while simultaneously
/// pressing any other keycap, with guaranteed release on `touchesCancelled`.
private struct MultiTouchKeyTrigger: UIViewRepresentable {
    let onTouchDown: () -> Void
    let onTouchUp: () -> Void

    func makeUIView(context: Context) -> TouchPadView {
        let view = TouchPadView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.isExclusiveTouch = false
        view.onTouchDown = onTouchDown
        view.onTouchUp = onTouchUp
        return view
    }

    func updateUIView(_ uiView: TouchPadView, context: Context) {
        uiView.onTouchDown = onTouchDown
        uiView.onTouchUp = onTouchUp
    }

    final class TouchPadView: UIView {
        var onTouchDown: (() -> Void)?
        var onTouchUp: (() -> Void)?
        private var activeTouches: Set<UITouch> = []

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let wasEmpty = activeTouches.isEmpty
            activeTouches.formUnion(touches)
            if wasEmpty {
                onTouchDown?()
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            finish(touches)
        }

        private func finish(_ touches: Set<UITouch>) {
            guard !activeTouches.isEmpty else { return }
            activeTouches.subtract(touches)
            if activeTouches.isEmpty {
                onTouchUp?()
            }
        }
    }
}

// MARK: - Tactile Keycap Views

private struct PhysicalKeyCap: View {
    enum Style {
        case standard
        case utility
        case accent
    }

    let title: String?
    let secondaryLabel: String?
    let icon: String?
    let style: Style
    let keyWidth: CGFloat
    let action: () -> Void

    @State private var isPressed = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(backgroundColor)
                .shadow(color: .black.opacity(isPressed ? 0.04 : 0.16), radius: isPressed ? 0.5 : 1.5, x: 0, y: isPressed ? 0.5 : 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 0.6)
                )

            if let secondaryLabel {
                VStack(spacing: 0) {
                    Text(secondaryLabel)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 4)
                        .padding(.top, 2)
                    Spacer(minLength: 0)
                }
            }

            Group {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                } else if let title {
                    Text(title)
                        .font(.system(size: title.count > 2 ? 11 : 16, weight: style == .standard ? .medium : .semibold))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 2)
        }
        .allowsHitTesting(false)
        .frame(width: keyWidth)
        .frame(maxHeight: .infinity)
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.06), value: isPressed)
        .overlay(
            MultiTouchKeyTrigger(
                onTouchDown: {
                    guard !isPressed else { return }
                    isPressed = true
                    action()
                },
                onTouchUp: {
                    isPressed = false
                }
            )
        )
        .onDisappear {
            isPressed = false
        }
    }

    private var backgroundColor: Color {
        if isPressed {
            return style == .accent ? Color.accentColor.opacity(0.85) : Color.accentColor.opacity(0.28)
        }
        switch style {
        case .standard:
            return Color(uiColor: .secondarySystemBackground)
        case .utility:
            return Color(uiColor: .tertiarySystemBackground)
        case .accent:
            return Color.accentColor
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .accent:
            return .white
        case .standard, .utility:
            return .primary
        }
    }

    private var borderColor: Color {
        switch style {
        case .accent:
            return Color.white.opacity(0.2)
        default:
            return Color(uiColor: .separator).opacity(0.42)
        }
    }
}

private struct PhysicalModifierKeyCap: View {
    let title: String
    let isHeld: Bool
    let keyWidth: CGFloat
    let onPressDown: () -> Void
    let onPressUp: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isPressed = false

    private var isActive: Bool {
        isPressed || isHeld
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isActive ? Color.accentColor : Color(uiColor: .tertiarySystemBackground))
                .shadow(color: .black.opacity(isActive ? 0.04 : 0.16), radius: isActive ? 0.5 : 1.5, x: 0, y: isActive ? 0.5 : 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isActive ? Color.white.opacity(0.2) : Color(uiColor: .separator).opacity(0.42),
                            lineWidth: 0.6
                        )
                )

            Text(title)
                .font(.system(size: title.count > 2 ? 11 : 16, weight: .semibold))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .foregroundStyle(isActive ? .white : .primary)
                .padding(.horizontal, 2)
        }
        .allowsHitTesting(false)
        .frame(width: keyWidth)
        .frame(maxHeight: .infinity)
        .scaleEffect(isActive ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.06), value: isActive)
        .overlay(
            MultiTouchKeyTrigger(
                onTouchDown: {
                    guard !isPressed else { return }
                    isPressed = true
                    onPressDown()
                },
                onTouchUp: {
                    releaseIfNeeded()
                }
            )
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                releaseIfNeeded()
            }
        }
        .onDisappear {
            releaseIfNeeded()
        }
    }

    private func releaseIfNeeded() {
        guard isPressed else { return }
        isPressed = false
        onPressUp()
    }
}

private struct PhysicalRepeatableKeyCap: View {
    let title: String?
    let icon: String?
    let keyWidth: CGFloat
    let onFire: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isPressed = false
    @State private var repeatTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isPressed ? Color.accentColor.opacity(0.28) : Color(uiColor: .tertiarySystemBackground))
                .shadow(color: .black.opacity(isPressed ? 0.04 : 0.16), radius: isPressed ? 0.5 : 1.5, x: 0, y: isPressed ? 0.5 : 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(uiColor: .separator).opacity(0.42), lineWidth: 0.6)
                )

            Group {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                } else if let title {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.primary)
        }
        .allowsHitTesting(false)
        .frame(width: keyWidth)
        .frame(maxHeight: .infinity)
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.06), value: isPressed)
        .overlay(
            MultiTouchKeyTrigger(
                onTouchDown: {
                    guard !isPressed else { return }
                    isPressed = true
                    onFire()
                    repeatTask?.cancel()
                    repeatTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 340_000_000)
                        while !Task.isCancelled && isPressed {
                            onFire()
                            try? await Task.sleep(nanoseconds: 75_000_000)
                        }
                    }
                },
                onTouchUp: {
                    stopRepeating()
                }
            )
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                stopRepeating()
            }
        }
        .onDisappear {
            stopRepeating()
        }
    }

    private func stopRepeating() {
        isPressed = false
        repeatTask?.cancel()
        repeatTask = nil
    }
}

private struct PhysicalHoldableKeyCap: View {
    let title: String
    let isLEDActive: Bool
    let keyWidth: CGFloat
    let onPressDown: () -> Void
    let onPressUp: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isPressed = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(backgroundColor)
                .shadow(color: .black.opacity(isPressed ? 0.04 : 0.16), radius: isPressed ? 0.5 : 1.5, x: 0, y: isPressed ? 0.5 : 1.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isLEDActive ? Color.green.opacity(0.75) : Color(uiColor: .separator).opacity(0.42), lineWidth: isLEDActive ? 1.2 : 0.6)
                )

            // Green Caps Lock LED indicator in top-left corner, matching a real MacBook Caps key
            VStack {
                HStack {
                    Circle()
                        .fill(isLEDActive ? Color.green : Color.secondary.opacity(0.28))
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: isLEDActive ? Color.green.opacity(0.8) : .clear, radius: 3)
                    Spacer()
                }
                .padding(.top, 4)
                .padding(.leading, 5)
                Spacer()
            }

            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isLEDActive ? .white : .primary)
                .lineLimit(1)
        }
        .allowsHitTesting(false)
        .frame(width: keyWidth)
        .frame(maxHeight: .infinity)
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.06), value: isPressed)
        .overlay(
            MultiTouchKeyTrigger(
                onTouchDown: {
                    guard !isPressed else { return }
                    isPressed = true
                    onPressDown()
                },
                onTouchUp: {
                    releaseIfNeeded()
                }
            )
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                releaseIfNeeded()
            }
        }
        .onDisappear {
            releaseIfNeeded()
        }
    }

    private func releaseIfNeeded() {
        guard isPressed else { return }
        isPressed = false
        onPressUp()
    }

    private var backgroundColor: Color {
        if isPressed { return Color.accentColor.opacity(0.35) }
        if isLEDActive { return Color.accentColor }
        return Color(uiColor: .tertiarySystemBackground)
    }
}
