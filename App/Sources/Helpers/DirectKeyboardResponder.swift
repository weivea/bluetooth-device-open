import BLEHIDOpenCore
import Combine
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ephemeral keystroke feedback state shown inside the sleek boxless typing bar.
/// Displays only the most recent typed snippet or shortcut badge and gently fades away after idle.
@MainActor
final class KeystrokeEchoState: ObservableObject {
    @Published private(set) var displayText: String = ""
    @Published private(set) var isNotice: Bool = false

    private var clearTask: Task<Void, Never>?
    private let maxDisplayLength = 22

    func recordTyped(_ text: String) {
        let sanitized = text
            .replacingOccurrences(of: "\n", with: "↵")
            .replacingOccurrences(of: "\t", with: "⇥")
        if isNotice {
            displayText = ""
            isNotice = false
        }
        displayText += sanitized
        if displayText.count > maxDisplayLength {
            displayText = String(displayText.suffix(maxDisplayLength))
        }
        scheduleClear(after: 2.2)
    }

    func recordBackspace() {
        if isNotice {
            displayText = "⌫"
            isNotice = false
        } else if !displayText.isEmpty {
            displayText.removeLast()
            if displayText.isEmpty {
                displayText = "⌫"
            }
        } else {
            displayText = "⌫"
        }
        scheduleClear(after: 1.8)
    }

    func recordBadge(_ label: String) {
        displayText = label
        isNotice = true
        scheduleClear(after: 1.8)
    }

    func clearNow() {
        clearTask?.cancel()
        clearTask = nil
        displayText = ""
        isNotice = false
    }

    private func scheduleClear(after seconds: TimeInterval) {
        clearTask?.cancel()
        let nanos = UInt64(seconds * 1_000_000_000)
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                self.displayText = ""
                self.isNotice = false
            }
        }
    }
}

/// Invisible UIKeyInput responder that summons the native iOS keyboard without rendering any TextField.
///
/// Key advantages over TextField:
/// - Zero visual text box or local text accumulation.
/// - `hasText` always returns `true`, so tapping or holding Backspace on the system keyboard ALWAYS
///   forwards `deleteBackward()` to the connected Mac/Windows host—even before typing anything.
/// - Hosts a single-row native `1–0` number bar (`UIInputView`, 44pt) directly above the keyboard for fast IME selection.
struct DirectKeyboardBridge: UIViewRepresentable {
    @Binding var isActive: Bool
    var unicodeInputEnabled: Bool = false
    var onInsertText: (String) -> Void
    var onDeleteBackward: () -> Void
    var onSpecialKeyChange: (HIDKeyCode, Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isActive: $isActive)
    }

    func makeUIView(context: Context) -> DirectKeyInputView {
        let view = DirectKeyInputView()
        let coordinator = context.coordinator
        view.desiredActive = isActive
        view.unicodeInputEnabled = unicodeInputEnabled
        view.onInsertText = { [weak coordinator] text in
            coordinator?.onInsertText(text)
        }
        view.onDeleteBackward = { [weak coordinator] in
            coordinator?.onDeleteBackward()
        }
        view.onSpecialKeyChange = { [weak coordinator] key, pressed in
            coordinator?.onSpecialKeyChange(key, pressed)
        }
        view.onResponderChanged = { [weak coordinator] active in
            coordinator?.handleResponderChanged(active)
        }
        coordinator.onInsertText = onInsertText
        coordinator.onDeleteBackward = onDeleteBackward
        coordinator.onSpecialKeyChange = onSpecialKeyChange
        return view
    }

    func updateUIView(_ uiView: DirectKeyInputView, context: Context) {
        let coordinator = context.coordinator
        coordinator.isActiveBinding = $isActive
        coordinator.onInsertText = onInsertText
        coordinator.onDeleteBackward = onDeleteBackward
        coordinator.onSpecialKeyChange = onSpecialKeyChange
        uiView.desiredActive = isActive
        uiView.setUnicodeInputEnabled(unicodeInputEnabled)

        if isActive && !uiView.isFirstResponder {
            if uiView.window != nil {
                DispatchQueue.main.async {
                    guard uiView.desiredActive, !uiView.isFirstResponder, uiView.window != nil else { return }
                    uiView.becomeFirstResponder()
                }
            }
        } else if !isActive && uiView.isFirstResponder {
            DispatchQueue.main.async {
                guard !uiView.desiredActive, uiView.isFirstResponder else { return }
                uiView.resignFirstResponder()
            }
        }
    }

    static func dismantleUIView(_ uiView: DirectKeyInputView, coordinator: Coordinator) {
        uiView.releaseHeldAccessoryDigits()
        uiView.desiredActive = false
        if uiView.isFirstResponder {
            uiView.resignFirstResponder()
        }
    }

    @MainActor
    final class Coordinator {
        var isActiveBinding: Binding<Bool>
        var onInsertText: (String) -> Void = { _ in }
        var onDeleteBackward: () -> Void = {}
        var onSpecialKeyChange: (HIDKeyCode, Bool) -> Void = { _, _ in }

        init(isActive: Binding<Bool>) {
            self.isActiveBinding = isActive
        }

        func handleResponderChanged(_ active: Bool) {
            if isActiveBinding.wrappedValue != active {
                DispatchQueue.main.async {
                    if self.isActiveBinding.wrappedValue != active {
                        self.isActiveBinding.wrappedValue = active
                    }
                }
            }
        }
    }
}

