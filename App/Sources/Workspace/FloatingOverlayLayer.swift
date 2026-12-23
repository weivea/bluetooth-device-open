import BLEHIDOpenCore
import CoreBluetooth
import SwiftUI

enum FloatingDockEdge: String {
    case top
    case bottom
    case leading
    case trailing
}

/// Layer 1: Floating settings trigger (long-press draggable, snaps to all 4 screen edges)
/// and an expandable frosted-glass multi-row/multi-column quick command panel.
struct FloatingOverlayLayer: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore

    @ObservedObject var panelStore: ModularPanelStore
    @Binding var activeSurface: ControlSurfaceKind
    @Binding var isMenuExpanded: Bool
    var showsFloatingTrigger: Bool = true
    let onCreateCustomPanel: () -> Void
    let openControlCenter: (ControlCenterDestination) -> Void

    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @AppStorage(AppSettingsKey.fabDockEdge) private var dockEdgeRaw = AppSettingsDefault.fabDockEdge
    @AppStorage(AppSettingsKey.fabEdgeFraction) private var edgeFraction = AppSettingsDefault.fabEdgeFraction
    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var gamepadMotionModeRaw = AppSettingsDefault.gamepadMotionMode
    @AppStorage(AppSettingsKey.gamepadRumbleEnabled) private var gamepadRumbleEnabled = AppSettingsDefault.gamepadRumbleEnabled
    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseHorizontalFOV) private var airMouseHorizontalFOV = AppSettingsDefault.airMouseHorizontalFOV
    @AppStorage(AppSettingsKey.airMouseRelativeSensitivity) private var airMouseRelativeSensitivity = AppSettingsDefault.airMouseRelativeSensitivity
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var airMouseShakeRecenter = AppSettingsDefault.airMouseShakeRecenter

    @State private var isDraggingButton = false
    @State private var dragStartCenter: CGPoint?
    @State private var dragPosition: CGPoint?
    @State private var hasExceededTapThreshold = false
    @State private var pendingDeleteCustomPanel: ModularPanelPreset?
    @State private var pendingRenameCustomPanel: ModularPanelPreset?
    @State private var renamePanelDraft = ""
    @State private var showProShowcase = false

    private let buttonDiameter: CGFloat = 38
    private let edgeMargin: CGFloat = 6

    private var currentTriggerWidth: CGFloat {
        buttonDiameter
    }

    private var dockEdge: FloatingDockEdge {
        FloatingDockEdge(rawValue: dockEdgeRaw) ?? .trailing
    }

    var body: some View {
        GeometryReader { proxy in
            let containerSize = proxy.size
            let dockedPoint = dockedCenter(in: containerSize)
            let currentCenter = dragPosition ?? dockedPoint

            ZStack {
                if isMenuExpanded {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                isMenuExpanded = false
                            }
                        }

                    let anchor = showsFloatingTrigger
                        ? currentCenter
                        : CGPoint(x: containerSize.width - 26, y: 26)
                    panelPositioned(in: containerSize, anchor: anchor)
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.9, anchor: panelScaleAnchor(for: anchor, in: containerSize)).combined(with: .opacity),
                                removal: .scale(scale: 0.94, anchor: panelScaleAnchor(for: anchor, in: containerSize)).combined(with: .opacity)
                            )
                        )
                }

                if showsFloatingTrigger {
                    floatingTriggerButton
                        .position(currentCenter)
                        .highPriorityGesture(
                            tapOrDragGesture(
                                containerSize: containerSize,
                                fallbackStart: dockedPoint,
                                currentCenter: currentCenter
                            )
                        )
                        .zIndex(2)
                }
            }
            .coordinateSpace(name: "floatingOverlaySpace")
        }
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $showProShowcase) {
            ProUpgradeShowcaseSheet(initialSlide: .smoothTrackpad)
        }
        .alert(
            "删除自定义面板？",
            isPresented: Binding(
                get: { pendingDeleteCustomPanel != nil },
                set: { if !$0 { pendingDeleteCustomPanel = nil } }
            )
        ) {
            Button("删除", role: .destructive) {
                if let target = pendingDeleteCustomPanel {
                    let deviceType = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
                    if panelStore.activeCustomPanelID == target.id {
                        controller.releaseAllInputs()
                        panelStore.activeCustomPanelID = nil
                        activeSurface = .combo
                    }
                    panelStore.deleteCustomPreset(id: target.id, for: deviceType)
                }
                pendingDeleteCustomPanel = nil
            }
            Button("取消", role: .cancel) {
                pendingDeleteCustomPanel = nil
            }
        } message: {
            if let target = pendingDeleteCustomPanel {
                Text("将永久删除「\(target.name)」，此操作不可撤销。")
            }
        }
        .alert(
            "重命名面板",
            isPresented: Binding(
                get: { pendingRenameCustomPanel != nil },
                set: { if !$0 { pendingRenameCustomPanel = nil } }
            )
        ) {
            TextField("面板名称", text: $renamePanelDraft)
            Button("保存") {
                if let target = pendingRenameCustomPanel {
                    let deviceType = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
                    panelStore.renamePreset(id: target.id, to: renamePanelDraft, for: deviceType)
                }
                pendingRenameCustomPanel = nil
                renamePanelDraft = ""
            }
            Button("取消", role: .cancel) {
                pendingRenameCustomPanel = nil
                renamePanelDraft = ""
            }
        }
    }

    // MARK: - Draggable Floating Settings Trigger

    private var floatingTriggerButton: some View {
        let shape = Circle()

        return ZStack(alignment: .topTrailing) {
            shape
                .fill(.ultraThinMaterial)
                .frame(width: buttonDiameter, height: buttonDiameter)
                .overlay(
                    shape
                        .strokeBorder(
                            isDraggingButton ? Color.accentColor : Color.primary.opacity(0.18),
                            lineWidth: isDraggingButton ? 2 : 1
                        )
                )
                .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 3)
                .overlay {
                    Image(systemName: isMenuExpanded ? "xmark" : "slider.horizontal.3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .rotationEffect(.degrees(isMenuExpanded ? 90 : 0))
                        .frame(width: buttonDiameter, height: buttonDiameter)
                }

            // Live Bluetooth status dot on the floating trigger
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 1.5))
                .offset(x: 1, y: -1)
        }
        .scaleEffect(isDraggingButton ? 1.12 : 1.0)
        .animation(.spring(response: 0.20, dampingFraction: 0.72), value: isDraggingButton)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isMenuExpanded ? "收起快捷控制面板" : "展开快捷控制面板")
        .accessibilityHint("轻点展开控制面板，拖动可吸附到屏幕四边")
    }

    private func tapOrDragGesture(
        containerSize: CGSize,
        fallbackStart: CGPoint,
        currentCenter: CGPoint
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("floatingOverlaySpace"))
            .onChanged { value in
                if dragStartCenter == nil {
                    dragStartCenter = fallbackStart
                    hasExceededTapThreshold = false
                }
                let distance = hypot(value.translation.width, value.translation.height)
                if !hasExceededTapThreshold && distance >= 8 {
                    hasExceededTapThreshold = true
                    isDraggingButton = true
                    HapticFeedback.light()
                    if isMenuExpanded {
                        withAnimation(.easeOut(duration: 0.14)) {
                            isMenuExpanded = false
                        }
                    }
                }
                if hasExceededTapThreshold, let origin = dragStartCenter {
                    let next = CGPoint(
                        x: origin.x + value.translation.width,
                        y: origin.y + value.translation.height
                    )
                    dragPosition = clampedPoint(next, in: containerSize)
                }
            }
            .onEnded { value in
                let wasDragging = hasExceededTapThreshold
                let origin = dragStartCenter ?? fallbackStart
                dragStartCenter = nil
                hasExceededTapThreshold = false
                isDraggingButton = false

                if !wasDragging {
                    dragPosition = nil
                    HapticFeedback.selection()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        isMenuExpanded.toggle()
                    }
                    return
                }

                let dropPoint = clampedPoint(
                    CGPoint(x: origin.x + value.translation.width, y: origin.y + value.translation.height),
                    in: containerSize
                )
                let (edge, fraction) = nearestEdge(for: dropPoint, in: containerSize)
                HapticFeedback.light()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                    dockEdgeRaw = edge.rawValue
                    edgeFraction = Double(fraction)
                    dragPosition = nil
                }
            }
    }

    private func dockedCenter(in size: CGSize) -> CGPoint {
        let halfW = currentTriggerWidth * 0.5
        let halfH = buttonDiameter * 0.5
        let minX = edgeMargin + halfW
        let maxX = max(minX, size.width - edgeMargin - halfW)
        let minY = edgeMargin + halfH
        let maxY = max(minY, size.height - edgeMargin - halfH)
        let frac = CGFloat(min(max(edgeFraction, 0.0), 1.0))

        switch dockEdge {
        case .leading:
            return CGPoint(x: minX, y: minY + frac * (maxY - minY))
        case .trailing:
            return CGPoint(x: maxX, y: minY + frac * (maxY - minY))
        case .top:
            return CGPoint(x: minX + frac * (maxX - minX), y: minY)
        case .bottom:
            return CGPoint(x: minX + frac * (maxX - minX), y: maxY)
        }
    }

    private func clampedPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let halfW = currentTriggerWidth * 0.5
        let halfH = buttonDiameter * 0.5
        let minX = edgeMargin + halfW
        let maxX = max(minX, size.width - edgeMargin - halfW)
        let minY = edgeMargin + halfH
        let maxY = max(minY, size.height - edgeMargin - halfH)
        return CGPoint(
            x: min(max(point.x, minX), maxX),
            y: min(max(point.y, minY), maxY)
        )
    }

    private func nearestEdge(for point: CGPoint, in size: CGSize) -> (FloatingDockEdge, CGFloat) {
        let halfW = currentTriggerWidth * 0.5
        let halfH = buttonDiameter * 0.5
        let minX = edgeMargin + halfW
        let maxX = max(minX + 1, size.width - edgeMargin - halfW)
        let minY = edgeMargin + halfH
        let maxY = max(minY + 1, size.height - edgeMargin - halfH)

        let distances: [(FloatingDockEdge, CGFloat)] = [
            (.leading, abs(point.x - minX)),
            (.trailing, abs(maxX - point.x)),
            (.top, abs(point.y - minY)),
            (.bottom, abs(maxY - point.y))
        ]
        let closest = distances.min(by: { $0.1 < $1.1 })?.0 ?? .trailing

        let fraction: CGFloat
        switch closest {
        case .leading, .trailing:
            fraction = (point.y - minY) / (maxY - minY)
        case .top, .bottom:
            fraction = (point.x - minX) / (maxX - minX)
        }
        return (closest, min(max(fraction, 0.0), 1.0))
    }

    // MARK: - Frosted Quick Command Panel

    @ViewBuilder
    private func panelPositioned(in size: CGSize, anchor: CGPoint) -> some View {
        let isLandscape = size.width > size.height
        let isExpanded = min(size.width, size.height) >= 520
        let preferredWidth: CGFloat = isLandscape ? 640 : (isExpanded ? 520 : 348)
        let panelWidth = min(preferredWidth, max(260, size.width - 24))
        let horizontalAlignment: Alignment = anchor.x > size.width * 0.5 ? .trailing : .leading
        let verticalAlignment: Alignment = anchor.y > size.height * 0.55 ? .bottom : .top
        let combinedAlignment = Alignment(
            horizontal: horizontalAlignment.horizontal,
            vertical: verticalAlignment.vertical
        )
        let topInset: CGFloat = verticalAlignment == .top ? (buttonDiameter + edgeMargin * 2 + 4) : 12
        let bottomInset: CGFloat = verticalAlignment == .bottom ? (buttonDiameter + edgeMargin * 2 + 4) : 12

        quickCommandPanel(isLandscape: isLandscape, isExpanded: isExpanded)
            .frame(width: panelWidth)
            .frame(maxHeight: max(220, size.height - topInset - bottomInset))
            .padding(.horizontal, 12)
            .padding(.top, topInset)
            .padding(.bottom, bottomInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: combinedAlignment)
    }

    private func panelScaleAnchor(for center: CGPoint, in size: CGSize) -> UnitPoint {
        UnitPoint(
            x: center.x > size.width * 0.5 ? 0.92 : 0.08,
            y: center.y > size.height * 0.55 ? 0.92 : 0.08
        )
    }

    private var activeModularPreset: ModularPanelPreset {
        _ = panelStore.version
        let deviceType = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
        if let customID = panelStore.activeCustomPanelID,
           panelStore.presets(for: deviceType).contains(where: { $0.id == customID }) {
            return panelStore.preset(id: customID, for: deviceType)
        }
        switch activeSurface {
        case .combo:
            return panelStore.preset(id: ModularPanelPreset.comboBuiltInID, for: deviceType)
        case .comboLandscape:
            return panelStore.preset(id: ModularPanelPreset.comboLandscapeBuiltInID, for: deviceType)
        case .airMouse:
            return panelStore.preset(id: ModularPanelPreset.airMouseBuiltInID, for: deviceType)
        case .airMouseLandscape:
            return panelStore.preset(id: ModularPanelPreset.airMouseLandscapeBuiltInID, for: deviceType)
        case .mediaPresenter:
            return panelStore.preset(id: ModularPanelPreset.mediaPresenterBuiltInID, for: deviceType)
        case .iPadWorkspace:
            return panelStore.preset(id: ModularPanelPreset.iPadBuiltInID, for: deviceType)
        case .androidTabletWorkspace:
            return panelStore.preset(id: ModularPanelPreset.androidTabletBuiltInID, for: deviceType)
        case .androidTVRemote:
            return panelStore.preset(id: ModularPanelPreset.androidTVBuiltInID, for: deviceType)
        case .gamepadXbox:
            return panelStore.preset(id: ModularPanelPreset.xboxGamepadBuiltInID, for: deviceType)
        case .gamepadSwitch:
            return panelStore.preset(id: ModularPanelPreset.switchGamepadBuiltInID, for: deviceType)
        case .gamepadJoyConLeft:
            return panelStore.preset(id: ModularPanelPreset.joyConLeftGamepadBuiltInID, for: deviceType)
        case .gamepadJoyConRight:
            return panelStore.preset(id: ModularPanelPreset.joyConRightGamepadBuiltInID, for: deviceType)
        case .gamepadPSP:
            return panelStore.preset(id: ModularPanelPreset.pspGamepadBuiltInID, for: deviceType)
        }
    }

    private func quickCommandPanel(isLandscape: Bool, isExpanded: Bool = false) -> some View {
        let preset = activeModularPreset
        let showPointerSensitivity = preset.hasTrackpadWidget || activeSurface.showsPointerSensitivityControl
        let showAirMouseControls = preset.requiresAirMouseSensor
        let showGamepadControls = preset.requiresGamepadCapability

        let panelContent: AnyView = if isLandscape {
            // Landscape layout: keep status, host switcher, and the 4 quick buttons above the peripheral surface grid
            AnyView(
                VStack(alignment: .leading, spacing: 10) {
                    panelHeaderStatus
                    if !controller.connectedHosts.isEmpty {
                        quickHostSwitcherSection
                    }
                    quickActionsRow
                    proUpgradeBannerCard(compact: true)
                    surfaceSwitcherSection(columnsCount: 3, compact: true)
                    if showPointerSensitivity {
                        inlineSensitivityControl
                    }
                    if showAirMouseControls {
                        inlineAirMouseControl
                    }
                    if showGamepadControls {
                        inlineGamepadPresetControl
                    }
                }
                .padding(14)
            )
        } else {
            AnyView(
                VStack(alignment: .leading, spacing: 14) {
                    panelHeaderStatus
                    if !controller.connectedHosts.isEmpty {
                        quickHostSwitcherSection
                    }
                    quickActionsRow
                    proUpgradeBannerCard(compact: false)
                    surfaceSwitcherSection(columnsCount: isExpanded ? 3 : 2, compact: false)
                    if showPointerSensitivity {
                        inlineSensitivityControl
                    }
                    if showAirMouseControls {
                        inlineAirMouseControl
                    }
                    if showGamepadControls {
                        inlineGamepadPresetControl
                    }
                }
                .padding(16)
            )
        }

        return ViewThatFits(in: .vertical) {
            panelContent
            ScrollView(.vertical, showsIndicators: true) {
                panelContent
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.24), radius: 22, x: 0, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func proUpgradeBannerCard(compact: Bool) -> some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        let champagne = Color(red: 0.95, green: 0.83, blue: 0.56)
        return Button {
            HapticFeedback.selection()
            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                isMenuExpanded = false
            }
            showProShowcase = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [champagne, gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
                    Image(systemName: "crown.fill")
                        .font(.system(size: compact ? 13 : 15, weight: .bold))
                        .foregroundStyle(.black.opacity(0.82))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("探索 BT 外设 Pro")
                        .font(compact ? .caption.weight(.bold) : .subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("解锁 120Hz 触控 · 中文直输 · 无线耳麦 · 拍照传文件")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Text("了解 Pro")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(gold.opacity(0.18)))
                    .foregroundStyle(gold)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, compact ? 9 : 11)
            .padding(.vertical, compact ? 8 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground).opacity(0.84))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(gold.opacity(0.34), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var panelHeaderStatus: some View {
        Button {
            HapticFeedback.selection()
            isMenuExpanded = false
            openControlCenter(.connections)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusHeadline)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(statusSubtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(controller.activeProfile.kind.shortName)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                    .foregroundStyle(.secondary)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground).opacity(0.75))
            )
        }
        .buttonStyle(.plain)
    }

    private func surfaceSwitcherSection(columnsCount: Int, compact: Bool = false) -> some View {
        let primaryColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: max(2, min(columnsCount, 3)))
        let devicePresetColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        let gamepadColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnsCount)
        let deviceType = controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
        let customPanels = panelStore.customPresets(for: deviceType)
        let devicePresetSurfaces: [ControlSurfaceKind] = [
            .iPadWorkspace, .androidTabletWorkspace, .androidTVRemote
        ]
        let gamepadSurfaces: [ControlSurfaceKind] = [
            .gamepadXbox, .gamepadSwitch, .gamepadJoyConLeft, .gamepadJoyConRight, .gamepadPSP
        ]

        return VStack(alignment: .leading, spacing: compact ? 10 : 12) {
            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                Text("键鼠与演示")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if columnsCount >= 3 {
                    LazyVGrid(columns: primaryColumns, spacing: 8) {
                        orientableSurfaceTile(
                            title: "键鼠一体",
                            subtitle: "触控板 · 悬浮全键盘",
                            systemImage: "rectangle.and.hand.point.up.left.filled",
                            accentColor: .blue,
                            portraitSurface: .combo,
                            landscapeSurface: .comboLandscape,
                            compact: compact
                        )
                        orientableSurfaceTile(
                            title: "飞行键鼠",
                            subtitle: "体感空鼠 · 四向轻扫",
                            systemImage: "scope",
                            accentColor: .cyan,
                            portraitSurface: .airMouse,
                            landscapeSurface: .airMouseLandscape,
                            compact: compact
                        )
                        surfaceTile(.mediaPresenter, compact: compact)
                    }
                } else {
                    LazyVGrid(columns: primaryColumns, spacing: 8) {
                        orientableSurfaceTile(
                            title: "键鼠一体",
                            subtitle: "触控板 · 悬浮全键盘",
                            systemImage: "rectangle.and.hand.point.up.left.filled",
                            accentColor: .blue,
                            portraitSurface: .combo,
                            landscapeSurface: .comboLandscape,
                            compact: compact
                        )
                        orientableSurfaceTile(
                            title: "飞行键鼠",
                            subtitle: "体感空鼠 · 四向轻扫",
                            systemImage: "scope",
                            accentColor: .cyan,
                            portraitSurface: .airMouse,
                            landscapeSurface: .airMouseLandscape,
                            compact: compact
                        )
                    }
                    mediaPresenterFullWidthRow(compact: compact)
                }
            }

            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                Text("平板与电视 · 专属预设")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: devicePresetColumns, spacing: 8) {
                    ForEach(devicePresetSurfaces) { surface in
                        surfaceTile(surface, compact: true)
                    }
                }
            }

            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                Text("游戏手柄 · 横屏")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: gamepadColumns, spacing: 8) {
                    ForEach(gamepadSurfaces) { surface in
                        surfaceTile(surface, compact: compact)
                    }
                }
            }

            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                HStack {
                    Text("我的自定义面板")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        HapticFeedback.selection()
                        onCreateCustomPanel()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text("新增面板")
                                .font(.caption2.weight(.semibold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                        .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("新增自定义操作面板")
                }

                if customPanels.isEmpty {
                    Button {
                        HapticFeedback.selection()
                        onCreateCustomPanel()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.rectangle.on.rectangle")
                                .font(.caption.weight(.semibold))
                            Text("创建专属快捷键 / 剪辑 / 游戏面板")
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    LazyVGrid(columns: gamepadColumns, spacing: 8) {
                        ForEach(customPanels) { custom in
                            customPanelTile(custom, compact: compact)
                        }
                    }
                }
            }
        }
    }

    private func orientableSurfaceTile(
        title: String,
        subtitle: String,
        systemImage: String,
        accentColor: Color,
        portraitSurface: ControlSurfaceKind,
        landscapeSurface: ControlSurfaceKind,
        compact: Bool
    ) -> some View {
        let isUsingCustomPanel = panelStore.activeCustomPanelID != nil
        let isPortraitSelected = !isUsingCustomPanel && activeSurface == portraitSurface
        let isLandscapeSelected = !isUsingCustomPanel && activeSurface == landscapeSurface
        let isSelected = isPortraitSelected || isLandscapeSelected

        return VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            Button {
                activateSurface(isLandscapeSelected ? landscapeSurface : portraitSurface)
            } label: {
                VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                    HStack {
                        Image(systemName: systemImage)
                            .font(.system(size: compact ? 15 : 17, weight: .semibold))
                            .foregroundStyle(isSelected ? .white : accentColor)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.92))
                        }
                    }

                    Text(title)
                        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                orientationMiniPill(label: "竖屏", isActive: isPortraitSelected, parentSelected: isSelected) {
                    activateSurface(portraitSurface)
                }
                orientationMiniPill(label: "横屏", isActive: isLandscapeSelected, parentSelected: isSelected) {
                    activateSurface(landscapeSurface)
                }
            }
        }
        .padding(compact ? 9 : 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(accentColor.gradient) : AnyShapeStyle(Color(uiColor: .secondarySystemBackground).opacity(0.78)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.white.opacity(0.25) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
    }

    private func orientationMiniPill(
        label: String,
        isActive: Bool,
        parentSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            Text(label)
                .font(.system(size: 10, weight: isActive ? .bold : .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(
                            isActive
                                ? Color.white.opacity(0.95)
                                : (parentSelected ? Color.white.opacity(0.18) : Color.primary.opacity(0.07))
                        )
                )
                .foregroundStyle(
                    isActive
                        ? Color.accentColor
                        : (parentSelected ? Color.white.opacity(0.92) : Color.secondary)
                )
        }
        .buttonStyle(.plain)
    }

    private func mediaPresenterFullWidthRow(compact: Bool) -> some View {
        let surface: ControlSurfaceKind = .mediaPresenter
        let isSelected = (panelStore.activeCustomPanelID == nil) && (activeSurface == surface)
        return Button {
            activateSurface(surface)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: surface.systemImage)
                    .font(.system(size: compact ? 15 : 17, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : surface.accentColor)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(surface.title)
                        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                    Text("PPT / Keynote 盲操翻页 · 影音与音量遥控")
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                        .lineLimit(1)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.92))
                } else {
                    Text("竖屏")
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 8 : 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(surface.accentColor.gradient) : AnyShapeStyle(Color(uiColor: .secondarySystemBackground).opacity(0.78)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.white.opacity(0.25) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func activateSurface(_ surface: ControlSurfaceKind) {
        HapticFeedback.selection()
        panelStore.activeCustomPanelID = nil
        if activeSurface != surface {
            controller.releaseAllInputs()
            withAnimation(.easeInOut(duration: 0.18)) {
                activeSurface = surface
            }
        }
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isMenuExpanded = false
        }
    }

    private func customPanelTile(_ custom: ModularPanelPreset, compact: Bool = false) -> some View {
        let isSelected = panelStore.activeCustomPanelID == custom.id

        return ZStack(alignment: .topTrailing) {
            Button {
                HapticFeedback.selection()
                controller.releaseAllInputs()
                panelStore.activeCustomPanelID = custom.id
                switch custom.fullScreenGamepadConsole {
                case .xboxController: activeSurface = .gamepadXbox
                case .switchJoyConController: activeSurface = .gamepadSwitch
                case .joyConLeftController: activeSurface = .gamepadJoyConLeft
                case .joyConRightController: activeSurface = .gamepadJoyConRight
                case .pspController: activeSurface = .gamepadPSP
                case nil: activeSurface = .combo
                }
                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                    isMenuExpanded = false
                }
            } label: {
                VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                    HStack {
                        Image(systemName: custom.systemImage)
                            .font(.system(size: compact ? 15 : 17, weight: .semibold))
                            .foregroundStyle(isSelected ? .white : Color.purple)
                        Spacer(minLength: 24)
                    }

                    Text(custom.name)
                        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .lineLimit(1)

                    Text("自定义 · \(custom.effectiveOrientationLock.title) \(custom.gridColumns)×\(custom.gridRows)")
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                        .lineLimit(1)
                }
                .padding(compact ? 9 : 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isSelected ? Color.purple : Color(uiColor: .secondarySystemBackground).opacity(0.78))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.white.opacity(0.25) : Color.purple.opacity(0.22),
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)

            // Dedicated top-right manage menu on each custom panel card (Rename / Delete)
            Menu {
                Button {
                    renamePanelDraft = custom.name
                    pendingRenameCustomPanel = custom
                } label: {
                    Label("重命名", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    pendingDeleteCustomPanel = custom
                } label: {
                    Label("删除面板", systemImage: "trash")
                }
            } label: {
                Image(systemName: isSelected ? "ellipsis.circle.fill" : "ellipsis.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.92) : .secondary)
                    .padding(8)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("管理自定义面板 \(custom.name)")
        }
        .contextMenu {
            Button {
                renamePanelDraft = custom.name
                pendingRenameCustomPanel = custom
            } label: {
                Label("重命名", systemImage: "pencil")
            }

            Button(role: .destructive) {
                pendingDeleteCustomPanel = custom
            } label: {
                Label("删除面板", systemImage: "trash")
            }
        }
    }

    private func surfaceTile(_ surface: ControlSurfaceKind, compact: Bool = false) -> some View {
        let isUsingCustomPanel = panelStore.activeCustomPanelID != nil
        let isSelected = (activeSurface == surface) && !isUsingCustomPanel

        return Button {
            HapticFeedback.selection()
            panelStore.activeCustomPanelID = nil
            if activeSurface != surface {
                controller.releaseAllInputs()
                withAnimation(.easeInOut(duration: 0.18)) {
                    activeSurface = surface
                }
            }
            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                isMenuExpanded = false
            }
        } label: {
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                HStack {
                    Image(systemName: surface.systemImage)
                        .font(.system(size: compact ? 15 : 17, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : surface.accentColor)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }

                Text(surface.title)
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : .primary)
                    .lineLimit(1)

                Text(surface.shortSubtitle)
                    .font(.caption2)
                    .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                    .lineLimit(1)
            }
            .padding(compact ? 9 : 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? surface.accentColor : Color(uiColor: .secondarySystemBackground).opacity(0.78))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.white.opacity(0.25) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var quickHostSwitcherSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("快速切换目标主机")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(controller.connectedHosts.filter(\.isSubscribedToHID)) { host in
                        let name = hostAliases.displayName(
                            for: host.id,
                            fallbackName: controller.suggestedHostName(for: host.id)
                        )
                        let isActive = controller.activeHost?.id == host.id
                        Button {
                            HapticFeedback.selection()
                            if !isActive {
                                controller.focusHost(host.id)
                            } else {
                                controller.pauseAllHosts()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(isActive ? Color.green : Color.secondary.opacity(0.45))
                                    .frame(width: 7, height: 7)
                                Text(name)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isActive ? Color.accentColor.opacity(0.18) : Color(uiColor: .secondarySystemBackground).opacity(0.8))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isActive ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var inlineSensitivityControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("光标灵敏度", systemImage: "cursorarrow.motionlines")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.1fx", cursorSensitivity))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.primary)
            }
            Slider(value: $cursorSensitivity, in: AppSettingsDefault.cursorSensitivityRange, step: 0.1)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground).opacity(0.75))
        )
    }

    private var inlineAirMouseControl: some View {
        let mode = AirMouseTrackingMode(rawValue: airMouseModeRaw) ?? .absoluteRaycast
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("飞行键鼠", systemImage: "scope")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    HapticFeedback.selection()
                    airMouseShakeRecenter.toggle()
                } label: {
                    Label(
                        airMouseShakeRecenter ? "晃动校准开" : "晃动校准关",
                        systemImage: airMouseShakeRecenter ? "iphone.radiowaves.left.and.right" : "slash.circle"
                    )
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(airMouseShakeRecenter ? Color.cyan.opacity(0.18) : Color.primary.opacity(0.08)))
                    .foregroundStyle(airMouseShakeRecenter ? .cyan : .secondary)
                }
                .buttonStyle(.plain)
            }

            Picker("空鼠模式", selection: $airMouseModeRaw) {
                ForEach(AirMouseTrackingMode.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
            .pickerStyle(.segmented)

            if mode == .absoluteRaycast {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("指向视场角")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("±\(Int((airMouseHorizontalFOV * 0.5).rounded()))°")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                    }
                    Slider(value: $airMouseHorizontalFOV, in: AppSettingsDefault.airMouseHorizontalFOVRange, step: 2)
                        .controlSize(.small)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("相对灵敏度")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.1fx", airMouseRelativeSensitivity))
                            .font(.caption2.monospacedDigit().weight(.semibold))
                    }
                    Slider(value: $airMouseRelativeSensitivity, in: AppSettingsDefault.airMouseRelativeSensitivityRange, step: 0.1)
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground).opacity(0.75))
        )
    }

    private var inlineGamepadPresetControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("手柄与体感", systemImage: "gamecontroller")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    gamepadRumbleEnabled.toggle()
                    if gamepadRumbleEnabled {
                        GamepadHapticsEngine.shared.playTestRumble()
                    }
                } label: {
                    Label(gamepadRumbleEnabled ? "震动开" : "震动关", systemImage: gamepadRumbleEnabled ? "iphone.radiowaves.left.and.right" : "bell.slash")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(gamepadRumbleEnabled ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08)))
                        .foregroundStyle(gamepadRumbleEnabled ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }

            Picker("体感模式", selection: $gamepadMotionModeRaw) {
                ForEach(GamepadMotionMode.allCases) { mode in
                    Text(mode.shortLabel).tag(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground).opacity(0.75))
        )
    }

    private var quickActionsRow: some View {
        HStack(spacing: 8) {
            quickActionButtons
        }
    }

    private func quickActionsGrid(columnsCount: Int) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnsCount)
        return LazyVGrid(columns: columns, spacing: 8) {
            quickActionButtons
        }
    }

    @ViewBuilder
    private var quickActionButtons: some View {
        quickActionButton(
            title: "蓝牙连接",
            icon: "antenna.radiowaves.left.and.right",
            active: controller.hasActiveHost
        ) {
            isMenuExpanded = false
            openControlCenter(.connections)
        }

        quickActionButton(
            title: controller.isDiscoverableForNewHost ? "广播中" : "广播配对",
            icon: controller.isDiscoverableForNewHost ? "dot.radiowaves.left.and.right" : "plus.circle",
            active: controller.isDiscoverableForNewHost
        ) {
            if controller.isDiscoverableForNewHost {
                controller.stopDiscoverableForNewHost()
            } else {
                controller.startDiscoverableForNewHost()
            }
        }

        quickActionButton(
            title: "释放卡键",
            icon: "arrow.counterclockwise",
            active: false
        ) {
            controller.releaseAllInputs()
        }

        quickActionButton(
            title: "全部设置",
            icon: "gearshape.fill",
            active: false
        ) {
            isMenuExpanded = false
            openControlCenter(.settings)
        }
    }

    private func quickActionButton(
        title: String,
        icon: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticFeedback.light()
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? Color.accentColor.opacity(0.18) : Color(uiColor: .secondarySystemBackground).opacity(0.8))
            )
            .foregroundStyle(active ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Status Helpers

    private var statusColor: Color {
        if controller.hasActiveHost { return .green }
        if controller.focusedHostID != nil || !controller.connectedHosts.isEmpty { return .orange }
        switch controller.bluetoothState {
        case .poweredOn:
            return controller.isAdvertising ? .blue : .orange
        case .poweredOff, .unauthorized:
            return .red
        default:
            return .gray
        }
    }

    private var statusHeadline: String {
        if let active = controller.activeHost {
            let name = hostAliases.displayName(for: active.id, fallbackName: controller.suggestedHostName(for: active.id))
            return "正在控制：\(name)"
        }
        if let focusedID = controller.focusedHostID {
            let name = hostAliases.displayName(for: focusedID, fallbackName: controller.suggestedHostName(for: focusedID))
            return "目标已离线：\(name)"
        }
        if !controller.connectedHosts.isEmpty {
            return "已暂停控制（\(controller.connectedHosts.count) 台已连接）"
        }
        switch controller.bluetoothState {
        case .poweredOn:
            if controller.isDiscoverableForNewHost { return "正在广播配对" }
            if controller.isAdvertising { return "正在等待主机重连..." }
            return controller.isAdvertisingAsleep ? "已省电休眠 · 点广播配对唤醒" : "未联机"
        case .poweredOff:
            return "蓝牙未开启"
        case .unauthorized:
            return "缺少蓝牙权限"
        default:
            return "正在初始化蓝牙"
        }
    }

    private var statusSubtitle: String {
        let connectedCount = controller.connectedHosts.filter(\.isSubscribedToHID).count
        if controller.hasActiveHost && connectedCount > 1 {
            return "共 \(connectedCount) 台已连接 · 仅控当前设备"
        }
        return "广播名: \(controller.peripheral.effectiveAdvertisedName)"
    }
}
