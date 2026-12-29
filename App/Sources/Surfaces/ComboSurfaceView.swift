import BLEHIDOpenCore
import SwiftUI
import UIKit

/// Unified Keyboard & Trackpad surface ("键鼠一体", Layer 0).
///
/// Normally displays a full-screen multi-touch Trackpad (with Three-Finger Drag, Double-Tap Drag,
/// Drag Lock, 2-finger scroll/right-click, and Left/Middle/Right buttons) plus a floating
/// Keyboard button at the bottom-right of the canvas. Tapping the floating button pops up the
/// complete full-function Bluetooth keyboard overlay, which can be actively collapsed anytime.
struct ComboSurfaceView: View {
    var onTriggerCustomModule: (ComboCustomModule) -> Void = { _ in }

    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.scrollSensitivity) private var scrollSensitivity = AppSettingsDefault.scrollSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.threeFingerDragEnabled) private var threeFingerDragEnabled = AppSettingsDefault.threeFingerDragEnabled
    @AppStorage(AppSettingsKey.fourFingerGesturesEnabled) private var fourFingerGesturesEnabled = AppSettingsDefault.fourFingerGesturesEnabled
    @AppStorage(AppSettingsKey.pinchToZoomEnabled) private var pinchToZoomEnabled = AppSettingsDefault.pinchToZoomEnabled
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform
    @AppStorage(AppSettingsKey.keyboardInputStyle) private var keyboardInputStyleRaw = AppSettingsDefault.keyboardInputStyle

    @StateObject private var blueprintStore = SurfaceBlueprintStore()
    @State private var isThreeFingerDragging = false
    @State private var isKeyboardPresented = false
    @State private var isCustomizingShortcuts = false
    @State private var activePickerTarget: BlueprintPickerTarget?
    @State private var trackpadResetToken = 0
    @State private var shortcutFeedback: String?
    @State private var feedbackTask: Task<Void, Never>?

    private var deviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var isDragLockedActive: Bool {
        controller.isDragLocked
    }

    private var isDraggingVisually: Bool {
        isDragLockedActive || isThreeFingerDragging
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

    private func routeSetMouseButton(_ button: MouseButtons, pressed: Bool) {
        controller.setMouseButton(button, pressed: pressed)
    }

    private func routeClickMouse(_ button: MouseButtons) {
        controller.clickMouse(button)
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
                            blueprintStore.copyButtons(from: .airMouse, to: .combo, deviceType: deviceType)
                            showShortcutFeedback(AppL10n.tr("已同步「飞行键鼠」自定义按键"))
                        },
                        onResetDefaults: {
                            blueprintStore.resetToDefault(for: .combo, deviceType: deviceType)
                        },
                        onDone: {
                            exitShortcutCustomization()
                        }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    let bp = currentBlueprint
                    let spacing: CGFloat = isLandscape ? 6 : 6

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
                FullKeyboardOverlayView(isPresented: $isKeyboardPresented)
                    .zIndex(5)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: isKeyboardPresented)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: isCustomizingShortcuts)
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewComboKeyboard") {
                isKeyboardPresented = true
            }
            #endif
        }
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
            isKeyboardPresented = false
            isCustomizingShortcuts = false
            activePickerTarget = nil
            controller.cancelTaskSwitcher()
            controller.releaseAllInputs()
            resetTrackpadDragState(releaseMouseButton: true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                isCustomizingShortcuts = false
                activePickerTarget = nil
                controller.cancelTaskSwitcher()
                resetTrackpadDragState(releaseMouseButton: true)
            }
        }
        .onChange(of: isKeyboardPresented) { _, presented in
            if presented {
                isCustomizingShortcuts = false
                activePickerTarget = nil
                controller.cancelTaskSwitcher()
                resetTrackpadDragState(releaseMouseButton: true)
            }
        }
        .onChange(of: threeFingerDragEnabled) { _, enabled in
            if !enabled {
                resetTrackpadDragState(releaseMouseButton: true)
            }
        }
        .onChange(of: controller.pressedMouseButtons) { _, buttons in
            if isThreeFingerDragging && !buttons.contains(.left) {
                resetTrackpadDragState(releaseMouseButton: false)
            }
        }
        .sheet(item: $activePickerTarget) { target in
            BlueprintCandidatePickerSheet(target: target, deviceType: deviceType) { item in
                applyCandidate(item, to: target)
            }
        }
    }

    @ViewBuilder
    private func portraitBlueprintBody(bp: SurfaceBlueprintLayout, size: CGSize, spacing: CGFloat) -> some View {
        let totalRows = bp.totalRows
        let unitRow = max(20, (size.height - spacing * CGFloat(totalRows - 1)) / CGFloat(totalRows))
        let rowStride = unitRow + spacing
        let canvasHeight = unitRow * CGFloat(bp.canvasRows) + spacing * CGFloat(max(0, bp.canvasRows - 1))
        let mouseHeight = unitRow * CGFloat(bp.mouseRows) + spacing * CGFloat(max(0, bp.mouseRows - 1))
        let customHeight = unitRow * CGFloat(bp.customRows) + spacing * CGFloat(max(0, bp.customRows - 1))

        VStack(spacing: spacing) {
            ZStack {
                trackpadCanvas
                    .allowsHitTesting(!isCustomizingShortcuts)
                    .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                if isCustomizingShortcuts {
                    BlueprintHeightResizeOverlay(
                        title: AppL10n.tr("触控板"),
                        rows: bp.canvasRows,
                        minRows: bp.kind.minCanvasRows,
                        maxRows: bp.totalRows - bp.kind.minCustomRows - bp.kind.minMouseRows,
                        rowStride: rowStride,
                        accentColor: .accentColor
                    ) { nextRows in
                        blueprintStore.updateLayout(for: .combo, deviceType: deviceType) { layout in
                            _ = layout.setCanvasRows(nextRows)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: canvasHeight)

            ZStack {
                mouseButtonsBar(height: mouseHeight)
                    .allowsHitTesting(!isCustomizingShortcuts)
                    .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                if isCustomizingShortcuts {
                    BlueprintHeightResizeOverlay(
                        title: AppL10n.tr("鼠标按键"),
                        rows: bp.mouseRows,
                        minRows: bp.kind.minMouseRows,
                        maxRows: bp.kind.maxMouseRows,
                        rowStride: rowStride,
                        accentColor: .indigo
                    ) { nextRows in
                        blueprintStore.updateLayout(for: .combo, deviceType: deviceType) { layout in
                            _ = layout.setMouseRows(nextRows)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: mouseHeight)

            customBlueprintGrid(spacing: spacing)
                .frame(maxWidth: .infinity)
                .frame(height: customHeight)
        }
    }

    @ViewBuilder
    private func landscapeBlueprintBody(bp: SurfaceBlueprintLayout, size: CGSize, spacing: CGFloat) -> some View {
        let leftRows = max(2, bp.canvasRows + bp.mouseRows)
        let leftUnit = max(20, (size.height - spacing * CGFloat(leftRows - 1)) / CGFloat(leftRows))
        let leftStride = leftUnit + spacing
        let canvasHeight = leftUnit * CGFloat(bp.canvasRows) + spacing * CGFloat(max(0, bp.canvasRows - 1))
        let mouseHeight = max(44, size.height - canvasHeight - spacing)

        HStack(spacing: 10) {
            VStack(spacing: spacing) {
                ZStack {
                    trackpadCanvas
                        .allowsHitTesting(!isCustomizingShortcuts)
                        .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                    if isCustomizingShortcuts {
                        BlueprintHeightResizeOverlay(
                            title: AppL10n.tr("触控板"),
                            rows: bp.canvasRows,
                            minRows: bp.kind.minCanvasRows,
                            maxRows: bp.totalRows - bp.kind.minCustomRows - bp.kind.minMouseRows,
                            rowStride: leftStride,
                            accentColor: .accentColor
                        ) { nextRows in
                            blueprintStore.updateLayout(for: .combo, deviceType: deviceType) { layout in
                                _ = layout.setCanvasRows(nextRows)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: canvasHeight)

                ZStack {
                    mouseButtonsBar(height: mouseHeight)
                        .allowsHitTesting(!isCustomizingShortcuts)
                        .opacity(isCustomizingShortcuts ? 0.55 : 1.0)
                    if isCustomizingShortcuts {
                        BlueprintHeightResizeOverlay(
                            title: AppL10n.tr("鼠标按键"),
                            rows: bp.mouseRows,
                            minRows: bp.kind.minMouseRows,
                            maxRows: bp.kind.maxMouseRows,
                            rowStride: leftStride,
                            accentColor: .indigo
                        ) { nextRows in
                            blueprintStore.updateLayout(for: .combo, deviceType: deviceType) { layout in
                                _ = layout.setMouseRows(nextRows)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: mouseHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            customBlueprintGrid(spacing: 5)
                .frame(width: min(390, size.width * 0.48))
                .frame(maxHeight: .infinity)
        }
    }

    private func customBlueprintGrid(spacing: CGFloat) -> some View {
        SurfaceBlueprintCustomGridView(
            controller: controller,
            store: blueprintStore,
            kind: .combo,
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
                            isKeyboardPresented = true
                        }
                    },
                    onCustomModule: onTriggerCustomModule
                ) {
                    showShortcutFeedback(feedback)
                }
            }
        )
    }

    private func resetTrackpadDragState(releaseMouseButton: Bool) {
        trackpadResetToken &+= 1
        if isThreeFingerDragging {
            isThreeFingerDragging = false
            if releaseMouseButton && !isDragLockedActive {
                routeSetMouseButton(.left, pressed: false)
            }
        }
    }

    private var trackpadCanvas: some View {
        let isHighlighted = isDraggingVisually || controller.isTaskSwitcherActive
        return ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(uiColor: .secondarySystemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(
                            isHighlighted
                                ? Color.accentColor
                                : Color(uiColor: .separator).opacity(0.45),
                            lineWidth: isHighlighted ? 2 : 1
                        )
                )

            VStack(spacing: 8) {
                Image(systemName: controller.isTaskSwitcherActive ? "square.stack.fill" : (isDraggingVisually ? "hand.draw.fill" : "hand.point.up.left"))
                    .font(.system(size: 34, weight: .ultraLight))
                    .foregroundStyle(isHighlighted ? Color.accentColor : Color.secondary.opacity(0.45))

                Text(trackpadHintText)
                    .font(.caption)
                    .foregroundStyle(isHighlighted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.secondary.opacity(0.8)))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Text(
                    controller.isTaskSwitcherActive
                        ? AppL10n.tr("← 左滑上一个 · 右滑下一个 →")
                        : String(format: AppL10n.tr("灵敏度 %.1fx"), cursorSensitivity)
                )
                .font(.caption2.monospacedDigit())
                .foregroundStyle(controller.isTaskSwitcherActive ? AnyShapeStyle(Color.accentColor.opacity(0.85)) : AnyShapeStyle(.tertiary))
            }
            .allowsHitTesting(false)

            DirectTrackpadSurface(
                moveSensitivity: cursorSensitivity,
                scrollSensitivity: scrollSensitivity,
                naturalScrolling: naturalScrolling,
                highResolutionScroll: deviceType.usesHighResolutionScroll,
                threeFingerDragEnabled: threeFingerDragEnabled,
                fourFingerGesturesEnabled: fourFingerGesturesEnabled,
                pinchToZoomEnabled: pinchToZoomEnabled && deviceType.supportsPinchZoom,
                isTaskSwitcherMode: controller.isTaskSwitcherActive,
                resetToken: trackpadResetToken,
                onMove: { dx, dy in
                    controller.movePointer(dx: dx, dy: dy)
                },
                onScroll: { horizontal, vertical in
                    controller.scrollContinuous(horizontal: horizontal, vertical: vertical)
                },
                onLeftClick: {
                    HapticFeedback.light()
                    if controller.isTaskSwitcherActive {
                        controller.confirmTaskSwitcher()
                        showShortcutFeedback(AppL10n.tr("✓ 已进入选中应用"))
                    } else {
                        routeClickMouse(.left)
                    }
                },
                onRightClick: {
                    HapticFeedback.light()
                    routeClickMouse(.right)
                },
                onTapDragChange: { dragging in
                    HapticFeedback.light()
                    routeSetMouseButton(.left, pressed: dragging)
                },
                onThreeFingerDragChange: { dragging in
                    isThreeFingerDragging = dragging
                    if dragging {
                        HapticFeedback.light()
                        routeSetMouseButton(.left, pressed: true)
                    } else if !isDragLockedActive {
                        routeSetMouseButton(.left, pressed: false)
                    }
                },
                onMultiFingerSwipe: { direction in
                    handleMacSwipeGesture(direction)
                },
                onPinchZoom: { step in
                    handlePinchZoom(step)
                },
                onTaskSwitcherStep: { steps in
                    let backward = steps < 0
                    for _ in 0..<abs(steps) {
                        HapticFeedback.selection()
                        controller.triggerOrStepTaskSwitcher(backward: backward)
                    }
                    showShortcutFeedback(backward ? AppL10n.tr("← 上一个应用") : AppL10n.tr("→ 下一个应用"))
                },
                onGestureEnd: {
                    controller.resetPointerAccumulators()
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            // Interactive Task Switcher confirmation bar while Command+Tab overlay is open
            if !isKeyboardPresented && controller.isTaskSwitcherActive {
                VStack {
                    Spacer()
                    taskSwitcherControlBar
                }
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Ephemeral shortcut toast (top-left when task switcher bar is active, bottom-left otherwise)
            if !isKeyboardPresented, let shortcutFeedback {
                VStack {
                    if !controller.isTaskSwitcherActive {
                        Spacer()
                    }
                    HStack {
                        Text(shortcutFeedback)
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(.ultraThinMaterial)
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.8)
                                    )
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))

                        Spacer()
                    }
                    if controller.isTaskSwitcherActive {
                        Spacer()
                    }
                }
                .padding(14)
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.16), value: shortcutFeedback)
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.86), value: controller.isTaskSwitcherActive)
    }

    private var taskSwitcherControlBar: some View {
        let switcherPrefix = deviceType.usesAppleModifiers ? "⌘" : "Alt+"
        return HStack(spacing: 8) {
            Button {
                HapticFeedback.light()
                controller.triggerOrStepTaskSwitcher(backward: true)
                showShortcutFeedback(AppL10n.tr("%@⇧Tab · 上一个", "\(switcherPrefix)"))
            } label: {
                Label("上一个", systemImage: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                HapticFeedback.light()
                controller.triggerOrStepTaskSwitcher(backward: false)
                showShortcutFeedback(AppL10n.tr("%@Tab · 下一个", "\(switcherPrefix)"))
            } label: {
                Label("下一个", systemImage: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                HapticFeedback.medium()
                controller.confirmTaskSwitcher()
                showShortcutFeedback(AppL10n.tr("✓ 已进入选中应用"))
            } label: {
                Label("进入", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .controlSize(.small)

            Button {
                HapticFeedback.light()
                controller.cancelTaskSwitcher()
                showShortcutFeedback(AppL10n.tr("⎋ 已取消"))
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("取消多任务切换")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                )
        )
    }

    private func handleMacSwipeGesture(_ direction: MacTrackpadSwipeDirection) {
        HapticFeedback.medium()
        switch deviceType {
        case .macOS:
            switch direction {
            case .up:
                controller.pressShortcut(.upArrow, modifiers: .leftControl)
                showShortcutFeedback(AppL10n.tr("⌃↑ · 调度中心"))
            case .down:
                controller.pressShortcut(.downArrow, modifiers: .leftControl)
                showShortcutFeedback(AppL10n.tr("⌃↓ · 应用窗口"))
            case .left, .right:
                let goNextSpace = (direction == .left) == naturalScrolling
                let arrowKey: HIDKeyCode = goNextSpace ? .rightArrow : .leftArrow
                controller.pressShortcut(arrowKey, modifiers: .leftControl)
                showShortcutFeedback(goNextSpace ? AppL10n.tr("⌃→ · 下一桌面") : AppL10n.tr("⌃← · 上一桌面"))
            }

        case .iPadOS:
            switch direction {
            case .up:
                controller.triggerOrStepTaskSwitcher()
                showShortcutFeedback(AppL10n.tr("⌘Tab · 多任务列表"))
            case .down:
                if controller.isTaskSwitcherActive {
                    controller.cancelTaskSwitcher()
                    showShortcutFeedback(AppL10n.tr("⎋ 已取消多任务"))
                } else {
                    controller.pressShortcut(.h, modifiers: .leftGUI)
                    showShortcutFeedback(AppL10n.tr("⌘H · 回到主屏"))
                }
            case .left, .right:
                if controller.isTaskSwitcherActive {
                    let goNext = (direction == .left) == naturalScrolling
                    controller.triggerOrStepTaskSwitcher(backward: !goNext)
                    showShortcutFeedback(goNext ? AppL10n.tr("⌘Tab · 下一个任务") : AppL10n.tr("⌘⇧Tab · 上一个任务"))
                } else {
                    let goForward = (direction == .left) == naturalScrolling
                    let key: HIDKeyCode = goForward ? .rightBracket : .leftBracket
                    controller.pressShortcut(key, modifiers: .leftGUI)
                    showShortcutFeedback(goForward ? AppL10n.tr("⌘] · 前进") : AppL10n.tr("⌘[ · 后退"))
                }
            }

        case .windows:
            switch direction {
            case .up:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                showShortcutFeedback(AppL10n.tr("Win+Tab · 任务视图"))
            case .down:
                controller.pressShortcut(.d, modifiers: .leftGUI)
                showShortcutFeedback(AppL10n.tr("Win+D · 显示桌面"))
            case .left, .right:
                let goNextDesktop = (direction == .left) == naturalScrolling
                let arrowKey: HIDKeyCode = goNextDesktop ? .rightArrow : .leftArrow
                controller.pressShortcut(arrowKey, modifiers: [.leftControl, .leftGUI])
                showShortcutFeedback(goNextDesktop ? AppL10n.tr("Ctrl+Win+→ · 下一桌面") : AppL10n.tr("Ctrl+Win+← · 上一桌面"))
            }

        case .androidTablet:
            switch AndroidTabletSwipeAction.action(for: direction, naturalScrolling: naturalScrolling) {
            case .home:
                controller.tapConsumer(.acHome)
                showShortcutFeedback(AppL10n.tr("⌂ · 返回主页"))
            case .back:
                controller.tapConsumer(.acBack)
                showShortcutFeedback(AppL10n.tr("← · 返回"))
            case .recentApps:
                controller.pressShortcut(.tab, modifiers: .leftGUI)
                showShortcutFeedback(AppL10n.tr("❖Tab · 多任务"))
            }

        case .androidTV:
            switch direction {
            case .up:
                controller.tapConsumer(.acHome)
                showShortcutFeedback(AppL10n.tr("⌂ · 返回主页"))
            case .down:
                controller.tapConsumer(.acBack)
                showShortcutFeedback(AppL10n.tr("← · 返回"))
            case .left, .right:
                let goRight = (direction == .left) == naturalScrolling
                controller.pressKey(goRight ? .rightArrow : .leftArrow)
                showShortcutFeedback(goRight ? AppL10n.tr("→ 右切换") : AppL10n.tr("← 左切换"))
            }
        }
    }

    private func handlePinchZoom(_ step: MacTrackpadZoomStep) {
        guard deviceType.supportsPinchZoom else { return }
        HapticFeedback.light()
        let modLabel = deviceType.primaryModifierLabel
        switch step {
        case .zoomIn:
            controller.pressShortcut(.equal, modifiers: deviceType.primaryModifier)
            showShortcutFeedback(AppL10n.tr("%@+ · 放大", "\(modLabel)"))
        case .zoomOut:
            controller.pressShortcut(.minus, modifiers: deviceType.primaryModifier)
            showShortcutFeedback(AppL10n.tr("%@- · 缩小", "\(modLabel)"))
        }
    }

    private var trackpadHintText: String {
        if controller.isTaskSwitcherActive {
            return AppL10n.tr("多任务选择中 · 触控板暂停光标，左右滑动选应用，轻点进入")
        }
        if isThreeFingerDragging {
            return AppL10n.tr("三指拖放中 · 移动三指拖动，松手即放（短时内可续拖）")
        }
        if isDragLockedActive {
            return AppL10n.tr("拖拽锁定中 · 移动手指拖拽，轻点触控板或左键释放")
        }
        let allowZoom = pinchToZoomEnabled && deviceType.supportsPinchZoom
        var parts = [deviceType.shortName, allowZoom ? AppL10n.tr("双指滚动/缩放") : AppL10n.tr("双指滚动")]
        if threeFingerDragEnabled {
            parts.append(AppL10n.tr("三指拖放"))
        }
        if fourFingerGesturesEnabled {
            let prefix = threeFingerDragEnabled ? AppL10n.tr("四指") : AppL10n.tr("三指")
            switch deviceType {
            case .macOS:
                parts.append(AppL10n.tr("%@切空间/调度中心", "\(prefix)"))
            case .iPadOS:
                parts.append(AppL10n.tr("%@多任务/主屏/前进后退", "\(prefix)"))
            case .windows:
                parts.append(AppL10n.tr("%@切桌面/任务视图", "\(prefix)"))
            case .androidTablet:
                parts.append(AppL10n.tr("%@主页/返回/多任务", "\(prefix)"))
            case .androidTV:
                parts.append(AppL10n.tr("%@主页/返回/左右切换", "\(prefix)"))
            }
        }
        return parts.joined(separator: " · ")
    }

    private var currentBlueprint: SurfaceBlueprintLayout {
        _ = blueprintStore.version
        return blueprintStore.layout(for: .combo, deviceType: deviceType)
    }

    private func enterShortcutCustomization() {
        controller.releaseAllInputs()
        resetTrackpadDragState(releaseMouseButton: true)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isCustomizingShortcuts = true
        }
    }

    private func exitShortcutCustomization() {
        activePickerTarget = nil
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isCustomizingShortcuts = false
        }
    }

    private func applyCandidate(_ item: ComboBarItem, to target: BlueprintPickerTarget) {
        blueprintStore.updateLayout(for: .combo, deviceType: deviceType) { bp in
            switch target {
            case .replaceButton(let id, _, _):
                _ = bp.replaceItem(of: id, with: item)
            case .fillEmptyCell(let row, let col):
                _ = bp.assign(item, atRow: row, col: col)
            }
        }
    }

    private func showShortcutFeedback(_ text: String) {
        feedbackTask?.cancel()
        shortcutFeedback = text
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            shortcutFeedback = nil
        }
    }

    private func mouseButtonsBar(height: CGFloat) -> some View {
        HStack(spacing: 10) {
            LeftMouseDragLockButton(
                isPressed: isLeftMouseActive,
                isDragLocked: isDragLockedActive,
                onPressChange: { pressed in
                    HapticFeedback.light()
                    if controller.isTaskSwitcherActive {
                        if !pressed {
                            controller.confirmTaskSwitcher()
                            showShortcutFeedback(AppL10n.tr("✓ 已切换应用"))
                        }
                    } else {
                        routeSetMouseButton(.left, pressed: pressed)
                    }
                },
                onLockDrag: {
                    HapticFeedback.medium()
                    controller.setDragLock(true)
                    showShortcutFeedback(AppL10n.tr("🔒 拖拽已锁定"))
                },
                onUnlockDrag: {
                    HapticFeedback.selection()
                    if controller.isDragLocked {
                        controller.setDragLock(false)
                    }
                    showShortcutFeedback(AppL10n.tr("🔓 已解除拖拽锁定"))
                }
            )

            HoldableMouseButton(
                title: AppL10n.tr("中键"),
                isActive: isMiddleMouseActive,
                compact: true
            ) { pressed in
                HapticFeedback.light()
                routeSetMouseButton(.middle, pressed: pressed)
            }

            HoldableMouseButton(
                title: AppL10n.tr("右键"),
                isActive: isRightMouseActive
            ) { pressed in
                HapticFeedback.light()
                routeSetMouseButton(.right, pressed: pressed)
            }
        }
        .frame(height: height)
    }
}

struct LeftMouseDragLockButton: View {
    let isPressed: Bool
    let isDragLocked: Bool
    let onPressChange: (Bool) -> Void
    let onLockDrag: () -> Void
    let onUnlockDrag: () -> Void

    private static let lockSwipeThreshold: CGFloat = -32

    @Environment(\.scenePhase) private var scenePhase
    @State private var isTouchDown = false
    @State private var startedWhileLocked = false
    @State private var lockedDuringCurrentTouch = false
    @State private var swipeProgress: CGFloat = 0

    private var isHighlighted: Bool {
        isPressed || isDragLocked || isTouchDown
    }

    var body: some View {
        VStack(spacing: 2) {
            if isDragLocked {
                Label("已锁拖拽", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                Text("轻点解锁")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            } else {
                Text("左键")
                    .font(.subheadline.weight(.semibold))
                Text(swipeProgress > 0.2 ? AppL10n.tr("← 继续左滑锁定") : AppL10n.tr("← 左滑锁拖拽"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(isHighlighted ? .white.opacity(0.85) : .secondary.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isHighlighted ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
        )
        .foregroundStyle(isHighlighted ? .white : .primary)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isDragLocked ? Color.accentColor : Color(uiColor: .separator).opacity(0.4),
                    lineWidth: isDragLocked ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isTouchDown {
                        isTouchDown = true
                        lockedDuringCurrentTouch = false
                        startedWhileLocked = isDragLocked
                        if !startedWhileLocked {
                            onPressChange(true)
                        }
                    }

                    guard !startedWhileLocked && !lockedDuringCurrentTouch else { return }
                    let dx = value.translation.width
                    swipeProgress = max(0, min(1, dx / Self.lockSwipeThreshold))
                    if dx <= Self.lockSwipeThreshold {
                        lockedDuringCurrentTouch = true
                        swipeProgress = 0
                        onLockDrag()
                    }
                }
                .onEnded { _ in
                    guard isTouchDown else { return }
                    let wasStartedLocked = startedWhileLocked
                    let didLockNow = lockedDuringCurrentTouch
                    resetTouchState()
                    if wasStartedLocked {
                        onUnlockDrag()
                    } else if !didLockNow {
                        onPressChange(false)
                    }
                }
        )
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                resetTouchState()
            }
        }
        .onDisappear {
            resetTouchState()
        }
    }

    private func resetTouchState() {
        isTouchDown = false
        startedWhileLocked = false
        lockedDuringCurrentTouch = false
        swipeProgress = 0
    }
}

struct HoldableMouseButton: View {
    let title: String
    let isActive: Bool
    var compact: Bool = false
    let onPressChange: (Bool) -> Void

    @State private var isTouchDown = false

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: compact ? 80 : .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isActive || isTouchDown ? Color.accentColor : Color(uiColor: .secondarySystemBackground))
            )
            .foregroundStyle(isActive || isTouchDown ? .white : .primary)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(uiColor: .separator).opacity(0.4), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isTouchDown else { return }
                        isTouchDown = true
                        onPressChange(true)
                    }
                    .onEnded { _ in
                        guard isTouchDown else { return }
                        isTouchDown = false
                        onPressChange(false)
                    }
            )
    }
}

private final class TrackpadTouchView: UIView {
    var onActiveTouchesChange: (([ObjectIdentifier: TrackpadTouchPoint]) -> Void)?
    private var activeTouches: Set<UITouch> = []

    /// Disable iOS's system 3-finger Undo/Redo editing HUD banner so 3-finger drag works cleanly.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration {
        .none
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            resetTouches(notify: true)
        }
    }

    func resetTouches(notify: Bool) {
        let hadTouches = !activeTouches.isEmpty
        activeTouches.removeAll()
        if notify && hadTouches {
            onActiveTouchesChange?([:])
        }
    }

    func pruneInactiveTouches() {
        let live = activeTouches.filter { isLiveTouch($0) }
        guard live.count != activeTouches.count else { return }
        activeTouches = live
        notifyLiveTouches()
    }

    private func isLiveTouch(_ touch: UITouch) -> Bool {
        touch.view === self &&
            (touch.phase == .began || touch.phase == .moved || touch.phase == .stationary)
    }

    private func notifyLiveTouches() {
        var snapshot: [ObjectIdentifier: TrackpadTouchPoint] = [:]
        snapshot.reserveCapacity(activeTouches.count)
        for touch in activeTouches {
            let pt = touch.location(in: self)
            snapshot[ObjectIdentifier(touch)] = TrackpadTouchPoint(x: Double(pt.x), y: Double(pt.y))
        }
        onActiveTouchesChange?(snapshot)
    }

    private func reconcileTouches(
        adding began: Set<UITouch> = [],
        removing ended: Set<UITouch> = [],
        event: UIEvent?
    ) {
        let sourceTouches = event?.allTouches.map { $0.union(began) } ?? activeTouches.union(began)
        activeTouches = sourceTouches.filter { touch in
            !ended.contains(touch) && isLiveTouch(touch)
        }
        notifyLiveTouches()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        reconcileTouches(adding: touches, event: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        reconcileTouches(event: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        reconcileTouches(removing: touches, event: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        reconcileTouches(removing: touches, event: event)
    }
}

struct DirectTrackpadSurface: UIViewRepresentable {
    var moveSensitivity: Double
    var scrollSensitivity: Double
    var naturalScrolling: Bool
    var highResolutionScroll: Bool = true
    var enablePointerMovement: Bool = true
    var threeFingerDragEnabled: Bool = true
    var fourFingerGesturesEnabled: Bool = true
    var pinchToZoomEnabled: Bool = true
    var isTaskSwitcherMode: Bool = false
    var resetToken: Int = 0
    var onMove: (Double, Double) -> Void = { _, _ in }
    var onScroll: (Double, Double) -> Void
    var onLeftClick: () -> Void
    var onRightClick: () -> Void
    var onTapDragChange: (Bool) -> Void = { _ in }
    var onThreeFingerDragChange: (Bool) -> Void = { _ in }
    var onMultiFingerSwipe: (MacTrackpadSwipeDirection) -> Void = { _ in }
    var onPinchZoom: (MacTrackpadZoomStep) -> Void = { _ in }
    var onTaskSwitcherStep: (Int) -> Void = { _ in }
    var onGestureEnd: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = TrackpadTouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true

        let coordinator = context.coordinator
        coordinator.touchView = view
        coordinator.lastResetToken = resetToken
        view.onActiveTouchesChange = { [weak coordinator] touchIDs in
            coordinator?.handleActiveTouchesChange(touchIDs)
        }

        let oneFingerPan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleMove(_:)))
        oneFingerPan.minimumNumberOfTouches = 1
        oneFingerPan.maximumNumberOfTouches = 1
        oneFingerPan.cancelsTouchesInView = false
        oneFingerPan.delaysTouchesEnded = false
        oneFingerPan.delegate = coordinator

        let twoFingerPan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleScroll(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.cancelsTouchesInView = false
        twoFingerPan.delaysTouchesEnded = false
        twoFingerPan.delegate = coordinator

        let twoFingerPinch = UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleTwoFingerPinch(_:)))
        twoFingerPinch.cancelsTouchesInView = false
        twoFingerPinch.delaysTouchesEnded = false
        twoFingerPinch.isEnabled = pinchToZoomEnabled
        twoFingerPinch.delegate = coordinator
        coordinator.twoFingerPinchRecognizer = twoFingerPinch

        let threeFingerPan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleThreeFingerDrag(_:)))
        threeFingerPan.minimumNumberOfTouches = 3
        threeFingerPan.maximumNumberOfTouches = 3
        threeFingerPan.cancelsTouchesInView = false
        threeFingerPan.delaysTouchesEnded = false
        threeFingerPan.isEnabled = threeFingerDragEnabled
        threeFingerPan.delegate = coordinator
        coordinator.threeFingerPanRecognizer = threeFingerPan

        let oneFingerTap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleLeftTap))
        oneFingerTap.numberOfTouchesRequired = 1
        oneFingerTap.cancelsTouchesInView = false
        oneFingerTap.delaysTouchesEnded = false
        oneFingerTap.delegate = coordinator

        let twoFingerTap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleRightTap))
        twoFingerTap.numberOfTouchesRequired = 2
        twoFingerTap.cancelsTouchesInView = false
        twoFingerTap.delaysTouchesEnded = false
        twoFingerTap.delegate = coordinator
        twoFingerTap.require(toFail: twoFingerPinch)
        twoFingerTap.require(toFail: twoFingerPan)

        view.addGestureRecognizer(oneFingerPan)
        view.addGestureRecognizer(twoFingerPan)
        view.addGestureRecognizer(twoFingerPinch)
        view.addGestureRecognizer(threeFingerPan)
        view.addGestureRecognizer(oneFingerTap)
        view.addGestureRecognizer(twoFingerTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let coordinator = context.coordinator
        coordinator.moveSensitivity = moveSensitivity
        coordinator.scrollSensitivity = scrollSensitivity
        coordinator.naturalScrolling = naturalScrolling
        coordinator.highResolutionScroll = highResolutionScroll
        coordinator.enablePointerMovement = enablePointerMovement
        coordinator.fourFingerGesturesEnabled = fourFingerGesturesEnabled
        coordinator.pinchToZoomEnabled = pinchToZoomEnabled
        coordinator.setTaskSwitcherMode(isTaskSwitcherMode)
        coordinator.onMove = onMove
        coordinator.onScroll = onScroll
        coordinator.onLeftClick = onLeftClick
        coordinator.onRightClick = onRightClick
        coordinator.onTapDragChange = onTapDragChange
        coordinator.onThreeFingerDragChange = onThreeFingerDragChange
        coordinator.onMultiFingerSwipe = onMultiFingerSwipe
        coordinator.onPinchZoom = onPinchZoom
        coordinator.onTaskSwitcherStep = onTaskSwitcherStep
        coordinator.onGestureEnd = onGestureEnd

        if coordinator.lastResetToken != resetToken {
            coordinator.lastResetToken = resetToken
            coordinator.resetAllState(notifyHost: false, deferTapDragRelease: true)
        }
        coordinator.setThreeFingerDragEnabled(threeFingerDragEnabled, deferHostNotification: true)
        coordinator.updateMacGestureRecognizers(
            fourFingerEnabled: fourFingerGesturesEnabled,
            pinchEnabled: pinchToZoomEnabled,
            threeFingerDragEnabled: threeFingerDragEnabled
        )
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.resetAllState(notifyHost: true)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var moveSensitivity: Double = AppSettingsDefault.cursorSensitivity
        var scrollSensitivity: Double = AppSettingsDefault.scrollSensitivity
        var naturalScrolling: Bool = AppSettingsDefault.naturalScrolling
        var highResolutionScroll: Bool = true
        var enablePointerMovement: Bool = true
        var fourFingerGesturesEnabled: Bool = AppSettingsDefault.fourFingerGesturesEnabled
        var pinchToZoomEnabled: Bool = AppSettingsDefault.pinchToZoomEnabled
        private(set) var isTaskSwitcherMode: Bool = false
        var onMove: (Double, Double) -> Void = { _, _ in }
        var onScroll: (Double, Double) -> Void = { _, _ in }
        var onLeftClick: () -> Void = {}
        var onRightClick: () -> Void = {}
        var onTapDragChange: (Bool) -> Void = { _ in }
        var onThreeFingerDragChange: (Bool) -> Void = { _ in }
        var onMultiFingerSwipe: (MacTrackpadSwipeDirection) -> Void = { _ in }
        var onPinchZoom: (MacTrackpadZoomStep) -> Void = { _ in }
        var onTaskSwitcherStep: (Int) -> Void = { _ in }
        var onGestureEnd: () -> Void = {}

        fileprivate weak var touchView: TrackpadTouchView?
        weak var threeFingerPanRecognizer: UIPanGestureRecognizer?
        weak var twoFingerPinchRecognizer: UIPinchGestureRecognizer?
        var lastResetToken: Int = 0

        private var scrollAccumulator: Double = 0
        private let scrollStep: Double = 6.0
        private var lastLeftTapTime: TimeInterval = 0
        private var isTapDragging = false
        private let tapDragWindow: TimeInterval = 0.30
        private var isTwoFingerPanActive = false
        private var isTwoFingerPinchActive = false
        private var multiFingerSuppressedTouchIDs: Set<ObjectIdentifier> = []
        private var wasTouchSurfaceEmpty = true
        private var strokeTouchOrigins: [ObjectIdentifier: TrackpadTouchPoint] = [:]
        private var maxPerFingerTravelThisStroke: Double = 0
        private var didEngageTwoFingerMotionThisStroke = false
        private var lastTwoFingerMotionEndTime: TimeInterval = 0

        private var stateMachine = ThreeFingerDragStateMachine<ObjectIdentifier>()
        private var macGestureEngine = TrackpadMacGestureEngine<ObjectIdentifier>()
        private var taskSwitcherScrubber = TaskSwitcherScrubAccumulator(stepThreshold: 48.0)
        private var releaseGraceTask: Task<Void, Never>?
        private var releaseTimerToken: UInt64 = 0
        private let threeFingerReleaseGraceNanoseconds: UInt64 = 260_000_000

        private var shouldSuppressLowerFingers: Bool {
            stateMachine.shouldSuppressLowerFingers || !multiFingerSuppressedTouchIDs.isEmpty
        }

        func setTaskSwitcherMode(_ active: Bool) {
            guard isTaskSwitcherMode != active else { return }
            isTaskSwitcherMode = active
            taskSwitcherScrubber.reset()
            scrollAccumulator = 0
            lastLeftTapTime = 0
            if active {
                if stateMachine.isButtonHeld || stateMachine.isActivelyDragging {
                    apply(stateMachine.endDragImmediately(), notifyHost: true, deferHostNotification: true)
                }
                if isTapDragging {
                    isTapDragging = false
                    Task { @MainActor [weak self] in self?.onTapDragChange(false) }
                }
                macGestureEngine.endTwoFingerInteraction()
            }
        }

        func setThreeFingerDragEnabled(_ enabled: Bool, deferHostNotification: Bool) {
            threeFingerPanRecognizer?.isEnabled = enabled
            let actions = stateMachine.setEnabled(enabled)
            apply(actions, notifyHost: true, deferHostNotification: deferHostNotification)
        }

        func updateMacGestureRecognizers(
            fourFingerEnabled: Bool,
            pinchEnabled: Bool,
            threeFingerDragEnabled: Bool
        ) {
            _ = threeFingerDragEnabled
            twoFingerPinchRecognizer?.isEnabled = pinchEnabled
            if !pinchEnabled && macGestureEngine.twoFingerMode == .pinching {
                macGestureEngine.endTwoFingerInteraction()
            }
            if !fourFingerEnabled {
                multiFingerSuppressedTouchIDs.removeAll()
                macGestureEngine.endMultiFingerSwipe()
            }
        }

        func handleActiveTouchesChange(_ liveTouches: [ObjectIdentifier: TrackpadTouchPoint]) {
            if !liveTouches.isEmpty {
                if wasTouchSurfaceEmpty {
                    wasTouchSurfaceEmpty = false
                    strokeTouchOrigins = liveTouches
                    maxPerFingerTravelThisStroke = 0
                    didEngageTwoFingerMotionThisStroke = false
                } else {
                    for (id, pt) in liveTouches {
                        if let origin = strokeTouchOrigins[id] {
                            let travel = hypot(pt.x - origin.x, pt.y - origin.y)
                            if travel > maxPerFingerTravelThisStroke {
                                maxPerFingerTravelThisStroke = travel
                            }
                        } else {
                            strokeTouchOrigins[id] = pt
                        }
                    }
                }
            } else {
                wasTouchSurfaceEmpty = true
            }
            let liveTouchIDs = Set(liveTouches.keys)
            let swipeMinFingers = stateMachine.isEnabled ? 4 : 3
            if fourFingerGesturesEnabled {
                if liveTouches.count >= swipeMinFingers {
                    multiFingerSuppressedTouchIDs.formUnion(liveTouchIDs)
                    if stateMachine.isButtonHeld || stateMachine.isActivelyDragging {
                        apply(stateMachine.endDragImmediately())
                    }
                    if isTapDragging {
                        isTapDragging = false
                        onTapDragChange(false)
                    }
                    macGestureEngine.endTwoFingerInteraction()
                    scrollAccumulator = 0

                    if !macGestureEngine.isTrackingMultiFingerSwipe {
                        macGestureEngine.beginMultiFingerSwipe(
                            touches: liveTouches,
                            minimumRequiredFingers: swipeMinFingers
                        )
                    }
                }

                if macGestureEngine.isTrackingMultiFingerSwipe {
                    if let direction = macGestureEngine.updateMultiFingerSwipe(touches: liveTouches) {
                        onMultiFingerSwipe(direction)
                    }
                    if liveTouches.isEmpty {
                        macGestureEngine.endMultiFingerSwipe()
                    }
                }
            }
            multiFingerSuppressedTouchIDs.formIntersection(liveTouchIDs)

            if liveTouchIDs.count < 2 && !isTwoFingerPanActive && !isTwoFingerPinchActive {
                macGestureEngine.endTwoFingerInteraction()
                scrollAccumulator = 0
            }

            let actions = stateMachine.updateActiveTouches(liveTouchIDs)
            apply(actions)
        }

        func resetAllState(notifyHost: Bool, deferTapDragRelease: Bool = false) {
            cancelReleaseGraceTimer()
            touchView?.resetTouches(notify: false)
            scrollAccumulator = 0
            isTwoFingerPanActive = false
            isTwoFingerPinchActive = false
            wasTouchSurfaceEmpty = true
            strokeTouchOrigins.removeAll()
            maxPerFingerTravelThisStroke = 0
            didEngageTwoFingerMotionThisStroke = false
            multiFingerSuppressedTouchIDs.removeAll()
            macGestureEngine.reset()
            taskSwitcherScrubber.reset()
            let hadTapDrag = isTapDragging
            isTapDragging = false
            let actions = stateMachine.reset()
            apply(actions, notifyHost: notifyHost)
            if hadTapDrag {
                if notifyHost {
                    onTapDragChange(false)
                } else if deferTapDragRelease {
                    Task { @MainActor [weak self] in self?.onTapDragChange(false) }
                }
            }
        }

        private func cancelReleaseGraceTimer() {
            releaseTimerToken &+= 1
            releaseGraceTask?.cancel()
            releaseGraceTask = nil
        }

        private func scheduleThreeFingerDragRelease() {
            releaseTimerToken &+= 1
            let token = releaseTimerToken
            releaseGraceTask?.cancel()
            releaseGraceTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: self?.threeFingerReleaseGraceNanoseconds ?? 260_000_000)
                guard let self, !Task.isCancelled, self.releaseTimerToken == token else { return }
                self.releaseGraceTask = nil
                self.touchView?.pruneInactiveTouches()
                let actions = self.stateMachine.releaseTimerFired()
                self.apply(actions)
            }
        }

        private func apply(
            _ actions: [ThreeFingerDragStateMachine<ObjectIdentifier>.Action],
            notifyHost: Bool = true,
            deferHostNotification: Bool = false
        ) {
            for action in actions {
                switch action {
                case .cancelReleaseTimer:
                    cancelReleaseGraceTimer()
                case .scheduleReleaseTimer:
                    scheduleThreeFingerDragRelease()
                case .pressButton:
                    guard notifyHost else { continue }
                    if deferHostNotification {
                        Task { @MainActor [weak self] in self?.onThreeFingerDragChange(true) }
                    } else {
                        onThreeFingerDragChange(true)
                    }
                case .releaseButton:
                    guard notifyHost else { continue }
                    if deferHostNotification {
                        Task { @MainActor [weak self] in self?.onThreeFingerDragChange(false) }
                    } else {
                        onThreeFingerDragChange(false)
                    }
                }
            }
        }

        @objc func handleThreeFingerDrag(_ pan: UIPanGestureRecognizer) {
            guard stateMachine.isEnabled, let view = pan.view else { return }
            if isTaskSwitcherMode {
                pan.setTranslation(.zero, in: view)
                return
            }
            switch pan.state {
            case .began:
                guard multiFingerSuppressedTouchIDs.isEmpty, stateMachine.activeTouchCount == 3 else {
                    pan.setTranslation(.zero, in: view)
                    return
                }
                if isTapDragging {
                    isTapDragging = false
                }
                pan.setTranslation(.zero, in: view)
                onGestureEnd()
                apply(stateMachine.beginDrag())
            case .changed:
                guard stateMachine.isActivelyDragging,
                      multiFingerSuppressedTouchIDs.isEmpty,
                      stateMachine.activeTouchCount == 3 else {
                    pan.setTranslation(.zero, in: view)
                    return
                }
                let translation = pan.translation(in: view)
                pan.setTranslation(.zero, in: view)
                onMove(Double(translation.x) * moveSensitivity, Double(translation.y) * moveSensitivity)
            case .ended, .cancelled, .failed:
                touchView?.pruneInactiveTouches()
                onGestureEnd()
                apply(stateMachine.endDrag())
            default:
                break
            }
        }

        @objc func handleTwoFingerPinch(_ pinch: UIPinchGestureRecognizer) {
            guard pinchToZoomEnabled, !isTaskSwitcherMode else {
                pinch.scale = 1.0
                return
            }
            touchView?.pruneInactiveTouches()

            if shouldSuppressLowerFingers {
                if pinch.state == .ended || pinch.state == .cancelled || pinch.state == .failed {
                    isTwoFingerPinchActive = false
                    if !isTwoFingerPanActive {
                        macGestureEngine.endTwoFingerInteraction()
                    }
                }
                pinch.scale = 1.0
                return
            }

            switch pinch.state {
            case .began:
                isTwoFingerPinchActive = true
                if stateMachine.isButtonHeld {
                    apply(stateMachine.endDragImmediately())
                }
                pinch.scale = 1.0
            case .changed:
                guard pinch.numberOfTouches == 2 else {
                    pinch.scale = 1.0
                    return
                }
                if let step = macGestureEngine.processTwoFingerPinch(
                    scale: Double(pinch.scale),
                    pinchEnabled: pinchToZoomEnabled
                ) {
                    pinch.scale = 1.0
                    scrollAccumulator = 0
                    didEngageTwoFingerMotionThisStroke = true
                    onPinchZoom(step)
                }
            case .ended, .cancelled, .failed:
                isTwoFingerPinchActive = false
                pinch.scale = 1.0
                if didEngageTwoFingerMotionThisStroke {
                    lastTwoFingerMotionEndTime = CACurrentMediaTime()
                }
                if !isTwoFingerPanActive {
                    macGestureEngine.endTwoFingerInteraction()
                }
            default:
                break
            }
        }

        @objc func handleMove(_ pan: UIPanGestureRecognizer) {
            guard let view = pan.view else { return }
            touchView?.pruneInactiveTouches()

            if shouldSuppressLowerFingers {
                if isTapDragging && (pan.state == .ended || pan.state == .cancelled || pan.state == .failed) {
                    isTapDragging = false
                    if !stateMachine.isButtonHeld {
                        onTapDragChange(false)
                    }
                }
                pan.setTranslation(.zero, in: view)
                return
            }

            if isTaskSwitcherMode {
                switch pan.state {
                case .began:
                    taskSwitcherScrubber.reset()
                    pan.setTranslation(.zero, in: view)
                case .changed:
                    let translation = pan.translation(in: view)
                    pan.setTranslation(.zero, in: view)
                    let steps = taskSwitcherScrubber.accumulate(
                        deltaX: Double(translation.x),
                        deltaY: Double(translation.y)
                    )
                    if steps != 0 {
                        onTaskSwitcherStep(steps)
                    }
                case .ended, .cancelled, .failed:
                    taskSwitcherScrubber.reset()
                default:
                    break
                }
                return
            }

            guard enablePointerMovement else {
                pan.setTranslation(.zero, in: view)
                return
            }

            switch pan.state {
            case .began:
                if stateMachine.isButtonHeld {
                    apply(stateMachine.endDragImmediately())
                }
                pan.setTranslation(.zero, in: view)
                onGestureEnd()
                if CACurrentMediaTime() - lastLeftTapTime <= tapDragWindow {
                    lastLeftTapTime = 0
                    isTapDragging = true
                    onTapDragChange(true)
                }
            case .changed:
                let translation = pan.translation(in: view)
                pan.setTranslation(.zero, in: view)
                onMove(Double(translation.x) * moveSensitivity, Double(translation.y) * moveSensitivity)
            case .ended, .cancelled, .failed:
                if isTapDragging {
                    isTapDragging = false
                    onTapDragChange(false)
                }
                onGestureEnd()
            default:
                break
            }
        }

        @objc func handleScroll(_ pan: UIPanGestureRecognizer) {
            guard let view = pan.view else { return }
            touchView?.pruneInactiveTouches()

            if isTaskSwitcherMode {
                scrollAccumulator = 0
                pan.setTranslation(.zero, in: view)
                return
            }

            if shouldSuppressLowerFingers {
                if pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
                    isTwoFingerPanActive = false
                    if !isTwoFingerPinchActive {
                        macGestureEngine.endTwoFingerInteraction()
                    }
                }
                scrollAccumulator = 0
                pan.setTranslation(.zero, in: view)
                return
            }

            switch pan.state {
            case .began:
                isTwoFingerPanActive = true
                if stateMachine.isButtonHeld {
                    apply(stateMachine.endDragImmediately())
                }
                scrollAccumulator = 0
                onGestureEnd()
                pan.setTranslation(.zero, in: view)
            case .changed:
                let translation = pan.translation(in: view)
                pan.setTranslation(.zero, in: view)
                let rawX = Double(translation.x)
                let rawY = Double(translation.y)
                guard macGestureEngine.processTwoFingerScroll(
                    deltaX: rawX,
                    deltaY: rawY,
                    pinchEnabled: pinchToZoomEnabled
                ) else {
                    return
                }
                didEngageTwoFingerMotionThisStroke = true
                let (dx, dy) = TrackpadMacGestureEngine<ObjectIdentifier>.stabilizeScrollDeltas(dx: rawX, dy: rawY)
                let scale = (highResolutionScroll ? 0.65 : (1.0 / 6.0)) * max(scrollSensitivity, 0.1)
                let vertical = (naturalScrolling ? -dy : dy) * scale
                let horizontal = (naturalScrolling ? dx : -dx) * scale
                onScroll(horizontal, vertical)
            case .ended, .cancelled, .failed:
                isTwoFingerPanActive = false
                scrollAccumulator = 0
                if didEngageTwoFingerMotionThisStroke {
                    lastTwoFingerMotionEndTime = CACurrentMediaTime()
                }
                onGestureEnd()
                if !isTwoFingerPinchActive {
                    macGestureEngine.endTwoFingerInteraction()
                }
            default:
                break
            }
        }

        @objc func handleLeftTap() {
            touchView?.pruneInactiveTouches()
            guard !shouldSuppressLowerFingers else { return }
            if stateMachine.isButtonHeld {
                apply(stateMachine.endDragImmediately())
                return
            }
            if isTaskSwitcherMode {
                lastLeftTapTime = 0
                onLeftClick()
                return
            }
            lastLeftTapTime = CACurrentMediaTime()
            onLeftClick()
        }

        @objc func handleRightTap() {
            touchView?.pruneInactiveTouches()
            guard !shouldSuppressLowerFingers,
                  !isTaskSwitcherMode,
                  !isTwoFingerPinchActive,
                  !isTwoFingerPanActive,
                  !didEngageTwoFingerMotionThisStroke,
                  macGestureEngine.twoFingerMode == .undecided,
                  maxPerFingerTravelThisStroke < 12.0,
                  CACurrentMediaTime() - lastTwoFingerMotionEndTime > 0.16 else {
                return
            }
            if stateMachine.isButtonHeld {
                apply(stateMachine.endDragImmediately())
            }
            onRightClick()
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard gestureRecognizer.view != nil,
                  gestureRecognizer.view === otherGestureRecognizer.view else {
                return false
            }
            // Keep tap clicks strictly mutually exclusive with pinch/pan gestures so symmetric
            // two-finger pinches (whose midpoint barely moves) never fire an accidental right-click.
            if gestureRecognizer is UITapGestureRecognizer || otherGestureRecognizer is UITapGestureRecognizer {
                return false
            }
            return true
        }
    }
}
