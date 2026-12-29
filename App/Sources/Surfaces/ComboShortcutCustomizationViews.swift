import BLEHIDOpenCore
import SwiftUI
import UIKit

// MARK: - Zero-Latency Multi-Touch Physical Key Chip (Pure KeyDown / KeyUp, Zero Extra Signals)

/// Haptic style emitted when a physical hold key transitions to pressed down.
enum HoldHapticStyle {
    case none
    case light
    case medium
}

/// Reusable multi-touch press-down / release-up wrapper for any keyboard- or HID-mappable button.
/// Sends `beginHoldAction` immediately on touch-down and `endHoldAction` on touch-up, cancellation,
/// disable, view disappear, or app backgrounding so keys never stick.
struct HIDHoldActionTouchView<Content: View>: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.scenePhase) private var scenePhase

    let action: HIDHoldAction
    var isEnabled: Bool = true
    var hapticStyle: HoldHapticStyle = .light
    var onPressDown: (() -> Void)? = nil
    var onPressUp: (() -> Void)? = nil
    @ViewBuilder let content: (_ isPressed: Bool) -> Content

    @State private var isTouching = false
    @State private var holdToken: UUID?

    var body: some View {
        content(isTouching)
            .allowsHitTesting(false)
            .overlay(
                RawPhysicalKeyTouchOverlay(isEnabled: isEnabled) { pressed in
                    if pressed {
                        beginPress()
                    } else {
                        endPress()
                    }
                }
            )
            .accessibilityAddTraits(.isButton)
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    endPress()
                }
            }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled {
                    endPress()
                }
            }
            .onChange(of: action) { _, _ in
                endPress()
            }
            .onDisappear {
                endPress()
            }
    }

    private func beginPress() {
        guard isEnabled, !isTouching else { return }
        isTouching = true
        switch hapticStyle {
        case .none: break
        case .light: HapticFeedback.light()
        case .medium: HapticFeedback.medium()
        }
        holdToken = controller.beginHoldAction(action)
        onPressDown?()
    }

    private func endPress() {
        guard isTouching || holdToken != nil else { return }
        isTouching = false
        let token = holdToken
        holdToken = nil
        controller.endHoldAction(token)
        onPressUp?()
    }
}

/// Renders a keyboard- or HID-mappable button (plain keys, modifiers, Fn, shortcuts, media) in the
/// customizable grids. Uses a direct multi-touch `UIView` so touch-down immediately sends KeyDown,
/// touch-up immediately sends KeyUp, multiple keys can be held simultaneously, and no long-press
/// or synthetic repeat ever interferes.
struct PhysicalHoldKeyChip: View {
    let title: String
    let icon: String
    var isLargeTile: Bool = false
    var prefersVerticalStack: Bool = false
    var usesSecondarySurface: Bool = false
    let isHeldRemotely: Bool
    let onPressChange: (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isTouching = false

    private var isActive: Bool {
        isTouching || isHeldRemotely
    }

    private var cleanedTitle: String {
        guard !icon.isEmpty else { return title }
        if ["↑", "↓", "←", "→"].contains(title) {
            return ""
        }
        for prefix in ["⌘ ", "⌥ ", "⌃ ", "⇧ ", "❖ "] {
            if title.hasPrefix(prefix) {
                return String(title.dropFirst(prefix.count))
            }
        }
        return title
    }

    var body: some View {
        let radius: CGFloat = isLargeTile ? 14 : 11
        let displayTitle = cleanedTitle
        let idleFill = usesSecondarySurface
            ? Color(uiColor: .secondarySystemGroupedBackground)
            : Color(uiColor: .tertiarySystemGroupedBackground)
        let idleBorderOpacity = usesSecondarySurface ? 0.24 : 0.38
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(isActive ? Color.accentColor : idleFill)
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            isActive ? Color.accentColor : Color(uiColor: .separator).opacity(idleBorderOpacity),
                            lineWidth: isActive ? 1.3 : 0.75
                        )
                )
                .shadow(color: Color.black.opacity(isActive ? 0.0 : 0.06), radius: 1.5, x: 0, y: 1.2)

            Group {
                if prefersVerticalStack && !icon.isEmpty && !displayTitle.isEmpty {
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                            .font(.system(size: isLargeTile ? 17 : 13, weight: .semibold))
                            .foregroundStyle(isActive ? Color.white : Color.secondary)
                        Text(displayTitle)
                            .font(.system(size: isLargeTile ? 12 : 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                            .foregroundStyle(isActive ? .white : .primary)
                    }
                    .padding(.horizontal, 2)
                } else {
                    HStack(spacing: isLargeTile ? 6 : 3) {
                        if !icon.isEmpty {
                            Image(systemName: icon)
                                .font(.system(
                                    size: displayTitle.isEmpty ? (isLargeTile ? 18 : 14) : (isLargeTile ? 16 : 11),
                                    weight: .semibold
                                ))
                                .foregroundStyle(isActive ? Color.white : (displayTitle.isEmpty ? Color.primary : Color.secondary))
                        }
                        if !displayTitle.isEmpty {
                            Text(displayTitle)
                                .font(
                                    isLargeTile
                                        ? .subheadline.weight(.semibold)
                                        : (icon.isEmpty ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                                )
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(isActive ? .white : .primary)
                        }
                    }
                    .padding(.horizontal, 5)
                }
            }
            .allowsHitTesting(false)

            RawPhysicalKeyTouchOverlay { pressed in
                guard pressed != isTouching else { return }
                isTouching = pressed
                if pressed {
                    HapticFeedback.light()
                }
                onPressChange(pressed)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scaleEffect(isActive ? 0.96 : 1.0)
        .animation(.easeOut(duration: 0.09), value: isActive)
        .accessibilityAddTraits(.isButton)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && isTouching {
                isTouching = false
                onPressChange(false)
            }
        }
        .onDisappear {
            if isTouching {
                isTouching = false
                onPressChange(false)
            }
        }
    }
}

/// Convenience tile binding a `HIDHoldAction` directly to `PhysicalHoldKeyChip`'s visual presentation
/// with token-tracked `beginHoldAction` / `endHoldAction`.
struct PhysicalHoldActionChip: View {
    @EnvironmentObject private var controller: HIDDeviceController