final class DirectKeyInputView: UIView, UIKeyInput {
    var desiredActive = false
    var unicodeInputEnabled = false
    var onInsertText: ((String) -> Void)?
    var onDeleteBackward: (() -> Void)?
    var onSpecialKeyChange: ((HIDKeyCode, Bool) -> Void)?
    var onResponderChanged: ((Bool) -> Void)?
    private var activeAccessoryDigits: Set<HIDKeyCode> = []

    /// Dynamically toggles between `.default` (Chinese/Emoji/Dictation via LAN Companion)
    /// and `.asciiCapable` (pure BLE HID / macOS SecureInput password box) (`architecture.md §5 M1`).
    func setUnicodeInputEnabled(_ enabled: Bool) {
        guard unicodeInputEnabled != enabled else { return }
        unicodeInputEnabled = enabled
        if isFirstResponder {
            reloadInputViews()
        }
    }

    /// Single standard-height (44pt) number row `1 2 3 4 5 6 7 8 9 0` sitting flush above Q..P.
    /// Keeping a single standard row ensures iOS keyboard safe-area avoidance stays pixel-accurate
    /// in both portrait and landscape without ever overlapping SwiftUI controls above it.
    private lazy var accessoryContainer: UIInputView = {
        let container = UIInputView(frame: CGRect(x: 0, y: 0, width: 320, height: 44), inputViewStyle: .keyboard)
        container.autoresizingMask = [.flexibleWidth]

        let numberStack = UIStackView()
        numberStack.translatesAutoresizingMaskIntoConstraints = false
        numberStack.axis = .horizontal
        numberStack.distribution = .fillEqually
        numberStack.spacing = 4

        let digits: [(String, Int)] = [
            ("1", 1), ("2", 2), ("3", 3), ("4", 4), ("5", 5),
            ("6", 6), ("7", 7), ("8", 8), ("9", 9), ("0", 0)
        ]
        for (label, tag) in digits {
            let button = UIButton(type: .system)
            button.tag = tag
            button.setTitle(label, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
            button.setTitleColor(.label, for: .normal)
            button.backgroundColor = .secondarySystemBackground
            button.layer.cornerRadius = 6
            button.layer.cornerCurve = .continuous
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOpacity = 0.14
            button.layer.shadowRadius = 0.8
            button.layer.shadowOffset = CGSize(width: 0, height: 1)
            button.addTarget(self, action: #selector(digitTouchDown(_:)), for: .touchDown)
            button.addTarget(self, action: #selector(digitTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            numberStack.addArrangedSubview(button)
        }

        container.addSubview(numberStack)

        NSLayoutConstraint.activate([
            numberStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            numberStack.leadingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.leadingAnchor, constant: 4),
            numberStack.trailingAnchor.constraint(equalTo: container.safeAreaLayoutGuide.trailingAnchor, constant: -4),
            numberStack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4),
            numberStack.heightAnchor.constraint(equalToConstant: 36)
        ])

        return container
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool { true }

    override var inputAccessoryView: UIView? { accessoryContainer }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && desiredActive && !isFirstResponder {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil, self.desiredActive, !self.isFirstResponder else { return }
                self.becomeFirstResponder()
            }
        }
    }

