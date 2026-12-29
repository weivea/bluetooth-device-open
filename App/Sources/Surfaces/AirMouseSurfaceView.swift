import BLEHIDOpenCore
import SwiftUI

/// Full-screen "Air Mouse & Keyboard" (飞行键鼠) control surface.
///
/// Shares the unified bottom layout with Combo Surface ("键鼠一体"):
/// - Top: Mode switcher (`指哪打哪` / `相对空鼠`), transport channel badge, and status pill.
/// - Canvas: Laser radar + full multi-finger gesture pad (`DirectTrackpadSurface` with
///   `enablePointerMovement: false`: 2-finger smooth scroll/pinch/right-click, 1-finger click,
///   and 3-finger OS gestures WITHOUT moving the mouse pointer).
/// - Controls: Compact Air Mouse strip (Pause/Resume, Hold-to-Pause Clutch / Hold-to-Aim, Tuning),
///   pure physical Left | Middle | Right mouse buttons (direct multi-touch KeyDown/KeyUp),
///   dedicated Full Keyboard + Customize bar, and 2 customizable rows of 5 slots.
struct AirMouseSurfaceView: View {
    var onTriggerCustomModule: (ComboCustomModule) -> Void = { _ in }

    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var motion = AirMouseMotionController()
    @StateObject private var blueprintStore = SurfaceBlueprintStore()