    let title: String
    let icon: String
    let action: HIDHoldAction
    var isLargeTile: Bool = false
    var prefersVerticalStack: Bool = false
    var usesSecondarySurface: Bool = false
    var onPressDown: (() -> Void)? = nil
    var onPressUp: (() -> Void)? = nil

    @State private var holdToken: UUID?

    private var isHeldRemotely: Bool {
        switch action {
        case .key(let keyCode):
            return controller.physicallyHeldKeyCodes.contains(keyCode)
        case .modifier(let mod):
            return controller.heldModifiers.contains(mod)
        case .consumer(let usage):
            return controller.physicallyHeldConsumerUsage == usage
        case .shortcut:
            return controller.isHoldingAction(action)
        }
    }

    var body: some View {
        PhysicalHoldKeyChip(
            title: title,
            icon: icon,
            isLargeTile: isLargeTile,
            prefersVerticalStack: prefersVerticalStack,
            usesSecondarySurface: usesSecondarySurface,
            isHeldRemotely: isHeldRemotely
        ) { pressed in
            if pressed {
                holdToken = controller.beginHoldAction(action)
                onPressDown?()
            } else {
                let token = holdToken
                holdToken = nil
                controller.endHoldAction(token)
                onPressUp?()
            }
        }
        .onChange(of: action) { _, _ in
            if let token = holdToken {
                holdToken = nil
                controller.endHoldAction(token)
            }
        }
        .onDisappear {
            if let token = holdToken {
                holdToken = nil
                controller.endHoldAction(token)
            }
        }
    }
}

struct RawPhysicalKeyTouchOverlay: UIViewRepresentable {
    var isEnabled: Bool = true
    let onPressChange: (Bool) -> Void

    func makeUIView(context: Context) -> RawPhysicalKeyTouchView {
        let view = RawPhysicalKeyTouchView()
        view.isUserInteractionEnabled = isEnabled
        view.onPressChange = onPressChange
        return view
    }