    @discardableResult
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            onResponderChanged?(true)
        }
        return ok
    }

    @discardableResult
    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok {
            onResponderChanged?(false)
        }
        return ok
    }

    // MARK: - UIKeyInput & UITextInputTraits

    /// Always return true so Backspace works unconditionally to delete existing text on the remote host.
    var hasText: Bool { true }

    var keyboardType: UIKeyboardType {
        get { unicodeInputEnabled ? .default : .asciiCapable }
        set {}
    }

    var autocorrectionType: UITextAutocorrectionType {
        get { unicodeInputEnabled ? .default : .no }
        set {}
    }

    var autocapitalizationType: UITextAutocapitalizationType {
        get { .none }
        set {}
    }

    var spellCheckingType: UITextSpellCheckingType {
        get { .no }
        set {}
    }

    var smartQuotesType: UITextSmartQuotesType {
        get { .no }
        set {}
    }

    var smartDashesType: UITextSmartDashesType {
        get { .no }
        set {}
    }

    var smartInsertDeleteType: UITextSmartInsertDeleteType {
        get { .no }
        set {}
    }

    func insertText(_ text: String) {
        onInsertText?(text)
    }

    func deleteBackward() {
        onDeleteBackward?()
    }

    // MARK: - Accessory Actions (True KeyDown / KeyUp)

    func releaseHeldAccessoryDigits() {
        let held = activeAccessoryDigits
        activeAccessoryDigits.removeAll()
        for code in held {
            onSpecialKeyChange?(code, false)
        }
    }

    private func digitKeyCode(for tag: Int) -> HIDKeyCode {
        switch tag {
        case 1: return .digit1
        case 2: return .digit2
        case 3: return .digit3
        case 4: return .digit4
        case 5: return .digit5
        case 6: return .digit6
        case 7: return .digit7
        case 8: return .digit8
        case 9: return .digit9
        default: return .digit0
        }
    }

    @objc private func digitTouchDown(_ sender: UIButton) {
        let code = digitKeyCode(for: sender.tag)
        guard activeAccessoryDigits.insert(code).inserted else { return }
        HapticFeedback.light()
        onSpecialKeyChange?(code, true)
    }

    @objc private func digitTouchUp(_ sender: UIButton) {
        let code = digitKeyCode(for: sender.tag)
        guard activeAccessoryDigits.remove(code) != nil else { return }
        onSpecialKeyChange?(code, false)
    }
}