    @AppStorage(AppSettingsKey.airMouseMode) private var modeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseHorizontalFOV) private var horizontalFOV = AppSettingsDefault.airMouseHorizontalFOV
    @AppStorage(AppSettingsKey.airMouseRelativeSensitivity) private var relativeSensitivity = AppSettingsDefault.airMouseRelativeSensitivity
    @AppStorage(AppSettingsKey.airMouseSmoothing) private var smoothing = AppSettingsDefault.airMouseSmoothing
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var shakeRecenter = AppSettingsDefault.airMouseShakeRecenter
    @AppStorage(AppSettingsKey.airMouseHoldToAim) private var holdToAim = AppSettingsDefault.airMouseHoldToAim
    @AppStorage(AppSettingsKey.scrollSensitivity) private var scrollSensitivity = AppSettingsDefault.scrollSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.fourFingerGesturesEnabled) private var fourFingerGesturesEnabled = AppSettingsDefault.fourFingerGesturesEnabled
    @AppStorage(AppSettingsKey.pinchToZoomEnabled) private var pinchToZoomEnabled = AppSettingsDefault.pinchToZoomEnabled
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @State private var isUserPaused = false
    @State private var isClutchHeld = false
    @State private var isHoldAimPressed = false
    @State private var isTuningExpanded = false
    @State private var isKeyboardPresented = false
    @State private var isCustomizingShortcuts = false
    @State private var activePickerTarget: BlueprintPickerTarget?
    @State private var activeRadarSwipeDirection: RadarSwipeDirection?
    @State private var gestureFeedback: String?
    @State private var feedbackTask: Task<Void, Never>?

    private var deviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var supportsAbsoluteMouse: Bool {
        HIDProfileResolutionPolicy.hostSupportsAbsoluteAirMouse(
            hostDeviceType: deviceType,
            isCompanionPointerActive: false
        )
    }

    private var trackingMode: AirMouseTrackingMode {
        let requested = AirMouseTrackingMode(rawValue: modeRaw) ?? .absoluteRaycast
        if requested == .absoluteRaycast && !supportsAbsoluteMouse {
            return .relativeAngular
        }
        return requested
    }

    private var isLeftMouseActive: Bool {
        controller.pressedMouseButtons.contains(.left)
    }

    private var isMiddleMouseActive: Bool {
        controller.pressedMouseButtons.contains(.middle)
    }

    private var isRightMouseActive: Bool {
        controller.pressedMouseButtons.contains(.right)
    }

    private var currentBlueprint: SurfaceBlueprintLayout {
        _ = blueprintStore.version
        return blueprintStore.layout(for: .airMouse, deviceType: deviceType)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                if isCustomizingShortcuts {
                    BlueprintEditTopBar(
                        layout: currentBlueprint,
                        deviceType: deviceType,
                        topRightClearance: 50,
                        onCopyFromOtherSurface: {
                            blueprintStore.copyButtons(from: .combo, to: .airMouse, deviceType: deviceType)
                            showGestureFeedback(AppL10n.tr("已同步「键鼠一体」自定义按键"))
                        },
                        onResetDefaults: {
                            blueprintStore.resetToDefault(for: .airMouse, deviceType: deviceType)
                        },
                        onDone: {
                            exitShortcutCustomization()
                        }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                } else {
                    topModeHeader
                        .padding(.trailing, 54)
                }

                if !isCustomizingShortcuts && isTuningExpanded {
                    inlineTuningCard
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    let bp = currentBlueprint
                    let spacing: CGFloat = 6

                    if isLandscape {
                        landscapeBlueprintBody(bp: bp, size: geo.size, spacing: spacing)
                    } else {
                        portraitBlueprintBody(bp: bp, size: geo.size, spacing: spacing)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.keyboard, edges: .bottom)

            if isKeyboardPresented {
                FullKeyboardOverlayView(
                    isPresented: $isKeyboardPresented,
                    subtitleNotice: AppL10n.tr("全功能键盘已弹出 · 空鼠光标已自动冻结")
                )
                .zIndex(5)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: isKeyboardPresented)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: isCustomizingShortcuts)
        .onAppear {
            motion.bind(controller: controller)
            syncMotionConfiguration()
            motion.start()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewAirReset") {
                isKeyboardPresented = false
                isTuningExpanded = false
                isCustomizingShortcuts = false
            }
            if ProcessInfo.processInfo.arguments.contains("-previewAirKeyboard") {
                isKeyboardPresented = true
                isTuningExpanded = false
            }
            if ProcessInfo.processInfo.arguments.contains("-previewAirTuning") {
                isTuningExpanded = true
                isKeyboardPresented = false
            }
            #endif
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
            isKeyboardPresented = false
            isCustomizingShortcuts = false
            activePickerTarget = nil
            activeRadarSwipeDirection = nil
            motion.setTypingPaused(false)
            motion.stop()
            controller.cancelTaskSwitcher()
            controller.releaseAllInputs()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                isCustomizingShortcuts = false
                activePickerTarget = nil
                activeRadarSwipeDirection = nil
                isClutchHeld = false
                isHoldAimPressed = false
                motion.stop()
                controller.cancelTaskSwitcher()
                controller.releaseAllMouseButtons()
            } else {
                syncMotionConfiguration()
                motion.setTypingPaused(isKeyboardPresented || isCustomizingShortcuts)
                motion.start()
            }
        }
        .onChange(of: modeRaw) { syncMotionConfiguration() }
        .onChange(of: horizontalFOV) { syncMotionConfiguration() }
        .onChange(of: relativeSensitivity) { syncMotionConfiguration() }
        .onChange(of: smoothing) { syncMotionConfiguration() }
        .onChange(of: shakeRecenter) { syncMotionConfiguration() }
        .onChange(of: holdToAim) { syncMotionConfiguration() }
        .onChange(of: isKeyboardPresented) { _, presented in
            if presented {
                isCustomizingShortcuts = false
                activePickerTarget = nil
                activeRadarSwipeDirection = nil
            }
            motion.setTypingPaused(presented || isCustomizingShortcuts)
        }
        .onChange(of: isCustomizingShortcuts) { _, customizing in
            motion.setTypingPaused(isKeyboardPresented || customizing)
        }
        .onChange(of: controller.activeProfile.kind) {
            syncMotionConfiguration()
        }
        .onChange(of: deviceType) {
            syncMotionConfiguration()
        }
        .sheet(item: $activePickerTarget) { target in
            BlueprintCandidatePickerSheet(target: target, deviceType: deviceType) { item in
                applyCandidate(item, to: target)
            }
        }
        .sheet(item: $activeRadarSwipeDirection) { direction in
            RadarSwipePickerSheet(
                direction: direction,
                currentAction: currentBlueprint.effectiveRadarSwipes[direction],
                deviceType: deviceType
            ) { action in
                blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { bp in
                    bp.setRadarSwipe(action, for: direction)
                }
            }
        }
    }

    // MARK: - Portrait & Landscape Unified Blueprint Layouts (5 Columns × 10 Blueprint Rows)

    @ViewBuilder
    private func portraitBlueprintBody(bp: SurfaceBlueprintLayout, size: CGSize, spacing: CGFloat) -> some View {
        let quickStripHeight: CGFloat = isCustomizingShortcuts ? 0 : 34
        let quickStripGap: CGFloat = isCustomizingShortcuts ? 0 : spacing
        let blueprintHeight = max(160, size.height - quickStripHeight - quickStripGap)
        let totalRows = bp.totalRows
        let unitRow = max(20, (blueprintHeight - spacing * CGFloat(totalRows - 1)) / CGFloat(totalRows))
        let rowStride = unitRow + spacing

        let radarHeight = unitRow * CGFloat(bp.canvasRows) + spacing * CGFloat(max(0, bp.canvasRows - 1))
        let mouseHeight = unitRow * CGFloat(bp.mouseRows) + spacing * CGFloat(max(0, bp.mouseRows - 1))
        let customHeight = unitRow * CGFloat(bp.customRows) + spacing * CGFloat(max(0, bp.customRows - 1))

        VStack(spacing: spacing) {
            ZStack {
                radarCard
                    .allowsHitTesting(!isCustomizingShortcuts)
                    .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                if isCustomizingShortcuts {
                    BlueprintHeightResizeOverlay(
                        title: AppL10n.tr("雷达四向滑板"),
                        rows: bp.canvasRows,
                        minRows: bp.kind.minCanvasRows,
                        maxRows: bp.totalRows - bp.kind.minCustomRows - bp.kind.minMouseRows,
                        rowStride: rowStride,
                        accentColor: .cyan
                    ) { nextRows in
                        blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { layout in
                            _ = layout.setCanvasRows(nextRows)
                        }
                    }

                    RadarSwipeConfigOverlay(
                        mapping: bp.effectiveRadarSwipes,
                        deviceType: deviceType
                    ) { direction in
                        activeRadarSwipeDirection = direction
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 22)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: radarHeight)

            if !isCustomizingShortcuts {
                airMouseQuickStrip(height: quickStripHeight)
            }

            ZStack {
                mouseButtonsBar(expanded: mouseHeight >= 76)
                    .allowsHitTesting(!isCustomizingShortcuts)
                    .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                if isCustomizingShortcuts {
                    BlueprintHeightResizeOverlay(
                        title: AppL10n.tr("鼠标与滚轮"),
                        rows: bp.mouseRows,
                        minRows: bp.kind.minMouseRows,
                        maxRows: bp.kind.maxMouseRows,
                        rowStride: rowStride,
                        accentColor: .indigo
                    ) { nextRows in
                        blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { layout in
                            _ = layout.setMouseRows(nextRows)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: mouseHeight)

            freeformBottomGrid(spacing: spacing)
                .frame(maxWidth: .infinity)
                .frame(height: customHeight)
        }
    }

    @ViewBuilder
    private func landscapeBlueprintBody(bp: SurfaceBlueprintLayout, size: CGSize, spacing: CGFloat) -> some View {
        let quickStripHeight: CGFloat = isCustomizingShortcuts ? 0 : 32
        let quickStripGap: CGFloat = isCustomizingShortcuts ? 0 : spacing
        let leftRows = max(2, bp.canvasRows + bp.mouseRows)
        let leftAvail = max(100, size.height - quickStripHeight - quickStripGap)
        let leftUnit = max(18, (leftAvail - spacing * CGFloat(leftRows - 1)) / CGFloat(leftRows))
        let leftStride = leftUnit + spacing
        let radarHeight = leftUnit * CGFloat(bp.canvasRows) + spacing * CGFloat(max(0, bp.canvasRows - 1))
        let mouseHeight = max(48, leftAvail - radarHeight - spacing)

        HStack(spacing: 10) {
            VStack(spacing: spacing) {
                ZStack {
                    radarCard
                        .allowsHitTesting(!isCustomizingShortcuts)
                        .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                    if isCustomizingShortcuts {
                        BlueprintHeightResizeOverlay(
                            title: AppL10n.tr("雷达四向滑板"),
                            rows: bp.canvasRows,
                            minRows: bp.kind.minCanvasRows,
                            maxRows: bp.totalRows - bp.kind.minCustomRows - bp.kind.minMouseRows,
                            rowStride: leftStride,
                            accentColor: .cyan
                        ) { nextRows in
                            blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { layout in
                                _ = layout.setCanvasRows(nextRows)
                            }
                        }

                        RadarSwipeConfigOverlay(
                            mapping: bp.effectiveRadarSwipes,
                            deviceType: deviceType
                        ) { direction in
                            activeRadarSwipeDirection = direction
                        }
                        .padding(.top, 14)
                        .padding(.bottom, 22)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: radarHeight)

                if !isCustomizingShortcuts {
                    airMouseQuickStrip(height: quickStripHeight)
                }

                ZStack {
                    mouseButtonsBar(expanded: mouseHeight >= 76)
                        .allowsHitTesting(!isCustomizingShortcuts)
                        .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                    if isCustomizingShortcuts {
                        BlueprintHeightResizeOverlay(
                            title: AppL10n.tr("鼠标与滚轮"),
                            rows: bp.mouseRows,
                            minRows: bp.kind.minMouseRows,
                            maxRows: bp.kind.maxMouseRows,
                            rowStride: leftStride,
                            accentColor: .indigo
                        ) { nextRows in
                            blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { layout in
                                _ = layout.setMouseRows(nextRows)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: mouseHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            freeformBottomGrid(spacing: 5)
                .frame(width: min(390, size.width * 0.48))
                .frame(maxHeight: .infinity)
        }
    }

    private func freeformBottomGrid(spacing: CGFloat) -> some View {
        SurfaceBlueprintCustomGridView(
            controller: controller,
            store: blueprintStore,
            kind: .airMouse,
            deviceType: deviceType,
            isCustomizing: isCustomizingShortcuts,
            spacing: spacing,
            onToggleCustomize: {
                if isCustomizingShortcuts {
                    exitShortcutCustomization()
                } else {
                    enterShortcutCustomization()
                }
            },
            onRequestPicker: { target in
                activePickerTarget = target
            },
            onExecuteItem: { item in
                if let feedback = ComboSurfaceActionHelper.executeComboBarItem(
                    item,
                    deviceType: deviceType,
                    controller: controller,
                    onOpenKeyboard: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            isTuningExpanded = false
                            isKeyboardPresented = true
                        }
                    },
                    onCustomModule: onTriggerCustomModule
                ) {
                    showGestureFeedback(feedback)
                }
            }
        )
    }

    private func enterShortcutCustomization() {
        isTuningExpanded = false
        isClutchHeld = false
        isHoldAimPressed = false
        motion.setClutchHeld(false)
        motion.setHoldToAimActive(false)
        controller.releaseAllInputs()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isCustomizingShortcuts = true
        }
    }

    private func exitShortcutCustomization() {
        activePickerTarget = nil
        activeRadarSwipeDirection = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isCustomizingShortcuts = false
        }
    }

    private func applyCandidate(_ item: ComboBarItem, to target: BlueprintPickerTarget) {
        blueprintStore.updateLayout(for: .airMouse, deviceType: deviceType) { bp in
            switch target {
            case .replaceButton(let id, _, _):
                _ = bp.replaceItem(of: id, with: item)
            case .fillEmptyCell(let row, let col):
                _ = bp.assign(item, atRow: row, col: col)
            }
        }
    }

    private func showGestureFeedback(_ text: String) {
        feedbackTask?.cancel()
        gestureFeedback = text
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            gestureFeedback = nil
        }
    }

    // MARK: - Top Header & Status Pill

    private var topModeHeader: some View {
        HStack(spacing: 8) {
            if supportsAbsoluteMouse {
                HStack(spacing: 2) {
                    ForEach(AirMouseTrackingMode.allCases) { mode in
                        let isSelected = trackingMode == mode
                        Button {
                            HapticFeedback.selection()
                            guard modeRaw != mode.rawValue else { return }
                            modeRaw = mode.rawValue
                            syncMotionConfiguration()
                        } label: {
                            Text(mode.shortTitle)
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color.accentColor : Color.clear)
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemBackground))
                )
                .frame(maxWidth: 196)
            } else {
                Text("相对位移 · \(deviceType.shortName)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(statusColor.opacity(0.14)))
            .overlay(Capsule().strokeBorder(statusColor.opacity(0.30), lineWidth: 1))
        }
        .frame(minHeight: 40)
    }

    // MARK: - Laser Crosshair Radar + Single-Finger 4-Direction Customizable Swipe Pad

    private var radarCard: some View {
        let swipeMapping = currentBlueprint.effectiveRadarSwipes
        return AirMouseRadarCard(
            telemetry: motion.telemetry,
            trackingMode: trackingMode,
            horizontalFOV: horizontalFOV,
            relativeSensitivity: relativeSensitivity,
            status: motion.status,
            laserColor: laserColor,
            borderColor: radarBorderColor,
            footerIcon: radarFooterIcon,
            footerHint: radarFooterHint,
            footerColor: radarFooterColor,
            gestureFeedback: gestureFeedback,
            swipeMapping: swipeMapping,
            deviceType: deviceType,
            onRecenter: { motion.recenterNow() },
            onTouchDown: { motion.notifyButtonTouchDown() },
            onClick: { button in
                HapticFeedback.light()
                if button == .left && controller.isTaskSwitcherActive {
                    controller.confirmTaskSwitcher()
                    showGestureFeedback(AppL10n.tr("✓ 已切换应用"))
                } else {
                    motion.clickButton(button)
                }
            },
            onSwipeDirection: { direction in
                let action = swipeMapping[direction]
                guard action != .none else { return }
                HapticFeedback.medium()
                if let feedback = ComboSurfaceActionHelper.executeRadarSwipeAction(
                    action,
                    deviceType: deviceType,
                    controller: controller,
                    onRecenter: { motion.recenterNow() },
                    onOpenKeyboard: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            isTuningExpanded = false
                            isKeyboardPresented = true
                        }
                    }
                ) {
                    showGestureFeedback(feedback)
                }
            }
        )
    }

    // MARK: - Compact Air Mouse Quick Strip + Mouse Bar + Dedicated Keyboard Bar

    private func airMouseQuickStrip(height: CGFloat, compactIconsOnly: Bool = false) -> some View {
        HStack(spacing: 7) {
            toggleChip(
                title: compactIconsOnly ? (isUserPaused ? AppL10n.tr("停") : AppL10n.tr("追")) : (isUserPaused ? AppL10n.tr("已暂停") : AppL10n.tr("追踪开")),
                icon: isUserPaused ? "pause.fill" : "play.fill",
                height: height,
                isActive: !isUserPaused,
                activeColor: .cyan
            ) {
                HapticFeedback.selection()
                isUserPaused.toggle()
                motion.setUserPaused(isUserPaused)
            }

            AirMouseHoldChip(
                title: holdToAim
                    ? (compactIconsOnly ? AppL10n.tr("瞄准") : (isHoldAimPressed ? AppL10n.tr("瞄准中...") : AppL10n.tr("按住移动")))
                    : (compactIconsOnly ? AppL10n.tr("离合") : (isClutchHeld ? AppL10n.tr("已暂停手姿") : AppL10n.tr("按住暂停 · 离合"))),
                icon: holdToAim ? "hand.point.up.left.fill" : "hand.raised.fill",
                height: height,
                isActive: holdToAim ? isHoldAimPressed : isClutchHeld,
                accentColor: holdToAim ? .cyan : .orange
            ) { pressed in
                HapticFeedback.light()
                if holdToAim {
                    isHoldAimPressed = pressed
                    motion.setHoldToAimActive(pressed)
                } else {
                    isClutchHeld = pressed
                    motion.setClutchHeld(pressed)
                }
            }

            toggleChip(
                title: compactIconsOnly ? AppL10n.tr("参") : AppL10n.tr("调参"),
                icon: "slider.horizontal.3",
                height: height,
                isActive: isTuningExpanded,
                activeColor: .indigo
            ) {
                HapticFeedback.selection()
                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                    isTuningExpanded.toggle()
                }
            }
        }
    }

    private func mouseButtonsBar(expanded: Bool) -> some View {
        HStack(spacing: 10) {
            AirMousePhysicalButton(
                title: AppL10n.tr("左键"),
                icon: expanded ? "cursorarrow.click" : nil,
                isActive: isLeftMouseActive
            ) { pressed in
                HapticFeedback.light()
                if controller.isTaskSwitcherActive {
                    if !pressed {
                        controller.confirmTaskSwitcher()
                        showGestureFeedback(AppL10n.tr("✓ 已切换应用"))
                    }
                } else {
                    motion.setButton(.left, pressed: pressed)
                }
            }

            AirMouseMiddleWheelPad(
                scrollSensitivity: scrollSensitivity,
                naturalScrolling: naturalScrolling,
                highResolutionScroll: deviceType.usesHighResolutionScroll,
                compact: !expanded,
                isMiddleActive: isMiddleMouseActive,
                onMiddlePressChange: { pressed in
                    HapticFeedback.light()
                    motion.setButton(.middle, pressed: pressed)
                },
                onMiddleClick: {
                    HapticFeedback.light()
                    motion.clickButton(.middle)
                },
                onContinuousScroll: { vertical in
                    controller.scrollContinuous(horizontal: 0, vertical: vertical)
                },
                onScrollEnd: {
                    controller.resetPointerAccumulators()
                }
            )

            AirMousePhysicalButton(
                title: AppL10n.tr("右键"),
                icon: expanded ? "cursorarrow.click.2" : nil,
                isActive: isRightMouseActive
            ) { pressed in
                HapticFeedback.light()
                motion.setButton(.right, pressed: pressed)
            }
        }
    }

    // MARK: - Inline Tuning Card

    private var inlineTuningCard: some View {
        VStack(spacing: 10) {
            if trackingMode == .absoluteRaycast {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("指向视场角（摆臂幅度）")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text("±\(Int((horizontalFOV * 0.5).rounded()))°")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $horizontalFOV, in: AppSettingsDefault.airMouseHorizontalFOVRange, step: 2)
                        .controlSize(.small)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("相对空鼠灵敏度")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text(String(format: "%.1fx", relativeSensitivity))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $relativeSensitivity, in: AppSettingsDefault.airMouseRelativeSensitivityRange, step: 0.1)
                        .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("1€ 防手抖平滑")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(smoothingLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Slider(value: $smoothing, in: AppSettingsDefault.airMouseSmoothingRange, step: 0.1)
                    .controlSize(.small)
            }

            HStack(spacing: 10) {
                Toggle("大幅晃动回中", isOn: $shakeRecenter)
                    .font(.caption.weight(.medium))
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                Toggle("按住才移动", isOn: $holdToAim)
                    .font(.caption.weight(.medium))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
        )
    }

    // MARK: - Subviews & Helpers

    private func toggleChip(
        title: String,
        icon: String,
        height: CGFloat,
        isActive: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isActive ? activeColor.opacity(0.18) : Color(uiColor: .secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isActive ? activeColor.opacity(0.55) : Color(uiColor: .separator).opacity(0.28), lineWidth: 1)
            )
            .foregroundStyle(isActive ? activeColor : .primary)
        }
        .buttonStyle(.plain)
    }

    private func syncMotionConfiguration() {
        motion.configure(
            mode: trackingMode,
            horizontalFOVDegrees: horizontalFOV,
            relativeSensitivity: relativeSensitivity,
            smoothingStrength: smoothing,
            shakeToRecenterEnabled: shakeRecenter,
            holdToAimEnabled: holdToAim
        )
    }

    // MARK: - Status Presentation

    private var statusColor: Color {
        switch motion.status {
        case .active: return .cyan
        case .recenteredFlash: return .green
        case .settlingShake, .shakeSuppressed: return .purple
        case .stabilizingClick: return .blue
        case .paused, .holdToAimWaiting: return .orange
        case .sensorUnavailable: return .secondary
        }
    }

    private var statusText: String {
        switch motion.status {
        case .active: return AppL10n.tr("追踪中")
        case .recenteredFlash: return AppL10n.tr("已回中 ✓")
        case .settlingShake: return AppL10n.tr("校准锁定中...")
        case .shakeSuppressed: return AppL10n.tr("防甩飞抑制")
        case .stabilizingClick: return AppL10n.tr("点击稳像")
        case .paused: return AppL10n.tr("已暂停")
        case .holdToAimWaiting: return AppL10n.tr("按住启用")
        case .sensorUnavailable: return AppL10n.tr("手势就绪")
        }
    }

    private var laserColor: Color {
        switch motion.status {
        case .recenteredFlash: return .green
        case .settlingShake, .shakeSuppressed: return .purple
        case .paused, .holdToAimWaiting: return .orange
        case .stabilizingClick: return .blue
        case .active, .sensorUnavailable: return .cyan
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private var radarBorderColor: Color {
        switch motion.status {
        case .recenteredFlash: return .green.opacity(0.85)
        case .settlingShake, .shakeSuppressed: return .purple.opacity(0.8)
        default: return colorScheme == .dark ? .white.opacity(0.14) : Color(uiColor: .separator).opacity(0.55)
        }
    }

    private var radarFooterIcon: String {
        switch motion.status {
        case .recenteredFlash: return "checkmark.circle.fill"
        case .settlingShake, .shakeSuppressed: return "waveform.path.ecg"
        default: return "hand.draw.fill"
        }
    }

    private var radarFooterHint: String {
        switch motion.status {
        case .recenteredFlash:
            return motion.lastRecenterReason == .shake ? AppL10n.tr("晃动校准完成 · 已回中") : AppL10n.tr("参考系已回中")
        case .settlingShake:
            return AppL10n.tr("请对准屏幕中央稳住手部...")
        case .shakeSuppressed:
            return AppL10n.tr("检测到剧烈晃动 · 冻结光标防甩飞")
        default:
            return AppL10n.tr("单指左键 · 双指右键 · 四向轻扫")
        }
    }

    private var radarFooterColor: Color {
        switch motion.status {
        case .recenteredFlash: return .green
        case .settlingShake, .shakeSuppressed: return .purple
        default: return colorScheme == .dark ? .white.opacity(0.78) : .secondary
        }
    }

    private var smoothingLabel: String {
        if smoothing < 0.25 { return AppL10n.tr("极速跟手") }
        if smoothing < 0.85 { return AppL10n.tr("轻度平滑") }
        if smoothing <= 1.35 { return AppL10n.tr("均衡（推荐）") }
        return AppL10n.tr("超稳抗抖")
    }
}

// MARK: - Isolated High-Frequency Radar + 4-Direction Single-Finger Swipe Pad

struct AirMouseRadarCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var telemetry: AirMouseTelemetry
    let trackingMode: AirMouseTrackingMode
    let horizontalFOV: Double
    let relativeSensitivity: Double
    let status: AirMouseTrackingStatus
    let laserColor: Color
    let borderColor: Color
    let footerIcon: String
    let footerHint: String
    let footerColor: Color
    let gestureFeedback: String?
    let swipeMapping: RadarSwipeMapping
    let deviceType: HostDeviceType

    let onRecenter: () -> Void
    let onTouchDown: () -> Void
    let onClick: (MouseButtons) -> Void
    let onSwipeDirection: (RadarSwipeDirection) -> Void

    @State private var flashedDirection: RadarSwipeDirection?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let dotX = max(14, min(w - 14, telemetry.previewPoint.x * w))
            let dotY = max(14, min(h - 14, telemetry.previewPoint.y * h))

            let isDark = (colorScheme == .dark)
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isDark
                                ? [
                                    Color(red: 0.08, green: 0.11, blue: 0.16),
                                    Color(red: 0.05, green: 0.07, blue: 0.11)
                                ]
                                : [
                                    Color(uiColor: .secondarySystemGroupedBackground),
                                    Color(uiColor: .tertiarySystemGroupedBackground)
                                ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: status == .recenteredFlash ? 2 : 1)
                    )

                Canvas { context, size in
                    let gridColor = isDark ? Color.white.opacity(0.08) : Color.blue.opacity(0.11)
                    for step in 1..<4 {
                        let x = size.width * CGFloat(step) / 4.0
                        let y = size.height * CGFloat(step) / 4.0
                        var vPath = Path()
                        vPath.move(to: CGPoint(x: x, y: 10))
                        vPath.addLine(to: CGPoint(x: x, y: size.height - 10))
                        context.stroke(vPath, with: .color(gridColor), lineWidth: step == 2 ? 1.0 : 0.6)

                        var hPath = Path()
                        hPath.move(to: CGPoint(x: 10, y: y))
                        hPath.addLine(to: CGPoint(x: size.width - 10, y: y))
                        context.stroke(hPath, with: .color(gridColor), lineWidth: step == 2 ? 1.0 : 0.6)
                    }

                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let ringRect = CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)
                    context.stroke(
                        Path(ellipseIn: ringRect),
                        with: .color(isDark ? .white.opacity(0.18) : Color.blue.opacity(0.24)),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)

                // Subtle cardinal swipe hints around the radar edges (flash bright on swipe trigger)
                cardinalEdgeHint(.up)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 34)
                cardinalEdgeHint(.down)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 40)
                cardinalEdgeHint(.left)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.leading, 12)
                cardinalEdgeHint(.right)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)

                ZStack {
                    Circle()
                        .fill(laserColor.opacity(0.24))
                        .frame(width: 34, height: 34)
                    Circle()
                        .strokeBorder(laserColor.opacity(0.75), lineWidth: 1.5)
                        .frame(width: 20, height: 20)
                    Circle()
                        .fill(laserColor)
                        .frame(width: 8, height: 8)
                        .shadow(color: laserColor.opacity(0.9), radius: 6)
                }
                .position(x: dotX, y: dotY)
                .animation(.interactiveSpring(response: 0.08, dampingFraction: 0.86), value: telemetry.previewPoint)
                .allowsHitTesting(false)

                RadarTouchSurface(onTouchDown: onTouchDown) { action in
                    switch action {
                    case .leftClick: onClick(.left)
                    case .rightClick: onClick(.right)
                    case .swipe(let direction):
                        flashDirection(direction)
                        onSwipeDirection(direction)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack {
                    HStack(alignment: .center) {
                        HStack(spacing: 8) {
                            Label(
                                trackingMode == .absoluteRaycast
                                    ? AppL10n.tr("指哪打哪 · FOV ±%@°", "\(Int((horizontalFOV * 0.5).rounded()))")
                                    : String(format: AppL10n.tr("相对空鼠 · %.1fx"), relativeSensitivity),
                                systemImage: trackingMode == .absoluteRaycast ? "scope" : "arrow.up.and.down.and.arrow.left.and.right"
                            )
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isDark ? .white.opacity(0.84) : .primary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.primary.opacity(0.07)))

                        Spacer()

                        Text(String(format: "Y %+.0f°  P %+.0f°", telemetry.yawDegrees, telemetry.pitchDegrees))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(isDark ? .white.opacity(0.62) : .secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .allowsHitTesting(false)

                    if let gestureFeedback {
                        Text(gestureFeedback)
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(Color.cyan.opacity(0.32))
                                    .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.75), lineWidth: 0.9))
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                            .allowsHitTesting(false)
                    }

                    Spacer()

                    HStack(alignment: .center) {
                        HStack(spacing: 5) {
                            Image(systemName: footerIcon)
                                .font(.caption2.weight(.semibold))
                            Text(footerHint)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(footerColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(footerColor.opacity(0.16)))
                        .allowsHitTesting(false)

                        Spacer()

                        Button(action: onRecenter) {
                            Label("回中校准", systemImage: "scope")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(Color.cyan.opacity(0.28))
                                        .overlay(Capsule().strokeBorder(Color.cyan.opacity(0.65), lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }
            .animation(.easeInOut(duration: 0.16), value: gestureFeedback)
            .animation(.easeOut(duration: 0.18), value: flashedDirection)
        }
    }

    @ViewBuilder
    private func cardinalEdgeHint(_ direction: RadarSwipeDirection) -> some View {
        let action = swipeMapping[direction]
        if action != .none {
            let isFlashed = (flashedDirection == direction)
            HStack(spacing: 3) {
                Image(systemName: direction.arrowSymbol)
                    .font(.system(size: 9, weight: .bold))
                Text(action.title(for: deviceType))
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isFlashed ? Color.cyan : (colorScheme == .dark ? Color.white.opacity(0.32) : Color.secondary.opacity(0.68)))
            .scaleEffect(isFlashed ? 1.15 : 1.0)
            .allowsHitTesting(false)
        }
    }

    private func flashDirection(_ direction: RadarSwipeDirection) {
        flashedDirection = direction
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 320_000_000)
            if flashedDirection == direction {
                flashedDirection = nil
            }
        }
    }
}