    func updateUIView(_ uiView: RawPhysicalKeyTouchView, context: Context) {
        uiView.onPressChange = onPressChange
        uiView.setEnabled(isEnabled)
    }
}

final class RawPhysicalKeyTouchView: UIView {
    var onPressChange: ((Bool) -> Void)?
    private var activeTouches = Set<UITouch>()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setEnabled(_ enabled: Bool) {
        isUserInteractionEnabled = enabled
        if !enabled && !activeTouches.isEmpty {
            activeTouches.removeAll()
            onPressChange?(false)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isUserInteractionEnabled else { return }
        let wasEmpty = activeTouches.isEmpty
        activeTouches.formUnion(touches)
        if wasEmpty && !activeTouches.isEmpty {
            onPressChange?(true)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil && !activeTouches.isEmpty {
            activeTouches.removeAll()
            onPressChange?(false)
        }
    }

    private func finishTouches(_ touches: Set<UITouch>) {
        let wasActive = !activeTouches.isEmpty
        activeTouches.subtract(touches)
        if wasActive && activeTouches.isEmpty {
            onPressChange?(false)
        }
    }
}

// MARK: - Shortcut / Media Action Chip (Tap fires shortcut, Long-Press enters Edit Mode)

struct CustomizableShortcutChip: View {
    let title: String
    let icon: String
    var isLargeTile: Bool = false
    var prefersVerticalStack: Bool = false
    var isActive: Bool = false
    var activeColor: Color = .accentColor
    var idleIconColor: Color = .secondary
    let onTap: () -> Void
    let onLongPressCustomize: () -> Void

    @State private var isPressing = false

    var body: some View {
        let radius: CGFloat = isLargeTile ? 14 : 11
        Group {
            if prefersVerticalStack && !icon.isEmpty {
                VStack(spacing: isLargeTile ? 4 : 3) {
                    Image(systemName: icon)
                        .font(.system(size: isLargeTile ? 17 : 13, weight: .semibold))
                        .foregroundStyle(isActive ? Color.white : idleIconColor)
                    Text(title)
                        .font(.system(size: isLargeTile ? 12 : 10, weight: isLargeTile ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .padding(.horizontal, 2)
            } else {
                HStack(spacing: isLargeTile ? 6 : 4) {
                    if !icon.isEmpty {
                        Image(systemName: icon)
                            .font(.system(size: isLargeTile ? 15 : 11, weight: .semibold))
                            .foregroundStyle(isActive ? Color.white : idleIconColor)
                    }
                    Text(title)
                        .font(isLargeTile ? .subheadline.weight(.semibold) : .caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                }
                .padding(.horizontal, 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    isActive
                        ? AnyShapeStyle(activeColor.gradient)
                        : AnyShapeStyle(isPressing ? Color(uiColor: .tertiarySystemFill) : Color(uiColor: .secondarySystemGroupedBackground))
                )
                .shadow(
                    color: isActive ? activeColor.opacity(0.24) : Color.black.opacity(0.05),
                    radius: isActive ? 5 : 2,
                    x: 0,
                    y: isActive ? 2 : 1
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    isActive ? Color.white.opacity(0.18) : Color(uiColor: .separator).opacity(0.24),
                    lineWidth: 0.75
                )
        )
        .foregroundStyle(isActive ? .white : .primary)
        .scaleEffect(isPressing ? 0.96 : 1.0)
        .animation(.easeOut(duration: 0.10), value: isPressing)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onTapGesture {
            HapticFeedback.light()
            onTap()
        }
        .onLongPressGesture(minimumDuration: 0.45, maximumDistance: 18) {
            HapticFeedback.medium()
            onLongPressCustomize()
        } onPressingChanged: { pressing in
            isPressing = pressing
        }
    }
}

// MARK: - Full-Screen Unified Blueprint Edit Components (iOS Control Center Style)

/// Target opened by the on-demand half-sheet candidate picker (`BlueprintCandidatePickerSheet`).
enum BlueprintPickerTarget: Identifiable, Equatable {
    case replaceButton(id: UUID, currentTitle: String, sizeLabel: String)
    case fillEmptyCell(row: Int, col: Int)

    var id: String {
        switch self {
        case .replaceButton(let id, _, _): return "btn:\(id.uuidString)"
        case .fillEmptyCell(let row, let col): return "empty:\(row):\(col)"
        }
    }
}

/// Compact floating blueprint toolbar shown at the top of the screen during edit mode.
struct BlueprintEditTopBar: View {
    let layout: SurfaceBlueprintLayout
    let deviceType: HostDeviceType
    let topRightClearance: CGFloat
    let onCopyFromOtherSurface: () -> Void
    let onResetDefaults: () -> Void
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Image(systemName: "square.grid.3x3.topleft.filled")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                    Text("\(layout.kind.displayName)蓝图 · \(deviceType.shortName)")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }
                HStack(spacing: 5) {
                    Text("画布 \(layout.canvasRows) · 鼠标 \(layout.mouseRows) · 自定义 \(layout.customRows)×5")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if layout.hiddenOverflowCount > 0 {
                        Text("(\(layout.hiddenOverflowCount)键暂隐)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }

            Spacer(minLength: 4)

            Menu {
                Button {
                    HapticFeedback.selection()
                    onCopyFromOtherSurface()
                } label: {
                    Label("从「\(layout.kind.other.displayName)」复制自定义按键", systemImage: "doc.on.doc")
                }

                Divider()

                Button(role: .destructive) {
                    HapticFeedback.medium()
                    onResetDefaults()
                } label: {
                    Label("恢复默认蓝图布局", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
            }

            Button {
                HapticFeedback.medium()
                onDone()
            } label: {
                Text("完成")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.32), lineWidth: 1)
                )
        )
        .padding(.trailing, topRightClearance)
    }
}

/// Interactive horizontal bottom-edge drag handle overlaid on the Trackpad/Radar and Mouse regions
/// during blueprint edit mode so the user can drag up/down to snap region height row-by-row.
struct BlueprintHeightResizeOverlay: View {
    let title: String
    let rows: Int
    let minRows: Int
    let maxRows: Int
    let rowStride: CGFloat
    let accentColor: Color
    let onRowsChange: (Int) -> Void

    @State private var dragStartRows: Int?
    @State private var isDragging = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(accentColor.opacity(isDragging ? 0.14 : 0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            accentColor.opacity(isDragging ? 0.95 : 0.55),
                            style: StrokeStyle(lineWidth: isDragging ? 2 : 1.2, dash: isDragging ? [] : [6, 4])
                        )
                )
                .allowsHitTesting(false)

            VStack {
                HStack {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.and.down")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(title) · \(rows) 格高")
                            .font(.caption.weight(.bold).monospacedDigit())
                    }
                    .foregroundStyle(isDragging ? .white : accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(isDragging ? accentColor : accentColor.opacity(0.16))
                    )
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .allowsHitTesting(false)

                Spacer(minLength: 0)

                // Dedicated wide drag handle bar along the bottom edge
                VStack(spacing: 2) {
                    Capsule()
                        .fill(isDragging ? accentColor : accentColor.opacity(0.75))
                        .frame(width: isDragging ? 64 : 46, height: 5)
                    Text("上下拖动调整高度")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isDragging ? accentColor : .secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2, coordinateSpace: .global)
                        .onChanged { value in
                            if dragStartRows == nil {
                                dragStartRows = rows
                                isDragging = true
                                HapticFeedback.light()
                            }
                            guard let base = dragStartRows else { return }
                            let safeStride = max(24, rowStride)
                            let delta = Int((value.translation.height / safeStride).rounded())
                            let target = max(minRows, min(maxRows, base + delta))
                            if target != rows {
                                HapticFeedback.selection()
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                    onRowsChange(target)
                                }
                            }
                        }
                        .onEnded { _ in
                            dragStartRows = nil
                            isDragging = false
                        }
                )
            }
        }
        .animation(.easeOut(duration: 0.14), value: isDragging)
    }
}

/// On-demand half-sheet candidate picker opened when tapping an empty `+` cell or choosing to replace a button.
struct BlueprintCandidatePickerSheet: View {
    let target: BlueprintPickerTarget
    let deviceType: HostDeviceType
    let onPick: (ComboBarItem) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCategory: ComboBarCategory = .customModules

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 4)

    private var headerTitle: String {
        switch target {
        case .fillEmptyCell(let r, let c):
            return AppL10n.tr("填入第 %@ 排第 %@ 列", "\(r + 1)", "\(c + 1)")
        case .replaceButton(_, let title, let size):
            return AppL10n.tr("替换「%@」（保留 %@）", "\(title)", "\(size)")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(ComboBarCategory.allCases) { category in
                                let isSelected = (category == selectedCategory)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.20)) {
                                        selectedCategory = category
                                    }
                                } label: {
                                    Text(category.title)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? categoryTint(category) : Color(uiColor: .secondarySystemGroupedBackground))
                                        )
                                        .foregroundStyle(isSelected ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                                .id(category)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .onChange(of: selectedCategory) { _, next in
                        HapticFeedback.selection()
                        withAnimation(.easeInOut(duration: 0.20)) {
                            proxy.scrollTo(next, anchor: .center)
                        }
                    }
                }