/// Sleek, boxless direct-typing control strip replacing traditional bordered TextFields.
///
/// Features:
/// - Single tap summons or dismisses the invisible `UIKeyInput` native iOS keyboard.
/// - Transient monospace keystroke echo pill fades automatically after 2 seconds.
/// - Optional one-tap "剪贴板" button (omitted when the host container already renders one in its header).
struct DirectTypingControlBar: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @Binding var isKeyboardActive: Bool
    @ObservedObject var echo: KeystrokeEchoState

    var idlePrompt: String = AppL10n.tr("轻点唤起键盘直输")
    var activePrompt: String = AppL10n.tr("直输中 · 敲击即同步")
    var compact: Bool = false
    var showClipboardButton: Bool = true

    @State private var accessoryHoldTokens: [HIDKeyCode: UUID] = [:]

    var body: some View {
        HStack(spacing: 8) {
            // Invisible UIKeyInput responder anchored with zero layout footprint (pure BLE HID)
            DirectKeyboardBridge(
                isActive: $isKeyboardActive,
                unicodeInputEnabled: false,
                onInsertText: { text in
                    handleInsertedText(text)
                },
                onDeleteBackward: {
                    controller.pressKey(.backspace)
                    echo.recordBackspace()
                },
                onSpecialKeyChange: { code, pressed in
                    handleAccessoryKeyChange(code, pressed: pressed)
                }
            )
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)

            Button {
                HapticFeedback.selection()
                isKeyboardActive.toggle()
            } label: {
                HStack(spacing: compact ? 6 : 8) {
                    ZStack {
                        Circle()
                            .fill(isKeyboardActive ? Color.accentColor : Color.secondary.opacity(0.22))
                            .frame(width: compact ? 22 : 28, height: compact ? 22 : 28)
                        Image(systemName: isKeyboardActive ? "keyboard.chevron.compact.down" : "keyboard")
                            .font(.system(size: compact ? 10 : 13, weight: .semibold))
                            .foregroundStyle(isKeyboardActive ? .white : .primary)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(isKeyboardActive ? activePrompt : idlePrompt)
                            .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                            .foregroundStyle(isKeyboardActive ? Color.accentColor : .primary)
                            .lineLimit(1)

                        if !compact && echo.displayText.isEmpty {
                            Text("无输入框直发 · 空状态也可直接退格")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    if !compact && !echo.displayText.isEmpty {
                        Text(echo.displayText)
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(echo.isNotice ? Color.accentColor : .primary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(echo.isNotice ? Color.accentColor.opacity(0.14) : Color(uiColor: .tertiarySystemBackground))
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                }
                .padding(.horizontal, compact ? 9 : 12)
                .frame(maxWidth: .infinity)
                .frame(minHeight: compact ? 32 : 44)
                .background(
                    RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                        .fill(isKeyboardActive ? Color.accentColor.opacity(0.12) : Color(uiColor: .tertiarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                        .strokeBorder(
                            isKeyboardActive ? Color.accentColor.opacity(0.55) : Color(uiColor: .separator).opacity(0.28),
                            lineWidth: isKeyboardActive ? 1.3 : 1
                        )
                )
            }
            .buttonStyle(.plain)

            if showClipboardButton {
                Button {
                    sendClipboardText()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        if !compact {
                            Text("剪贴板")
                                .font(.system(size: 10, weight: .medium))
                        }
                    }
                    .frame(width: compact ? 40 : 54, height: compact ? 32 : 44)
                    .background(
                        RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                            .fill(Color(uiColor: .tertiarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                            .strokeBorder(Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
                    )
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("发送手机剪贴板内容")
            }
        }
        .animation(.easeInOut(duration: 0.16), value: echo.displayText)
        .animation(.easeInOut(duration: 0.16), value: isKeyboardActive)
        .onDisappear {
            for token in accessoryHoldTokens.values {
                controller.endHoldAction(token)
            }
            accessoryHoldTokens.removeAll()
        }
    }

    private func handleAccessoryKeyChange(_ code: HIDKeyCode, pressed: Bool) {
        if pressed {
            if let previous = accessoryHoldTokens.removeValue(forKey: code) {
                controller.endHoldAction(previous)
            }
            if let token = controller.beginHoldAction(.key(code)) {
                accessoryHoldTokens[code] = token
            }
            echo.recordBadge(specialKeyLabel(code))
        } else if let token = accessoryHoldTokens.removeValue(forKey: code) {
            controller.endHoldAction(token)
        }
    }

    private func handleInsertedText(_ text: String) {
        if text == "\n" {
            controller.pressKey(.return)
            echo.recordTyped("\n")
        } else if text == "\t" {
            controller.pressKey(.tab)
            echo.recordTyped("\t")
        } else {
            controller.typeText(text)
            echo.recordTyped(text)
        }
    }

    private func sendClipboardText() {
        guard let raw = UIPasteboard.general.string, !raw.isEmpty else {
            HapticFeedback.selection()
            echo.recordBadge(AppL10n.tr("剪贴板为空"))
            return
        }
        let sendable = raw.filter { USKeyboardLayout.keyStroke(for: $0) != nil }
        guard !sendable.isEmpty else {
            HapticFeedback.selection()
            echo.recordBadge(AppL10n.tr("无英文/符号"))
            return
        }
        HapticFeedback.light()
        controller.typeText(sendable)
        echo.recordBadge(AppL10n.tr("已发 %@ 字符", "\(sendable.count)"))
    }

    private func specialKeyLabel(_ code: HIDKeyCode) -> String {
        switch code {
        case .digit1: return "1"
        case .digit2: return "2"
        case .digit3: return "3"
        case .digit4: return "4"
        case .digit5: return "5"
        case .digit6: return "6"
        case .digit7: return "7"
        case .digit8: return "8"
        case .digit9: return "9"
        case .digit0: return "0"
        case .minus: return "-"
        case .equal: return "="
        case .escape: return "Esc"
        case .tab: return "Tab"
        case .leftArrow: return "←"
        case .rightArrow: return "→"
        case .upArrow: return "↑"
        case .downArrow: return "↓"
        default: return "Key"
        }
    }
}