private struct RadarTouchSurface: UIViewRepresentable {
    let onTouchDown: () -> Void
    let onAction: (RadarTouchAction) -> Void

    func makeUIView(context: Context) -> RadarTouchView {
        let view = RadarTouchView()
        view.onTouchDown = onTouchDown
        view.onAction = onAction
        return view
    }

    func updateUIView(_ view: RadarTouchView, context: Context) {
        view.onTouchDown = onTouchDown
        view.onAction = onAction
    }
}

private final class RadarTouchView: UIView {
    var onTouchDown: (() -> Void)?
    var onAction: ((RadarTouchAction) -> Void)?
    private var gesture = RadarTouchGestureState()
    private var touchIDs: [UITouch: Int] = [:]
    private var nextTouchID = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        // Claim single-finger drags before a containing landscape ScrollView can cancel them.
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if touchIDs.isEmpty, !touches.isEmpty {
            onTouchDown?()
        }
        for touch in touches {
            nextTouchID &+= 1
            touchIDs[touch] = nextTouchID
            gesture.begin(id: nextTouchID, at: touch.location(in: self), timestamp: touch.timestamp)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let id = touchIDs[touch] else { continue }
            if let action = gesture.move(id: id, to: touch.location(in: self)) {
                onAction?(action)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let id = touchIDs.removeValue(forKey: touch) else { continue }
            if let action = gesture.end(id: id, at: touch.location(in: self), timestamp: touch.timestamp) {
                onAction?(action)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        gesture.cancel()
        for touch in touches {
            guard let id = touchIDs.removeValue(forKey: touch) else { continue }
            _ = gesture.end(id: id, at: touch.location(in: self), timestamp: touch.timestamp)
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            gesture.reset()
            touchIDs.removeAll()
        }
    }
}

// MARK: - Combined Middle Button + Mac-Grade Precision Momentum Scroll Wheel (Multi-Touch Safe)

struct AirMouseMiddleWheelPad: View {
    let scrollSensitivity: Double
    let naturalScrolling: Bool
    let highResolutionScroll: Bool
    var compact: Bool = false
    var fillsWidth: Bool = false
    let isMiddleActive: Bool
    let onMiddlePressChange: (Bool) -> Void
    let onMiddleClick: () -> Void
    let onContinuousScroll: (Double) -> Void
    let onScrollEnd: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isScrolling = false
    @State private var isHoldingMiddle = false
    @State private var resetToken = 0

    private var isHighlighted: Bool {
        isMiddleActive || isHoldingMiddle
    }

    var body: some View {
        let radius: CGFloat = compact ? 14 : 18
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    isHighlighted
                        ? Color.accentColor
                        : (isScrolling ? Color.accentColor.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            (isHighlighted || isScrolling) ? Color.accentColor : Color(uiColor: .separator).opacity(0.30),
                            lineWidth: (isHighlighted || isScrolling) ? 1.5 : 0.85
                        )
                )
                .shadow(color: Color.black.opacity(isHighlighted ? 0 : 0.055), radius: 2.5, x: 0, y: 1.2)

            if compact {
                VStack(spacing: 3) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(isHighlighted ? Color.white.opacity(0.8) : Color.secondary.opacity(0.75))
                    Text("中键")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isHighlighted ? .white : .primary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(isHighlighted ? Color.white.opacity(0.8) : Color.secondary.opacity(0.75))
                }
                .allowsHitTesting(false)
            } else {
                VStack(spacing: 5) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isHighlighted ? Color.white.opacity(0.8) : Color.secondary.opacity(0.75))

                    VStack(spacing: 4) {
                        ForEach(0..<4, id: \.self) { index in
                            Capsule()
                                .fill(
                                    isHighlighted
                                        ? Color.white.opacity(index == 1 || index == 2 ? 0.95 : 0.55)
                                        : (isScrolling
                                            ? Color.accentColor.opacity(index == 1 || index == 2 ? 0.9 : 0.55)
                                            : Color.secondary.opacity(index == 1 || index == 2 ? 0.55 : 0.25))
                                )
                                .frame(width: (index == 1 || index == 2) ? 26 : 18, height: 2.5)
                        }
                    }

                    Text("中键")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isHighlighted ? .white : .primary)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isHighlighted ? Color.white.opacity(0.8) : Color.secondary.opacity(0.75))
                }
                .allowsHitTesting(false)
            }

            AirMouseWheelTouchOverlay(
                scrollSensitivity: scrollSensitivity,
                naturalScrolling: naturalScrolling,
                highResolutionScroll: highResolutionScroll,
                resetToken: resetToken,
                onScrollingStateChange: { scrolling in
                    isScrolling = scrolling
                },
                onMiddlePressChange: { pressed in
                    isHoldingMiddle = pressed
                    onMiddlePressChange(pressed)
                },
                onMiddleClick: onMiddleClick,
                onContinuousScroll: onContinuousScroll,
                onScrollEnd: onScrollEnd
            )
        }
        .frame(maxWidth: fillsWidth ? .infinity : nil)
        .frame(width: fillsWidth ? nil : (compact ? 68 : 78))
        .frame(maxHeight: .infinity)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                resetToken &+= 1
            }
        }
    }
}