                TabView(selection: $selectedCategory) {
                    ForEach(ComboBarCategory.allCases) { category in
                        ScrollView(.vertical, showsIndicators: true) {
                            let sections = ComboBarCatalog.sections(in: category)
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(sections) { section in
                                    if sections.count > 1 {
                                        Text(section.title)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.secondary)
                                            .padding(.top, 2)
                                    }
                                    LazyVGrid(columns: columns, spacing: 9) {
                                        ForEach(section.items) { item in
                                            candidateButton(item)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                        .tag(category)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .padding(.top, 8)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(headerTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Label("左右滑动切换分类", systemImage: "hand.draw")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func categoryTint(_ category: ComboBarCategory) -> Color {
        switch category {
        case .customModules: return .purple
        case .editingShortcuts: return .blue
        case .browserShortcuts: return .indigo
        case .systemShortcuts: return .orange
        case .mediaControls: return .pink
        case .controlAndFunctionKeys, .lettersAndSymbols: return .teal
        }
    }

    private func candidateButton(_ item: ComboBarItem) -> some View {
        let icon = item.systemImage(for: deviceType)
        let title = item.title(for: deviceType)
        let subtitle = item.subtitle(for: deviceType)
        let isPlain = item.isPlainPhysicalKey
        let isModule = item.isCustomModuleItem
        let accent: Color = isModule ? .purple : (isPlain ? .teal : .accentColor)

        return Button {
            HapticFeedback.medium()
            onPick(item)
            dismiss()
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 3) {
                    if !icon.isEmpty {
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    Text(title)
                        .font(icon.isEmpty ? .subheadline.weight(.bold) : .caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(.primary)
                }
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isModule ? Color.purple : (isPlain ? Color.teal : .secondary))
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        (isModule || isPlain) ? accent.opacity(0.28) : Color(uiColor: .separator).opacity(0.25),
                        lineWidth: 0.8
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

/// Live drag-to-resize state showing the snapped target grid slot + live finger-tracking preview frame.
private struct ActiveGridResizeDrag: Equatable {
    let buttonID: UUID
    let title: String
    let snappedRow: Int
    let snappedCol: Int
    let snappedColSpan: Int
    let snappedRowSpan: Int
    let originX: CGFloat
    let originY: CGFloat
    let liveWidth: CGFloat
    let liveHeight: CGFloat
}

/// Renders the dynamic `customRows × 5` freeform custom button grid with:
/// - Permanently fixed 1×1 bottom-right Customize/Done button at `(customRows - 1, 4)`
/// - Direct Control-Center-style corner arc handle `⌟` on every custom button for dragging into arbitrary `A×B` sizes
/// - Body drag-and-drop to move onto empty cells or swap with other buttons
/// - Tap empty `+` cell or button replace badge to summon the half-sheet candidate picker
/// - Pure multi-touch KeyDown/KeyUp on plain physical keys (including Apple Globe/Fn)
struct SurfaceBlueprintCustomGridView: View {
    @ObservedObject var controller: HIDDeviceController
    @ObservedObject var store: SurfaceBlueprintStore
    let kind: SurfaceBlueprintKind
    let deviceType: HostDeviceType
    let isCustomizing: Bool
    var spacing: CGFloat = 6
    let onToggleCustomize: () -> Void
    let onRequestPicker: (BlueprintPickerTarget) -> Void
    let onExecuteItem: (ComboBarItem) -> Void

    @State private var selectedButtonID: UUID?
    @State private var resizeDrag: ActiveGridResizeDrag?

    private var currentLayout: SurfaceBlueprintLayout {
        _ = store.version
        return store.layout(for: kind, deviceType: deviceType)
    }

    var body: some View {
        let layout = currentLayout
        GeometryReader { geo in
            let cols = SurfaceBlueprintLayout.columns
            let rows = layout.customRows
            let cellW = max(12, (geo.size.width - spacing * CGFloat(cols - 1)) / CGFloat(cols))
            let cellH = max(12, (geo.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows))

            ZStack(alignment: .topLeading) {
                // 1. In edit mode, draw dashed `+` empty cells across all free grid coordinates.
                if isCustomizing {
                    ForEach(layout.emptyVisibleCellCoords(), id: \.self) { cell in
                        BlueprintEmptyGridCell(
                            onTapAdd: {
                                selectedButtonID = nil
                                onRequestPicker(.fillEmptyCell(row: cell.row, col: cell.col))
                            },
                            onDropExistingButton: { sourceID in
                                store.updateLayout(for: kind, deviceType: deviceType) { bp in
                                    _ = bp.moveOrSwapButton(id: sourceID, toRow: cell.row, toCol: cell.col)
                                }
                                selectedButtonID = sourceID
                            }
                        )
                        .frame(width: cellW, height: cellH)
                        .offset(
                            x: CGFloat(cell.col) * (cellW + spacing),
                            y: CGFloat(cell.row) * (cellH + spacing)
                        )
                    }
                }

                // 2. Render every visible custom rectangular button (A cols × B rows).
                ForEach(layout.visibleButtons) { button in
                    let w = cellW * CGFloat(button.colSpan) + spacing * CGFloat(button.colSpan - 1)
                    let h = cellH * CGFloat(button.rowSpan) + spacing * CGFloat(button.rowSpan - 1)
                    let x = CGFloat(button.col) * (cellW + spacing)
                    let y = CGFloat(button.row) * (cellH + spacing)
                    let isBeingResized = (resizeDrag?.buttonID == button.id)

                    gridButtonContent(
                        button: button,
                        layout: layout,
                        cellW: cellW,
                        cellH: cellH,
                        w: w,
                        h: h,
                        x: x,
                        y: y
                    )
                    .frame(width: w, height: h)
                    .opacity(isBeingResized ? 0.25 : 1.0)
                    .offset(x: x, y: y)
                }

                // 3. Permanently fixed 1×1 bottom-right Customize / Done button at `(customRows - 1, 4)`.
                fixedCustomizeButton
                    .frame(width: cellW, height: cellH)
                    .offset(
                        x: CGFloat(layout.customizeCol) * (cellW + spacing),
                        y: CGFloat(layout.customizeRow) * (cellH + spacing)
                    )

                // 4. Live Control-Center-style drag-to-resize preview overlay (snapped slot + elastic finger frame).
                if let drag = resizeDrag {
                    let snapW = cellW * CGFloat(drag.snappedColSpan) + spacing * CGFloat(drag.snappedColSpan - 1)
                    let snapH = cellH * CGFloat(drag.snappedRowSpan) + spacing * CGFloat(drag.snappedRowSpan - 1)
                    let snapX = CGFloat(drag.snappedCol) * (cellW + spacing)
                    let snapY = CGFloat(drag.snappedRow) * (cellH + spacing)

                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.accentColor.opacity(0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        )
                        .frame(width: snapW, height: snapH)
                        .offset(x: snapX, y: snapY)
                        .allowsHitTesting(false)
                        .animation(.spring(response: 0.18, dampingFraction: 0.82), value: "\(drag.snappedRow)-\(drag.snappedCol)-\(drag.snappedColSpan)-\(drag.snappedRowSpan)")

                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 2.2)
                        )
                        .overlay {
                            VStack(spacing: 3) {
                                Text(drag.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text("\(drag.snappedColSpan) × \(drag.snappedRowSpan)")
                                    .font(.caption.monospacedDigit().weight(.heavy))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor))
                                    .foregroundStyle(.white)
                            }
                            .padding(6)
                        }
                        .shadow(color: Color.accentColor.opacity(0.28), radius: 12, y: 4)
                        .frame(width: drag.liveWidth, height: drag.liveHeight)
                        .offset(x: drag.originX, y: drag.originY)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: "blueprintCustomGridSpace")
            .animation(.spring(response: 0.24, dampingFraction: 0.84), value: layout)
        }
        .onChange(of: isCustomizing) { _, editing in
            if !editing {
                selectedButtonID = nil
                resizeDrag = nil
            }
        }
    }

    @ViewBuilder
    private func gridButtonContent(
        button: ComboGridButton,
        layout: SurfaceBlueprintLayout,
        cellW: CGFloat,
        cellH: CGFloat,
        w: CGFloat,
        h: CGFloat,
        x: CGFloat,
        y: CGFloat
    ) -> some View {
        let isLarge = (button.colSpan >= 2 || button.rowSpan >= 2)
        if isCustomizing {
            let isSelected = (selectedButtonID == button.id)
            ZStack {
                // Main draggable tile body (tap to replace / select, drag body to move or swap)
                BlueprintEditableTileBody(
                    button: button,
                    deviceType: deviceType,
                    isSelected: isSelected,
                    onTap: {
                        if isSelected {
                            onRequestPicker(.replaceButton(
                                id: button.id,
                                currentTitle: button.item.title(for: deviceType),
                                sizeLabel: button.sizeLabel
                            ))
                        } else {
                            selectedButtonID = button.id
                        }
                    },
                    onDropExistingButton: { sourceID in
                        guard sourceID != button.id else { return }
                        store.updateLayout(for: kind, deviceType: deviceType) { bp in
                            _ = bp.moveOrSwapButton(id: sourceID, toRow: button.row, toCol: button.col)
                        }
                        selectedButtonID = button.id
                    }
                )

                // Top-left delete button & top-right replace trigger (when selected)
                VStack {
                    HStack {
                        Button {
                            HapticFeedback.medium()
                            store.updateLayout(for: kind, deviceType: deviceType) { bp in
                                bp.removeButton(id: button.id)
                            }
                            if selectedButtonID == button.id {
                                selectedButtonID = nil
                            }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.red.opacity(0.90))
                        }
                        .buttonStyle(.plain)
                        .offset(x: -3, y: -3)

                        Spacer()

                        if isSelected {
                            Button {
                                HapticFeedback.selection()
                                onRequestPicker(.replaceButton(
                                    id: button.id,
                                    currentTitle: button.item.title(for: deviceType),
                                    sizeLabel: button.sizeLabel
                                ))
                            } label: {
                                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(.white, Color.accentColor)
                            }
                            .buttonStyle(.plain)
                            .offset(x: 3, y: -3)
                        }
                    }
                    Spacer()
                }

                // Bottom-right dedicated Control-Center-style curved drag-to-resize handle `⌟`
                // Sibling overlay outside `.draggable` so dragging it NEVER conflicts with tile move drag!
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        BlueprintCornerResizeHandle(isProminent: isSelected)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 2, coordinateSpace: .named("blueprintCustomGridSpace"))
                                    .onChanged { value in
                                        selectedButtonID = button.id
                                        let rawW = max(cellW * 0.65, w + value.translation.width)
                                        let rawH = max(cellH * 0.65, h + value.translation.height)
                                        let desiredCols = max(1, min(
                                            SurfaceBlueprintLayout.columns,
                                            Int(((rawW + spacing) / (cellW + spacing)).rounded())
                                        ))
                                        let desiredRows = max(1, min(
                                            layout.customRows,
                                            Int(((rawH + spacing) / (cellH + spacing)).rounded())
                                        ))

                                        guard let resolved = layout.resolvedResizeRect(
                                            id: button.id,
                                            colSpan: desiredCols,
                                            rowSpan: desiredRows
                                        ) else { return }

                                        if let prev = resizeDrag,
                                           (prev.snappedColSpan != resolved.colSpan || prev.snappedRowSpan != resolved.rowSpan) {
                                            HapticFeedback.selection()
                                        } else if resizeDrag == nil {
                                            HapticFeedback.light()
                                        }

                                        let maxW = cellW * CGFloat(SurfaceBlueprintLayout.columns - resolved.col)
                                            + spacing * CGFloat(SurfaceBlueprintLayout.columns - resolved.col - 1)
                                        let maxH = cellH * CGFloat(layout.customRows - resolved.row)
                                            + spacing * CGFloat(layout.customRows - resolved.row - 1)

                                        resizeDrag = ActiveGridResizeDrag(
                                            buttonID: button.id,
                                            title: button.item.title(for: deviceType),
                                            snappedRow: resolved.row,
                                            snappedCol: resolved.col,
                                            snappedColSpan: resolved.colSpan,
                                            snappedRowSpan: resolved.rowSpan,
                                            originX: CGFloat(resolved.col) * (cellW + spacing),
                                            originY: CGFloat(resolved.row) * (cellH + spacing),
                                            liveWidth: min(maxW, rawW),
                                            liveHeight: min(maxH, rawH)
                                        )
                                    }
                                    .onEnded { _ in
                                        guard let finalDrag = resizeDrag else { return }
                                        resizeDrag = nil
                                        HapticFeedback.medium()
                                        store.updateLayout(for: kind, deviceType: deviceType) { bp in
                                            _ = bp.resizeButton(
                                                id: finalDrag.buttonID,
                                                colSpan: finalDrag.snappedColSpan,
                                                rowSpan: finalDrag.snappedRowSpan
                                            )
                                        }
                                    }
                            )
                    }
                }
            }
        } else if let holdAction = button.item.holdAction(for: deviceType) {
            PhysicalHoldActionChip(
                title: button.item.title(for: deviceType),
                icon: button.item.systemImage(for: deviceType),
                action: holdAction,
                isLargeTile: isLarge,
                usesSecondarySurface: !button.item.isPlainPhysicalKey
            )
            .environmentObject(controller)
        } else {
            let visualState: (title: String, icon: String, active: Bool, activeColor: Color, idleIcon: Color) = {
                let defaultTitle = button.item.title(for: deviceType)
                let defaultIcon = button.item.systemImage(for: deviceType)
                if button.item == .openKeyboard {
                    return (defaultTitle, defaultIcon, true, .accentColor, .purple)
                }
                if case .customModule = button.item {
                    return (defaultTitle, defaultIcon, false, .purple, .purple)
                }
                if case .shortcut(.appSwitch) = button.item, deviceType == .iPadOS {
                    return (defaultTitle, defaultIcon, controller.isTaskSwitcherActive, .accentColor, .secondary)
                }
                return (defaultTitle, defaultIcon, false, .accentColor, .secondary)
            }()

            CustomizableShortcutChip(
                title: visualState.title,
                icon: visualState.icon,
                isLargeTile: isLarge,
                isActive: visualState.active,
                activeColor: visualState.activeColor,
                idleIconColor: visualState.idleIcon,
                onTap: {
                    onExecuteItem(button.item)
                },
                onLongPressCustomize: {
                    selectedButtonID = button.id
                    onToggleCustomize()
                }
            )
        }
    }

    private var fixedCustomizeButton: some View {
        Button {
            HapticFeedback.selection()
            onToggleCustomize()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: isCustomizing ? "checkmark" : "slider.horizontal.2.square.on.square")
                    .font(.caption2.weight(.bold))
                Text(isCustomizing ? AppL10n.tr("完成") : AppL10n.tr("自定义"))
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isCustomizing ? Color.accentColor : Color(uiColor: .tertiarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isCustomizing ? Color.accentColor : Color.accentColor.opacity(0.42),
                        lineWidth: isCustomizing ? 1.2 : 0.9
                    )
            )
            .foregroundStyle(isCustomizing ? .white : Color.accentColor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCustomizing ? AppL10n.tr("完成布局自定义") : AppL10n.tr("自定义页面布局与按键"))
    }
}

private struct BlueprintEmptyCellCoord: Hashable {
    let row: Int
    let col: Int
}

private extension SurfaceBlueprintLayout {
    func emptyVisibleCellCoords() -> [BlueprintEmptyCellCoord] {
        emptyVisibleCells().map { BlueprintEmptyCellCoord(row: $0.row, col: $0.col) }
    }
}

/// Curved corner resize handle `⌟` matching iOS 18 Control Center's interactive module resize grip.
struct BlueprintCornerResizeHandle: View {
    let isProminent: Bool