private struct AirMouseWheelTouchOverlay: UIViewRepresentable {
    let scrollSensitivity: Double
    let naturalScrolling: Bool
    let highResolutionScroll: Bool
    let resetToken: Int
    let onScrollingStateChange: (Bool) -> Void
    let onMiddlePressChange: (Bool) -> Void
    let onMiddleClick: () -> Void
    let onContinuousScroll: (Double) -> Void
    let onScrollEnd: () -> Void

    func makeUIView(context: Context) -> AirMouseWheelTouchView {
        let view = AirMouseWheelTouchView()
        sync(view)
        return view
    }

    func updateUIView(_ uiView: AirMouseWheelTouchView, context: Context) {
        let shouldReset = (uiView.lastResetToken != resetToken)
        uiView.lastResetToken = resetToken
        sync(uiView)
        if shouldReset {
            uiView.cancelActiveInteraction()
        }
    }

    private func sync(_ view: AirMouseWheelTouchView) {
        view.scrollSensitivity = scrollSensitivity
        view.naturalScrolling = naturalScrolling
        view.highResolutionScroll = highResolutionScroll
        view.onScrollingStateChange = onScrollingStateChange
        view.onMiddlePressChange = onMiddlePressChange
        view.onMiddleClick = onMiddleClick
        view.onContinuousScroll = onContinuousScroll
        view.onScrollEnd = onScrollEnd
    }
}