    var body: some View {
        Canvas { context, size in
            var path = Path()
            let r: CGFloat = 9
            let pad: CGFloat = 5
            let right = size.width - pad
            let bottom = size.height - pad
            path.move(to: CGPoint(x: right, y: bottom - r - 2))
            path.addLine(to: CGPoint(x: right, y: bottom - r))
            path.addQuadCurve(
                to: CGPoint(x: right - r, y: bottom),
                control: CGPoint(x: right, y: bottom)
            )
            path.addLine(to: CGPoint(x: right - r - 2, y: bottom))

            context.stroke(
                path,
                with: .color(isProminent ? Color.accentColor : Color.secondary.opacity(0.75)),
                style: StrokeStyle(lineWidth: isProminent ? 3.2 : 2.4, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

private struct BlueprintEmptyGridCell: View {
    let onTapAdd: () -> Void
    let onDropExistingButton: (UUID) -> Void

    @State private var isDropTargeted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isDropTargeted
                        ? Color.accentColor.opacity(0.22)
                        : Color(uiColor: .secondarySystemBackground).opacity(0.45)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.32),
                            style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1, dash: [4, 3])
                        )
                )

            Image(systemName: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.65))
        }
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onTapGesture {
            HapticFeedback.selection()
            onTapAdd()
        }
        .dropDestination(for: String.self) { payloads, _ in
            guard let first = payloads.first,
                  first.hasPrefix("btn:"),
                  let uuid = UUID(uuidString: String(first.dropFirst("btn:".count))) else {
                return false
            }
            HapticFeedback.medium()
            onDropExistingButton(uuid)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }
}

private struct BlueprintEditableTileBody: View {
    let button: ComboGridButton
    let deviceType: HostDeviceType
    let isSelected: Bool
    let onTap: () -> Void
    let onDropExistingButton: (UUID) -> Void