private final class AirMouseWheelTouchView: UIView {
    var scrollSensitivity: Double = 1.0
    var naturalScrolling: Bool = true
    var highResolutionScroll: Bool = false
    var lastResetToken: Int = 0

    var onScrollingStateChange: ((Bool) -> Void)?
    var onMiddlePressChange: ((Bool) -> Void)?
    var onMiddleClick: (() -> Void)?
    var onContinuousScroll: ((Double) -> Void)?
    var onScrollEnd: (() -> Void)?

    private enum Mode {
        case idle
        case pending
        case scrolling
        case middleHeld
    }

    private var trackedTouch: UITouch?
    private var startPoint: CGPoint = .zero
    private var lastY: CGFloat = 0
    private var mode: Mode = .idle
    private var holdWorkItem: DispatchWorkItem?

    private static let scrollEngageThresholdPt: CGFloat = 5.0
    private static let middleHoldDelaySeconds: TimeInterval = 0.22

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

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            cancelActiveInteraction()
        }
    }

    func cancelActiveInteraction() {
        holdWorkItem?.cancel()
        holdWorkItem = nil
        switch mode {
        case .scrolling:
            onScrollingStateChange?(false)
            onScrollEnd?()
        case .middleHeld:
            onMiddlePressChange?(false)
        case .idle, .pending:
            break
        }
        mode = .idle
        trackedTouch = nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard trackedTouch == nil, let touch = touches.first else { return }
        trackedTouch = touch
        let loc = touch.location(in: self)
        startPoint = loc
        lastY = loc.y
        mode = .pending

        holdWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.mode == .pending, self.trackedTouch != nil else { return }
            self.mode = .middleHeld
            self.onMiddlePressChange?(true)
        }
        holdWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.middleHoldDelaySeconds, execute: work)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        let loc = touch.location(in: self)

        if mode == .pending {
            if abs(loc.y - startPoint.y) >= Self.scrollEngageThresholdPt {
                holdWorkItem?.cancel()
                holdWorkItem = nil
                mode = .scrolling
                onScrollingStateChange?(true)
                lastY = startPoint.y
            } else {
                return
            }
        }

        guard mode == .scrolling else { return }
        let deltaY = loc.y - lastY
        lastY = loc.y
        guard deltaY != 0 else { return }

        let scale = (highResolutionScroll ? 0.65 : (1.0 / 6.0)) * max(scrollSensitivity, 0.1)
        let vertical = (naturalScrolling ? -Double(deltaY) : Double(deltaY)) * scale
        onContinuousScroll?(vertical)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        finishTouch(cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        finishTouch(cancelled: true)
    }

    private func finishTouch(cancelled: Bool) {
        holdWorkItem?.cancel()
        holdWorkItem = nil
        let previousMode = mode
        mode = .idle
        trackedTouch = nil

        switch previousMode {
        case .pending:
            if !cancelled {
                onMiddleClick?()
            }
        case .scrolling:
            onScrollingStateChange?(false)
            onScrollEnd?()
        case .middleHeld:
            onMiddlePressChange?(false)
        case .idle:
            break
        }
    }
}

// MARK: - Pure Physical Multi-Touch Mouse Button (Direct Down / Up, Zero Swipe Gestures)

struct AirMousePhysicalButton: View {
    let title: String
    var icon: String? = nil
    let isActive: Bool
    var compact: Bool = false
    let onPressChange: (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isTouching = false

    private var highlighted: Bool {
        isActive || isTouching
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: icon != nil ? 18 : 14, style: .continuous)
                .fill(highlighted ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: icon != nil ? 18 : 14, style: .continuous)
                        .strokeBorder(
                            highlighted ? Color.accentColor : Color(uiColor: .separator).opacity(0.30),
                            lineWidth: highlighted ? 1.5 : 0.85
                        )
                )
                .shadow(color: Color.black.opacity(highlighted ? 0 : 0.055), radius: 2.5, x: 0, y: 1.2)

            VStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 18 : 22, weight: .semibold))
                        .foregroundStyle(highlighted ? Color.white : Color.secondary)
                }
                Text(title)
                    .font(icon != nil ? .headline.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(highlighted ? .white : .primary)
            }
            .allowsHitTesting(false)

            RawPhysicalKeyTouchOverlay { pressed in
                guard pressed != isTouching else { return }
                isTouching = pressed
                onPressChange(pressed)
            }
        }
        .frame(maxWidth: compact ? 80 : .infinity, maxHeight: .infinity)
        .scaleEffect(highlighted ? 0.97 : 1.0)
        .animation(.easeOut(duration: 0.09), value: highlighted)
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

// MARK: - Compact Holdable Clutch / Hold-to-Aim Chip (Multi-Touch Safe)

struct AirMouseHoldChip: View {
    let title: String
    let icon: String
    let height: CGFloat
    let isActive: Bool
    let accentColor: Color
    let onChange: (Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var isTouching = false

    var body: some View {
        let highlighted = isActive || isTouching
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(highlighted ? accentColor : Color(uiColor: .secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            highlighted ? accentColor : Color(uiColor: .separator).opacity(0.28),
                            lineWidth: 1
                        )
                )

            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .foregroundStyle(highlighted ? .white : .primary)
            .allowsHitTesting(false)

            RawPhysicalKeyTouchOverlay { pressed in
                guard pressed != isTouching else { return }
                isTouching = pressed
                onChange(pressed)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && isTouching {
                isTouching = false
                onChange(false)
            }
        }
        .onDisappear {
            if isTouching {
                isTouching = false
                onChange(false)
            }
        }
    }
}