    @State private var isDropTargeted = false

    var body: some View {
        let icon = button.item.systemImage(for: deviceType)
        let title = button.item.title(for: deviceType)
        let isPlain = button.item.isPlainPhysicalKey
        let isLarge = (button.colSpan >= 2 || button.rowSpan >= 2)
        let radius: CGFloat = isLarge ? 14 : 11
        let tint: Color = button.item.isCustomModuleItem ? .purple : (isPlain ? .teal : .accentColor)

        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    isDropTargeted
                        ? Color.accentColor.opacity(0.24)
                        : (isSelected ? tint.opacity(0.14) : Color(uiColor: .secondarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            isDropTargeted
                                ? Color.accentColor
                                : (isSelected ? tint : Color.secondary.opacity(0.38)),
                            lineWidth: (isDropTargeted || isSelected) ? 1.8 : 0.9
                        )
                )

            VStack(spacing: 2) {
                HStack(spacing: isLarge ? 5 : 3) {
                    if !icon.isEmpty {
                        Image(systemName: icon)
                            .font(.system(size: isLarge ? 15 : 11, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(title)
                        .font(isLarge ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .foregroundStyle(.primary)
                }
                if isLarge || isSelected {
                    Text(isSelected ? AppL10n.tr("点按换键 · %@", "\(button.sizeLabel)") : button.sizeLabel)
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                        .foregroundStyle(isSelected ? tint : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .scaleEffect(isDropTargeted ? 1.04 : 1.0)
        .animation(.spring(response: 0.20, dampingFraction: 0.78), value: isDropTargeted)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onTapGesture {
            HapticFeedback.selection()
            onTap()
        }
        .draggable("btn:\(button.id.uuidString)") {
            HStack(spacing: 4) {
                if !icon.isEmpty {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(tint)
                }
                Text("\(title) \(button.sizeLabel)")
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tint, lineWidth: 1.2))
        }
        .dropDestination(for: String.self) { payloads, _ in
            guard let first = payloads.first,
                  first.hasPrefix("btn:"),
                  let uuid = UUID(uuidString: String(first.dropFirst("btn:".count))) else {
                return false
            }
            guard uuid != button.id else { return false }
            HapticFeedback.medium()
            onDropExistingButton(uuid)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }
}

// MARK: - Shared Shortcut & Multi-Finger Gesture Executor (Reused by Combo & Air Mouse Surfaces)

@MainActor
enum ComboSurfaceActionHelper {
    @discardableResult
    static func executeComboBarItem(
        _ item: ComboBarItem,
        deviceType: HostDeviceType,
        controller: HIDDeviceController,
        onOpenKeyboard: () -> Void,
        onCustomModule: (ComboCustomModule) -> Void = { _ in }
    ) -> String? {
        switch item {
        case .openKeyboard:
            onOpenKeyboard()
            return nil

        case .customModule(let module):
            onCustomModule(module)
            return nil

        case .media(let mediaAction):
            controller.tapConsumer(mediaAction.consumerUsage)
            return item.title(for: deviceType)

        case .shortcut(let action):
            guard let holdAction = action.holdAction(for: deviceType) else {
                controller.triggerOrStepTaskSwitcher()
                return action.feedbackLabel(for: deviceType)
            }
            switch holdAction {
            case .key(let keyCode):
                controller.pressKey(keyCode)
            case .shortcut(let keyCode, let modifiers):
                controller.pressShortcut(keyCode, modifiers: modifiers)
            case .consumer(let usage):
                controller.tapConsumer(usage)
            case .modifier(let mod):
                controller.setHeldModifier(mod, pressed: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    controller.setHeldModifier(mod, pressed: false)
                }
            }
            return action.feedbackLabel(for: deviceType)

        case .plainKey, .plainModifier, .plainFn:
            return nil
        }
    }

    @discardableResult
    static func handleMultiFingerSwipe(
        _ direction: MacTrackpadSwipeDirection,
        deviceType: HostDeviceType,
        naturalScrolling: Bool,
        controller: HIDDeviceController
    ) -> String {
        HapticFeedback.medium()
        switch deviceType {
        case .macOS:
            switch direction {
            case .up:
                controller.pressShortcut(.upArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃↑ · 调度中心")
            case .down:
                controller.pressShortcut(.downArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃↓ · 应用窗口")
            case .left, .right:
                let goNextSpace = (direction == .left) == naturalScrolling
                let arrowKey: HIDKeyCode = goNextSpace ? .rightArrow : .leftArrow
                controller.pressShortcut(arrowKey, modifiers: .leftControl)
                return goNextSpace ? AppL10n.tr("⌃→ · 下一桌面") : AppL10n.tr("⌃← · 上一桌面")
            }

        case .iPadOS:
            switch direction {
            case .up:
                controller.triggerOrStepTaskSwitcher()
                return AppL10n.tr("⌘Tab · 多任务列表")
            case .down:
                if controller.isTaskSwitcherActive {
                    controller.cancelTaskSwitcher()
                    return AppL10n.tr("⎋ 已取消多任务")
                } else {
                    controller.pressShortcut(.h, modifiers: .leftGUI)
                    return AppL10n.tr("⌘H · 回到主屏")
                }
            case .left, .right:
                if controller.isTaskSwitcherActive {
                    let goNext = (direction == .left) == naturalScrolling
                    controller.triggerOrStepTaskSwitcher(backward: !goNext)
                    return goNext ? AppL10n.tr("⌘Tab · 下一个任务") : AppL10n.tr("⌘⇧Tab · 上一个任务")
                } else {
                    let goForward = (direction == .left) == naturalScrolling
                    let key: HIDKeyCode = goForward ? .rightBracket : .leftBracket
                    controller.pressShortcut(key, modifiers: .leftGUI)
                    return goForward ? AppL10n.tr("⌘] · 前进") : AppL10n.tr("⌘[ · 后退")
                }
            }

        case .windows:
            switch direction {
            case .up:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                return AppL10n.tr("Win+Tab · 任务视图")
            case .down:
                controller.pressShortcut(.d, modifiers: .leftGUI)
                return AppL10n.tr("Win+D · 显示桌面")
            case .left, .right:
                let goNextDesktop = (direction == .left) == naturalScrolling
                let arrowKey: HIDKeyCode = goNextDesktop ? .rightArrow : .leftArrow
                controller.pressShortcut(arrowKey, modifiers: [.leftControl, .leftGUI])
                return goNextDesktop ? AppL10n.tr("Ctrl+Win+→ · 下一桌面") : AppL10n.tr("Ctrl+Win+← · 上一桌面")
            }

        case .androidTablet:
            switch AndroidTabletSwipeAction.action(for: direction, naturalScrolling: naturalScrolling) {
            case .home:
                controller.tapConsumer(.acHome)
                return AppL10n.tr("⌂ · 返回主页")
            case .back:
                controller.tapConsumer(.acBack)
                return AppL10n.tr("← · 返回")
            case .recentApps:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                return AppL10n.tr("❖Tab · 多任务")
            }

        case .androidTV:
            switch direction {
            case .up:
                controller.tapConsumer(.acHome)
                return AppL10n.tr("⌂ · 返回主页")
            case .down:
                controller.tapConsumer(.acBack)
                return AppL10n.tr("← · 返回")
            case .left, .right:
                let goRight = (direction == .left) == naturalScrolling
                controller.pressKey(goRight ? .rightArrow : .leftArrow)
                return goRight ? AppL10n.tr("→ 右切换") : AppL10n.tr("← 左切换")
            }
        }
    }

    static func handlePinchZoom(
        _ step: MacTrackpadZoomStep,
        deviceType: HostDeviceType,
        controller: HIDDeviceController
    ) -> String? {
        guard deviceType.supportsPinchZoom else { return nil }
        HapticFeedback.light()
        let modLabel = deviceType.primaryModifierLabel
        switch step {
        case .zoomIn:
            controller.pressShortcut(.equal, modifiers: deviceType.primaryModifier)
            return AppL10n.tr("%@+ · 放大", "\(modLabel)")
        case .zoomOut:
            controller.pressShortcut(.minus, modifiers: deviceType.primaryModifier)
            return AppL10n.tr("%@- · 缩小", "\(modLabel)")
        }
    }

    @discardableResult
    static func executeRadarSwipeAction(
        _ action: RadarSwipeAction,
        deviceType: HostDeviceType,
        controller: HIDDeviceController,
        onRecenter: () -> Void,
        onOpenKeyboard: () -> Void
    ) -> String? {
        switch action {
        case .none:
            return nil

        case .previousSpace:
            switch deviceType {
            case .macOS:
                controller.pressShortcut(.leftArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃← · 上一屏幕")
            case .windows:
                controller.pressShortcut(.leftArrow, modifiers: [.leftControl, .leftGUI])
                return AppL10n.tr("Ctrl+Win+← · 上一屏幕")
            case .iPadOS:
                if controller.isTaskSwitcherActive {
                    controller.triggerOrStepTaskSwitcher(backward: true)
                    return AppL10n.tr("⌘⇧Tab · 上一个任务")
                } else {
                    controller.pressShortcut(.leftBracket, modifiers: .leftGUI)
                    return AppL10n.tr("⌘[ · 后退")
                }
            case .androidTablet, .androidTV:
                controller.tapConsumer(.acBack)
                return AppL10n.tr("← · 返回")
            }

        case .nextSpace:
            switch deviceType {
            case .macOS:
                controller.pressShortcut(.rightArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃→ · 下一屏幕")
            case .windows:
                controller.pressShortcut(.rightArrow, modifiers: [.leftControl, .leftGUI])
                return AppL10n.tr("Ctrl+Win+→ · 下一屏幕")
            case .iPadOS:
                if controller.isTaskSwitcherActive {
                    controller.triggerOrStepTaskSwitcher(backward: false)
                    return AppL10n.tr("⌘Tab · 下一个任务")
                } else {
                    controller.pressShortcut(.rightBracket, modifiers: .leftGUI)
                    return AppL10n.tr("⌘] · 前进")
                }
            case .androidTablet:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                return AppL10n.tr("❖Tab · 多任务")
            case .androidTV:
                controller.pressKey(.rightArrow)
                return AppL10n.tr("→ · 右切换")
            }

        case .missionControl:
            switch deviceType {
            case .macOS:
                controller.pressShortcut(.upArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃↑ · 调度中心")
            case .windows:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                return AppL10n.tr("Win+Tab · 任务视图")
            case .iPadOS:
                controller.triggerOrStepTaskSwitcher()
                return AppL10n.tr("⌘Tab · 多任务")
            case .androidTablet:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                return AppL10n.tr("❖Tab · 多任务")
            case .androidTV:
                controller.pressShortcut(.tab, modifiers: .leftAlt)
                return AppL10n.tr("Alt+Tab · 多任务")
            }

        case .appExpose:
            switch deviceType {
            case .macOS:
                controller.pressShortcut(.downArrow, modifiers: .leftControl)
                return AppL10n.tr("⌃↓ · 应用窗口")
            case .windows:
                controller.pressShortcut(.d, modifiers: .leftGUI)
                return AppL10n.tr("Win+D · 显示桌面")
            case .iPadOS:
                if controller.isTaskSwitcherActive {
                    controller.cancelTaskSwitcher()
                    return AppL10n.tr("⎋ · 已取消多任务")
                } else {
                    controller.pressShortcut(.h, modifiers: .leftGUI)
                    return AppL10n.tr("⌘H · 主屏幕")
                }
            case .androidTablet, .androidTV:
                controller.tapConsumer(.acHome)
                return AppL10n.tr("⌂ · 主页")
            }

        case .recenterAirMouse:
            onRecenter()
            return AppL10n.tr("◎ · 已回中校准")

        case .shortcut(let s):
            return executeComboBarItem(
                .shortcut(s),
                deviceType: deviceType,
                controller: controller,
                onOpenKeyboard: onOpenKeyboard
            )

        case .media(let m):
            return executeComboBarItem(
                .media(m),
                deviceType: deviceType,
                controller: controller,
                onOpenKeyboard: onOpenKeyboard
            )

        case .openKeyboard:
            onOpenKeyboard()
            return nil
        }
    }
}

// MARK: - Air Mouse 4-Direction Radar Swipe Config Overlay & Half-Sheet Picker

struct RadarSwipeConfigOverlay: View {
    let mapping: RadarSwipeMapping
    let deviceType: HostDeviceType
    let onTapDirection: (RadarSwipeDirection) -> Void

    var body: some View {
        VStack(spacing: 5) {
            directionChip(.up)
            HStack(spacing: 8) {
                directionChip(.left)
                directionChip(.right)
            }
            directionChip(.down)
        }
        .padding(.horizontal, 12)
    }

    private func directionChip(_ direction: RadarSwipeDirection) -> some View {
        let action = mapping[direction]
        let isDisabled = (action == .none)
        return Button {
            HapticFeedback.selection()
            onTapDirection(direction)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: direction.arrowSymbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isDisabled ? Color.secondary : Color.cyan)
                Text(action.title(for: deviceType))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isDisabled ? .secondary : .primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                isDisabled ? Color.secondary.opacity(0.35) : Color.cyan.opacity(0.65),
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct RadarSwipePickerSheet: View {
    let direction: RadarSwipeDirection
    let currentAction: RadarSwipeAction
    let deviceType: HostDeviceType
    let onPick: (RadarSwipeAction) -> Void
    @Environment(\.dismiss) private var dismiss

    private enum SectionTab: String, CaseIterable, Identifiable {
        case system = "空间与窗口"
        case shortcuts = "常用快捷"
        case media = "媒体与界面"
        var id: String { rawValue }
    }

    @State private var selectedTab: SectionTab = .system
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)

    private func candidates(for tab: SectionTab) -> [RadarSwipeAction] {
        switch tab {
        case .system: return RadarSwipeAction.systemCandidates
        case .shortcuts: return RadarSwipeAction.shortcutCandidates
        case .media: return RadarSwipeAction.mediaAndUICandidates
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(SectionTab.allCases) { tab in
                                let isSelected = (tab == selectedTab)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.20)) {
                                        selectedTab = tab
                                    }
                                } label: {
                                    Text(tab.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? Color.cyan : Color(uiColor: .secondarySystemGroupedBackground))
                                        )
                                        .foregroundStyle(isSelected ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                                .id(tab)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .onChange(of: selectedTab) { _, next in
                        HapticFeedback.selection()
                        withAnimation(.easeInOut(duration: 0.20)) {
                            proxy.scrollTo(next, anchor: .center)
                        }
                    }
                }

                TabView(selection: $selectedTab) {
                    ForEach(SectionTab.allCases) { tab in
                        ScrollView(.vertical, showsIndicators: true) {
                            LazyVGrid(columns: columns, spacing: 9) {
                                ForEach(candidates(for: tab)) { action in
                                    actionTile(action)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                        }
                        .tag(tab)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .padding(.top, 8)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("设置雷达「\(direction.label)」动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func actionTile(_ action: RadarSwipeAction) -> some View {
        let isSelected = (action == currentAction)
        let isDisabled = (action == .none)
        return Button {
            HapticFeedback.medium()
            onPick(action)
            dismiss()
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: action.systemImage(for: deviceType))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : (isDisabled ? .secondary : .cyan))
                    Text(action.title(for: deviceType))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                Text(action.subtitle(for: deviceType))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isSelected ? Color.cyan : Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.cyan : Color(uiColor: .separator).opacity(0.25),
                        lineWidth: 0.9
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
