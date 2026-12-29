import BLEHIDOpenCore
import SwiftUI
import UIKit

// MARK: - Modular Picker Target & Resize State

private enum ModularPickerTarget: Identifiable, Equatable {
    case replaceWidget(id: UUID, currentTitle: String, sizeLabel: String)
    case insertAtEmptyCell(row: Int, col: Int)

    var id: String {
        switch self {
        case .replaceWidget(let id, _, _): return "widget:\(id.uuidString)"
        case .insertAtEmptyCell(let r, let c): return "empty:\(r):\(c)"
        }
    }
}

private struct ModularResizeDragState: Equatable {
    let widgetID: UUID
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

private struct ModularEmptyCoord: Hashable {
    let row: Int
    let col: Int
}

// MARK: - Unified 5×12 All-Component Modular Panel Surface

/// Full-screen modular hardware control deck ("全组件化自定义工作台").
///
/// Every element—Trackpad, Air Mouse Radar, Mouse Left/Middle Wheel/Right, Full Keyboard,
/// Shortcuts, Media, Presenter, Gamepad, and Pure Physical Keys (including `Fn`)—is a movable,
/// resizable (`A×B`) widget on a single unified `5×12` grid.
///
/// Only the top `34pt` minimal status bar (host indicator + preset selector, naturally
/// clearing the top-right floating FAB) and the bottom-right `1×1` Customize/Done cell `(11, 4)`
/// are fixed. Sensors (e.g. Air Mouse 100 Hz gyro) activate strictly on demand when a matching
/// widget is present on the active panel.
struct ModularPanelSurfaceView: View {
    @ObservedObject var panelStore: ModularPanelStore
    let activePresetID: String
    var isQuickMenuExpanded: Bool = false
    @Binding var externalCreatePanelTrigger: Bool
    @Binding var externalEditPanelTrigger: Bool
    var onToggleQuickMenu: () -> Void = {}
    var onOpenControlCenter: (ControlCenterDestination) -> Void = { _ in }
    let onSelectPreset: (String) -> Void
    let onTriggerFeatureModule: (ModularFeatureModule) -> Void

    @EnvironmentObject private var controller: HIDDeviceController
    @EnvironmentObject private var hostAliases: HostAliasStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    @StateObject private var motion = AirMouseMotionController()

    @AppStorage(AppSettingsKey.cursorSensitivity) private var cursorSensitivity = AppSettingsDefault.cursorSensitivity
    @AppStorage(AppSettingsKey.scrollSensitivity) private var scrollSensitivity = AppSettingsDefault.scrollSensitivity
    @AppStorage(AppSettingsKey.naturalScrolling) private var naturalScrolling = AppSettingsDefault.naturalScrolling
    @AppStorage(AppSettingsKey.threeFingerDragEnabled) private var threeFingerDragEnabled = AppSettingsDefault.threeFingerDragEnabled
    @AppStorage(AppSettingsKey.fourFingerGesturesEnabled) private var fourFingerGesturesEnabled = AppSettingsDefault.fourFingerGesturesEnabled
    @AppStorage(AppSettingsKey.pinchToZoomEnabled) private var pinchToZoomEnabled = AppSettingsDefault.pinchToZoomEnabled
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.airMouseHorizontalFOV) private var horizontalFOV = AppSettingsDefault.airMouseHorizontalFOV
    @AppStorage(AppSettingsKey.airMouseRelativeSensitivity) private var relativeSensitivity = AppSettingsDefault.airMouseRelativeSensitivity
    @AppStorage(AppSettingsKey.airMouseSmoothing) private var smoothing = AppSettingsDefault.airMouseSmoothing
    @AppStorage(AppSettingsKey.airMouseShakeRecenter) private var shakeRecenter = AppSettingsDefault.airMouseShakeRecenter
    @AppStorage(AppSettingsKey.airMouseHoldToAim) private var holdToAim = AppSettingsDefault.airMouseHoldToAim
    @AppStorage(AppSettingsKey.gamepadMotionMode) private var gamepadMotionModeRaw = AppSettingsDefault.gamepadMotionMode

    @State private var isCustomizing = false
    @State private var isKeyboardPresented = false
    @State private var isTuningSheetPresented = false
    @State private var isAllActionsDrawerPresented = false
    @State private var showHostLinkControlSheet = false
    @State private var activeSubpanelID: UUID?
    @State private var proShowcaseSlide: ProUpgradeSlide?

    @State private var isThreeFingerDragging = false
    @State private var trackpadResetToken = 0
    @State private var isAirMouseUserPaused = false
    @State private var isClutchHeld = false
    @State private var isHoldAimPressed = false

    @State private var selectedWidgetID: UUID?
    @State private var resizeDrag: ModularResizeDragState?
    @State private var pickerTarget: ModularPickerTarget?
    @State private var activeRadarSwipeDirection: RadarSwipeDirection?
    @State private var editingSnapshot: ModularPanelPreset?
    @State private var pendingEditPresetID: String?

    @State private var showNewPanelSheet = false
    @State private var showRenamePanelAlert = false
    @State private var showDeletePanelAlert = false
    @State private var showResetBuiltInAlert = false
    @State private var panelNameDraft = ""
    @State private var lastCanvasSize: CGSize = .zero

    @AppStorage("open.didShowWindowsKeepAliveTip") private var didShowWindowsKeepAliveTip = false

    @State private var feedbackBanner: String?
    @State private var feedbackActionLabel: String?
    @State private var feedbackAction: (() -> Void)?
    @State private var feedbackTask: Task<Void, Never>?
    @State private var dismissedOnboardingCard = false
    @State private var windowsGuideTarget: (mode: WindowsKeepAliveGuideMode, hostName: String?)?

    private var deviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var allPresets: [ModularPanelPreset] {
        _ = panelStore.version
        return panelStore.presets(for: deviceType)
    }

    private var currentPreset: ModularPanelPreset {
        _ = panelStore.version
        return panelStore.preset(id: activePresetID, for: deviceType)
    }

    private var supportsAbsoluteMouse: Bool {
        HIDProfileResolutionPolicy.hostSupportsAbsoluteAirMouse(
            hostDeviceType: deviceType,
            isCompanionPointerActive: false
        )
    }

    private var airMouseTrackingMode: AirMouseTrackingMode {
        let requested = AirMouseTrackingMode(rawValue: airMouseModeRaw) ?? .absoluteRaycast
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

    private var isDragLockedActive: Bool {
        controller.isDragLocked
    }

    private var topRightFABClearance: CGFloat {
        48
    }

    private var connectedHostDisplayName: String {
        if let active = controller.activeHost {
            return hostAliases.displayName(
                for: active.id,
                fallbackName: controller.suggestedHostName(for: active.id)
            )
        }
        return AppL10n.tr("未连接主机")
    }

    var body: some View {
        sheetsAttachedContent
    }

    private var baseSurfaceContent: some View {
        ZStack {
            if let console = currentPreset.fullScreenGamepadConsole, !isCustomizing {
                GamepadSurfaceView(
                    forcedPreset: gamepadPreset(for: console),
                    activePanelTitle: currentPreset.localizedName,
                    availablePresets: allPresets,
                    activePresetID: currentPreset.id,
                    onSelectPreset: onSelectPreset,
                    onEditCustomPanel: currentPreset.isBuiltIn ? nil : { enterCustomization() }
                )
                .id(console.rawValue)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 6) {
                    topGlobalStatusBar
                        .frame(height: 40)

                    GeometryReader { geo in
                        let preset = currentPreset
                        let rowBudget = geo.size.height / CGFloat(max(1, preset.gridRows))
                        let gridSpacing: CGFloat = rowBudget < 52 ? 4 : (preset.gridColumns > preset.gridRows ? 5 : 6)
                        unifiedGridCanvas(
                            preset: preset,
                            rowRange: 0..<preset.gridRows,
                            size: geo.size,
                            spacing: gridSpacing,
                            coordSpace: "modularUnifiedGridSpace"
                        )
                        .onAppear {
                            if geo.size.width > 100 && geo.size.height > 100 {
                                lastCanvasSize = geo.size
                            }
                        }
                        .onChange(of: geo.size) { _, newSize in
                            if newSize.width > 100 && newSize.height > 100 {
                                lastCanvasSize = newSize
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(.keyboard, edges: .bottom)
            }

            if let feedbackBanner, !isKeyboardPresented {
                feedbackBannerOverlay(feedbackBanner)
            }

            if let subID = activeSubpanelID,
               let subPlacement = currentPreset.widget(withID: subID),
               case .subpanel(let subDef) = subPlacement.item,
               !isCustomizing {
                expandedSubpanelOverlay(placement: subPlacement, definition: subDef, preset: currentPreset)
                    .zIndex(14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if isKeyboardPresented {
                FullKeyboardOverlayView(
                    isPresented: $isKeyboardPresented,
                    subtitleNotice: currentPreset.requiresAirMouseSensor ? AppL10n.tr("全功能键盘已弹出 · 空鼠光标已自动冻结") : nil
                )
                .zIndex(15)
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: isKeyboardPresented)
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: isCustomizing)
        .animation(.easeInOut(duration: 0.16), value: feedbackBanner)
    }

    private func feedbackBannerOverlay(_ text: String) -> some View {
        VStack {
            HStack(spacing: 8) {
                Text(text)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let actionLabel = feedbackActionLabel, let action = feedbackAction {
                    Button {
                        HapticFeedback.selection()
                        self.feedbackBanner = nil
                        self.feedbackActionLabel = nil
                        self.feedbackAction = nil
                        action()
                    } label: {
                        Text(actionLabel)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.24)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(Color.accentColor.opacity(0.94))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            )
            .padding(.top, 46)
            Spacer()
        }
        .allowsHitTesting(feedbackAction != nil)
        .transition(.move(edge: .top).combined(with: .opacity))
        .zIndex(10)
    }

    private var lifecycleAttachedContent: some View {
        baseSurfaceContent
            .onAppear {
                motion.bind(controller: controller)
                syncAirMouseLifecycle()
                syncOrientationLock()
                if let activeID = controller.activeHost?.id {
                    evaluateAutoPresetRecommendation(for: activeID)
                }
            }
            .onDisappear {
                feedbackTask?.cancel()
                feedbackTask = nil
                isKeyboardPresented = false
                isCustomizing = false
                pickerTarget = nil
                activeRadarSwipeDirection = nil
                motion.setTypingPaused(false)
                motion.stop()
                AppOrientationDelegate.apply(orientationLock: nil)
                controller.cancelTaskSwitcher()
                controller.releaseAllInputs()
            }
            .onChange(of: externalCreatePanelTrigger) { _, triggered in
                guard triggered else { return }
                externalCreatePanelTrigger = false
                showNewPanelSheet = true
            }
            .onChange(of: externalEditPanelTrigger) { _, triggered in
                guard triggered else { return }
                externalEditPanelTrigger = false
                enterCustomization()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    isCustomizing = false
                    pickerTarget = nil
                    activeRadarSwipeDirection = nil
                    isClutchHeld = false
                    isHoldAimPressed = false
                    trackpadResetToken &+= 1
                    motion.stop()
                    controller.cancelTaskSwitcher()
                    resetTrackpadDragState(releaseMouseButton: true)
                } else {
                    syncAirMouseLifecycle()
                    syncOrientationLock()
                }
            }
            .onChange(of: currentPreset.requiresAirMouseSensor) { _, _ in
                syncAirMouseLifecycle()
            }
            .onChange(of: currentPreset.enforcedOrientationLock) { _, _ in
                syncOrientationLock()
            }
            .onChange(of: panelStore.activeScreenClass) { _, _ in
                selectedWidgetID = nil
                resizeDrag = nil
                syncOrientationLock()
            }
            .onChange(of: activePresetID) { _, newID in
                selectedWidgetID = nil
                resizeDrag = nil
                if pendingEditPresetID == newID {
                    pendingEditPresetID = nil
                    enterCustomization(snapshotOverride: panelStore.preset(id: newID, for: deviceType))
                } else {
                    editingSnapshot = nil
                    isCustomizing = false
                }
                syncAirMouseLifecycle()
                syncOrientationLock()
            }
    }

    private var observersAttachedContent: some View {
        lifecycleAttachedContent
            .onChange(of: isKeyboardPresented) { _, presented in
                if presented {
                    isCustomizing = false
                    pickerTarget = nil
                    controller.cancelTaskSwitcher()
                    resetTrackpadDragState(releaseMouseButton: true)
                }
                syncAirMouseLifecycle()
            }
            .onChange(of: isCustomizing) { _, editing in
                if !editing {
                    selectedWidgetID = nil
                    resizeDrag = nil
                    pickerTarget = nil
                    activeRadarSwipeDirection = nil
                }
                syncAirMouseLifecycle()
                syncOrientationLock()
            }
            .onChange(of: isAllActionsDrawerPresented) { _, _ in
                syncAirMouseLifecycle()
            }
            .onChange(of: airMouseModeRaw) { syncAirMouseConfiguration() }
            .onChange(of: horizontalFOV) { syncAirMouseConfiguration() }
            .onChange(of: relativeSensitivity) { syncAirMouseConfiguration() }
            .onChange(of: smoothing) { syncAirMouseConfiguration() }
            .onChange(of: shakeRecenter) { syncAirMouseConfiguration() }
            .onChange(of: holdToAim) { syncAirMouseConfiguration() }
            .onChange(of: deviceType) { syncAirMouseConfiguration() }
            .onChange(of: controller.activeProfile.kind) { syncAirMouseConfiguration() }
            .onChange(of: threeFingerDragEnabled) { _, enabled in
                if !enabled { resetTrackpadDragState(releaseMouseButton: true) }
            }
            .onChange(of: controller.activeHost?.id) { _, newHostID in
                guard let newHostID else { return }
                evaluateAutoPresetRecommendation(for: newHostID)
                if !didShowWindowsKeepAliveTip,
                   controller.hostDeviceType(for: newHostID) == .windows {
                    didShowWindowsKeepAliveTip = true
                    let winName = hostAliases.displayName(
                        for: newHostID,
                        fallbackName: controller.suggestedHostName(for: newHostID)
                    )
                    showFeedback(AppL10n.tr("已连接 Windows · 推荐装保活助手防断连"), actionLabel: AppL10n.tr("查看指引")) {
                        windowsGuideTarget = (.recommended, winName)
                    }
                }
            }
            .onChange(of: controller.activeHostDeviceType) { _, _ in
                if let activeID = controller.activeHost?.id {
                    evaluateAutoPresetRecommendation(for: activeID)
                }
            }
    }

    private var sheetsAttachedContent: some View {
        observersAttachedContent
            .sheet(
                isPresented: Binding(
                    get: { windowsGuideTarget != nil },
                    set: { if !$0 { windowsGuideTarget = nil } }
                )
            ) {
                if let target = windowsGuideTarget {
                    WindowsKeepAliveGuideSheet(mode: target.mode, hostDisplayName: target.hostName)
                        .environmentObject(controller)
                }
            }
            .sheet(isPresented: $isAllActionsDrawerPresented) {
                ModularAllActionsDrawer(
                    deviceType: deviceType,
                    gamepadMotionModeRaw: $gamepadMotionModeRaw,
                    onOpenKeyboard: {
                        isAllActionsDrawerPresented = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            openFullKeyboard()
                        }
                    },
                    onTriggerFeatureModule: { module, shouldDismissFirst in
                        if shouldDismissFirst {
                            isAllActionsDrawerPresented = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                                onTriggerFeatureModule(module)
                            }
                        } else {
                            onTriggerFeatureModule(module)
                        }
                    }
                )
                .environmentObject(controller)
            }
            .sheet(isPresented: $isTuningSheetPresented) {
                AirMouseTuningSheet(
                    trackingMode: airMouseTrackingMode,
                    horizontalFOV: $horizontalFOV,
                    relativeSensitivity: $relativeSensitivity,
                    smoothing: $smoothing,
                    shakeRecenter: $shakeRecenter,
                    holdToAim: $holdToAim
                )
            }
            .sheet(item: $pickerTarget) { target in
                ModularComponentPickerSheet(
                    target: target,
                    deviceType: deviceType
                ) { pickedItem in
                    applyPickedComponent(pickedItem, to: target)
                }
            }
            .sheet(item: $activeRadarSwipeDirection) { direction in
                RadarSwipePickerSheet(
                    direction: direction,
                    currentAction: currentPreset.radarSwipes[direction],
                    deviceType: deviceType
                ) { action in
                    panelStore.updatePreset(id: currentPreset.id, for: deviceType) { preset in
                        preset.radarSwipes[direction] = action
                    }
                }
            }
            .sheet(isPresented: $showNewPanelSheet) {
                CreateCustomPanelSheet(
                    currentPreset: currentPreset,
                    canvasSize: lastCanvasSize,
                    defaultOrientation: .portrait,
                    availableGroups: panelStore.customGroups
                ) { name, orientation, gridDimensions, duplicateCurrent, groupName, subgroupName, compatibleDeviceTypes in
                    let created = panelStore.createCustomPreset(
                        name: name,
                        duplicating: duplicateCurrent ? currentPreset.id : nil,
                        orientation: orientation,
                        gridDimensions: gridDimensions,
                        group: groupName,
                        subgroup: subgroupName,
                        compatibleDeviceTypes: compatibleDeviceTypes,
                        for: deviceType
                    )
                    pendingEditPresetID = created.id
                    onSelectPreset(created.id)
                }
            }
            .sheet(isPresented: $showHostLinkControlSheet) {
                HostLinkControlSheet(
                    onOpenDevices: {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            onOpenControlCenter(.connections)
                        }
                    },
                    onOpenProShowcase: { slide in
                        proShowcaseSlide = slide
                    }
                )
            }
            .sheet(item: $proShowcaseSlide) { slide in
                ProUpgradeShowcaseSheet(initialSlide: slide)
            }
            .alert("重命名面板", isPresented: $showRenamePanelAlert) {
                TextField("面板名称", text: $panelNameDraft)
                Button("保存") {
                    panelStore.renamePreset(id: currentPreset.id, to: panelNameDraft, for: deviceType)
                    panelNameDraft = ""
                }
                Button("取消", role: .cancel) { panelNameDraft = "" }
            }
            .alert("删除自定义面板？", isPresented: $showDeletePanelAlert) {
                Button("删除", role: .destructive) {
                    let deletingID = currentPreset.id
                    editingSnapshot = nil
                    exitCustomization()
                    panelStore.deleteCustomPreset(id: deletingID, for: deviceType)
                    onSelectPreset(ModularPanelPreset.comboBuiltInID)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将永久删除「\(currentPreset.localizedName)」，此操作不可撤销。")
            }
            .alert("恢复「\(currentPreset.localizedName)」出厂默认？", isPresented: $showResetBuiltInAlert) {
                Button("恢复出厂默认", role: .destructive) {
                    HapticFeedback.medium()
                    panelStore.resetBuiltInPreset(id: currentPreset.id, for: deviceType)
                    selectedWidgetID = nil
                    if isCustomizing {
                        editingSnapshot = panelStore.preset(id: currentPreset.id, for: deviceType)
                    }
                    showFeedback(AppL10n.tr("已恢复「%@」为出厂默认", "\(currentPreset.name)"))
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将还原该预设的出厂按键布局与空鼠轻扫设置，已创建的自定义面板不受影响。")
            }
    }

    // MARK: - Top 40pt Native 3-Segment Control Bar (Link Status + Preset Picker + Fixed Control Trigger)

    private var topGlobalStatusBar: some View {
        HStack(spacing: 6) {
            if isCustomizing {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.topleft.filled")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                    Text("编辑「\(currentPreset.localizedName)」")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                    if let lock = currentPreset.lockedOrientation {
                        Text("\(lock.title) \(currentPreset.gridColumns)×\(currentPreset.gridRows)")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.secondary.opacity(0.16)))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("· 拉 ⌟ 调 A×B")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if currentPreset.isBuiltIn {
                    let modified = panelStore.isBuiltInPresetModified(id: currentPreset.id, for: deviceType)
                    Button {
                        HapticFeedback.light()
                        showResetBuiltInAlert = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .bold))
                            Text("恢复默认")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .background(
                            Capsule().fill(
                                modified
                                    ? Color.orange.opacity(0.16)
                                    : Color(uiColor: .secondarySystemGroupedBackground)
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                modified ? Color.orange.opacity(0.45) : Color(uiColor: .separator).opacity(0.35),
                                lineWidth: 0.8
                            )
                        )
                        .foregroundStyle(modified ? Color.orange : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("恢复当前内置预设为出厂默认")
                }

                presetManageMenu

                Button {
                    HapticFeedback.selection()
                    cancelCustomization()
                } label: {
                    Text("取消")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground)))
                        .overlay(Capsule().strokeBorder(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.8))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            } else {
                // 1. Interactive Status-as-CTA / Quick Host Switcher pill
                linkStatusPill

                // 2. Preset selector menu
                presetSwitcherPill

                Spacer(minLength: 2)

                // 3. On-demand Air Mouse status pill
                if currentPreset.requiresAirMouseSensor {
                    airMouseCompactStatusPill
                }

                // 4. On-demand App Store update indicator circle beside Settings gear
                TopBarAppUpdateBadgeButton(appDisplayName: AppL10n.tr("BT 外设"))

                // 5. Fixed top-right Control Center trigger (replaces floating FAB on modular panels)
                topBarQuickMenuTrigger
            }
        }
    }

    private var topBarQuickMenuTrigger: some View {
        let isConnected = controller.hasActiveHost
        return Button {
            HapticFeedback.light()
            onOpenControlCenter(.settings)
        } label: {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                colorScheme == .dark ? Color.white.opacity(0.14) : Color(uiColor: .separator).opacity(0.32),
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.2 : 0.06), radius: 2.5, y: 1)
                    .overlay {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                    }

                if isConnected {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                        .overlay(Circle().stroke(Color(uiColor: .systemGroupedBackground), lineWidth: 1.2))
                        .offset(x: 1, y: -1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("打开控制中心与设置")
    }

    @ViewBuilder
    private var linkStatusPill: some View {
        let bleConnected = controller.hasActiveHost
        let pillColor: Color = bleConnected ? .green : (controller.isDiscoverableForNewHost ? .blue : .orange)
        Button {
            HapticFeedback.selection()
            showHostLinkControlSheet = true
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(pillColor)
                    .frame(width: 7, height: 7)
                Text(bleConnected ? connectedHostDisplayName : (controller.isDiscoverableForNewHost ? AppL10n.tr("等待配对...") : AppL10n.tr("连接设备")))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .overlay(Capsule().strokeBorder(pillColor.opacity(0.38), lineWidth: 0.85))
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.05), radius: 2.5, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("主机与蓝牙连接状态")
    }

    private var presetSwitcherPill: some View {
        Button {
            HapticFeedback.selection()
            onOpenControlCenter(.panels)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: currentPreset.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(currentPreset.localizedName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                Capsule()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .overlay(
                        Capsule().strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.14) : Color(uiColor: .separator).opacity(0.28),
                            lineWidth: 0.8
                        )
                    )
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.05), radius: 2.5, y: 1)
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("当前面板：\(currentPreset.name)，点击打开面板库")
    }

    private var presetManageMenu: some View {
        Menu {
            Button {
                showNewPanelSheet = true
            } label: {
                Label("新建 / 复制自定义面板...", systemImage: "plus.rectangle.on.rectangle")
            }

            if !currentPreset.isBuiltIn {
                Button {
                    panelNameDraft = currentPreset.name
                    showRenamePanelAlert = true
                } label: {
                    Label("重命名「\(currentPreset.name)」", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    showDeletePanelAlert = true
                } label: {
                    Label("删除当前自定义面板", systemImage: "trash")
                }
            } else {
                Divider()
                Button(role: .destructive) {
                    showResetBuiltInAlert = true
                } label: {
                    Label("恢复「\(currentPreset.localizedName)」出厂默认", systemImage: "arrow.counterclockwise")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
    }

    private var airMouseCompactStatusPill: some View {
        Button {
            HapticFeedback.selection()
            guard supportsAbsoluteMouse else {
                showFeedback(AppL10n.tr("%@ 仅支持相对位移空鼠", "\(deviceType.shortName)"))
                return
            }
            let next: AirMouseTrackingMode = (airMouseTrackingMode == .absoluteRaycast) ? .relativeAngular : .absoluteRaycast
            airMouseModeRaw = next.rawValue
            syncAirMouseConfiguration()
            showFeedback(next == .absoluteRaycast ? AppL10n.tr("已切指哪打哪") : AppL10n.tr("已切相对空鼠"))
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(airMouseStatusColor)
                    .frame(width: 6, height: 6)
                Text(airMouseTrackingMode == .absoluteRaycast ? AppL10n.tr("指向") : AppL10n.tr("相对"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(airMouseStatusColor)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Capsule().fill(airMouseStatusColor.opacity(0.14)))
            .overlay(Capsule().strokeBorder(airMouseStatusColor.opacity(0.32), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(supportsAbsoluteMouse ? AppL10n.tr("切换空中飞鼠追踪模式") : AppL10n.tr("%@ 仅支持相对位移模式", "\(deviceType.shortName)"))
    }

    // MARK: - Unified Adaptive Grid Renderer (`preset.gridColumns × preset.gridRows`)

    private func unifiedGridCanvas(
        preset: ModularPanelPreset,
        rowRange: Range<Int>,
        size: CGSize,
        spacing: CGFloat,
        coordSpace: String
    ) -> some View {
        let cols = preset.gridColumns
        let localRows = rowRange.count
        let cellW = max(14, (size.width - spacing * CGFloat(cols - 1)) / CGFloat(cols))
        let cellH = max(14, (size.height - spacing * CGFloat(localRows - 1)) / CGFloat(localRows))

        let emptyInSlice: [ModularEmptyCoord] = isCustomizing
            ? preset.emptyCells()
                .filter { rowRange.contains($0.row) }
                .map { ModularEmptyCoord(row: $0.row, col: $0.col) }
            : []

        let widgetsInSlice = preset.widgets.filter { rowRange.contains($0.row) }
        let includesCustomizeCell = rowRange.contains(preset.customizeRow)

        return ZStack(alignment: .topLeading) {
            // 1. Dashed `+` empty cells in edit mode
            if isCustomizing {
                ForEach(emptyInSlice, id: \.self) { coord in
                    ModularEmptyCellTile(
                        onTapAdd: {
                            selectedWidgetID = nil
                            pickerTarget = .insertAtEmptyCell(row: coord.row, col: coord.col)
                        },
                        onDropWidget: { sourceID in
                            panelStore.updatePreset(id: preset.id, for: deviceType) { p in
                                _ = p.moveOrSwapWidget(id: sourceID, toRow: coord.row, toCol: coord.col)
                            }
                            selectedWidgetID = sourceID
                        }
                    )
                    .frame(width: cellW, height: cellH)
                    .offset(
                        x: CGFloat(coord.col) * (cellW + spacing),
                        y: CGFloat(coord.row - rowRange.lowerBound) * (cellH + spacing)
                    )
                }
            }

            // 2. All placed widgets in this row slice
            ForEach(widgetsInSlice) { placement in
                let localRow = placement.row - rowRange.lowerBound
                let w = cellW * CGFloat(placement.colSpan) + spacing * CGFloat(placement.colSpan - 1)
                let h = cellH * CGFloat(placement.rowSpan) + spacing * CGFloat(placement.rowSpan - 1)
                let x = CGFloat(placement.col) * (cellW + spacing)
                let y = CGFloat(localRow) * (cellH + spacing)
                let isBeingResized = (resizeDrag?.widgetID == placement.id)

                widgetSlotContent(
                    placement: placement,
                    preset: preset,
                    cellW: cellW,
                    cellH: cellH,
                    w: w,
                    h: h,
                    rowOffset: rowRange.lowerBound,
                    spacing: spacing,
                    coordSpace: coordSpace
                )
                .frame(width: w, height: h)
                .opacity(isBeingResized ? 0.25 : 1.0)
                .offset(x: x, y: y)
            }

            // 3. Fixed 1×1 bottom-right Customize / Done cell at `(preset.customizeRow, preset.customizeCol)`
            if includesCustomizeCell {
                fixedCustomizeCell(prefersVerticalStack: cellW < 68 && cellH >= 46)
                    .frame(width: cellW, height: cellH)
                    .offset(
                        x: CGFloat(preset.customizeCol) * (cellW + spacing),
                        y: CGFloat(preset.customizeRow - rowRange.lowerBound) * (cellH + spacing)
                    )
            }

            // 4. Live Control-Center-style drag-to-resize preview overlay
            if let drag = resizeDrag, rowRange.contains(drag.snappedRow) {
                let snapW = cellW * CGFloat(drag.snappedColSpan) + spacing * CGFloat(drag.snappedColSpan - 1)
                let snapH = cellH * CGFloat(drag.snappedRowSpan) + spacing * CGFloat(drag.snappedRowSpan - 1)
                let snapX = CGFloat(drag.snappedCol) * (cellW + spacing)
                let snapY = CGFloat(drag.snappedRow - rowRange.lowerBound) * (cellH + spacing)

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
        .coordinateSpace(name: coordSpace)
        .animation(.spring(response: 0.24, dampingFraction: 0.84), value: preset.widgets)
    }

    // MARK: - Edit Mode Widget Wrapper vs Live Functional Widget

    @ViewBuilder
    private func widgetSlotContent(
        placement: ModularWidgetPlacement,
        preset: ModularPanelPreset,
        cellW: CGFloat,
        cellH: CGFloat,
        w: CGFloat,
        h: CGFloat,
        rowOffset: Int,
        spacing: CGFloat,
        coordSpace: String
    ) -> some View {
        if isCustomizing {
            let isSelected = (selectedWidgetID == placement.id)
            ZStack {
                ModularEditableWidgetBody(
                    placement: placement,
                    deviceType: deviceType,
                    isSelected: isSelected,
                    onTap: {
                        if isSelected {
                            pickerTarget = .replaceWidget(
                                id: placement.id,
                                currentTitle: placement.item.title(for: deviceType),
                                sizeLabel: placement.sizeLabel
                            )
                        } else {
                            selectedWidgetID = placement.id
                        }
                    },
                    onDropWidget: { sourceID in
                        guard sourceID != placement.id else { return }
                        panelStore.updatePreset(id: preset.id, for: deviceType) { p in
                            _ = p.moveOrSwapWidget(id: sourceID, toRow: placement.row, toCol: placement.col)
                        }
                        selectedWidgetID = placement.id
                    }
                )

                // Radar swipe direction pills directly inside the Air Mouse widget during edit mode
                if placement.item == .interactive(.airMouseRadar) {
                    RadarSwipeConfigOverlay(
                        mapping: preset.radarSwipes,
                        deviceType: deviceType
                    ) { direction in
                        activeRadarSwipeDirection = direction
                    }
                    .padding(10)
                }

                // Top-left delete & top-right replace buttons
                VStack {
                    HStack {
                        Button {
                            HapticFeedback.medium()
                            panelStore.updatePreset(id: preset.id, for: deviceType) { p in
                                p.removeWidget(id: placement.id)
                            }
                            if selectedWidgetID == placement.id { selectedWidgetID = nil }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.red.opacity(0.92))
                        }
                        .buttonStyle(.plain)
                        .offset(x: -3, y: -3)

                        Spacer()

                        if isSelected {
                            Button {
                                HapticFeedback.selection()
                                pickerTarget = .replaceWidget(
                                    id: placement.id,
                                    currentTitle: placement.item.title(for: deviceType),
                                    sizeLabel: placement.sizeLabel
                                )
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

                // Bottom-right dedicated curved resize handle `⌟` (sibling outside `.draggable` so zero gesture conflict)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        BlueprintCornerResizeHandle(isProminent: isSelected)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                            .highPriorityGesture(
                                DragGesture(minimumDistance: 2, coordinateSpace: .named(coordSpace))
                                    .onChanged { value in
                                        selectedWidgetID = placement.id
                                        let rawW = max(cellW * CGFloat(placement.item.minColSpan) * 0.7, w + value.translation.width)
                                        let rawH = max(cellH * CGFloat(placement.item.minRowSpan) * 0.7, h + value.translation.height)
                                        let desiredCols = max(min(preset.gridColumns, placement.item.minColSpan), min(
                                            preset.gridColumns,
                                            Int(((rawW + spacing) / (cellW + spacing)).rounded())
                                        ))
                                        let desiredRows = max(min(preset.gridRows, placement.item.minRowSpan), min(
                                            preset.gridRows,
                                            Int(((rawH + spacing) / (cellH + spacing)).rounded())
                                        ))

                                        guard let resolved = preset.resolvedResizeRect(
                                            id: placement.id,
                                            colSpan: desiredCols,
                                            rowSpan: desiredRows
                                        ) else { return }

                                        if let prev = resizeDrag,
                                           (prev.snappedColSpan != resolved.colSpan || prev.snappedRowSpan != resolved.rowSpan) {
                                            HapticFeedback.selection()
                                        } else if resizeDrag == nil {
                                            HapticFeedback.light()
                                        }

                                        let maxW = cellW * CGFloat(preset.gridColumns - resolved.col)
                                            + spacing * CGFloat(preset.gridColumns - resolved.col - 1)
                                        let maxH = cellH * CGFloat(preset.gridRows - resolved.row)
                                            + spacing * CGFloat(preset.gridRows - resolved.row - 1)

                                        resizeDrag = ModularResizeDragState(
                                            widgetID: placement.id,
                                            title: placement.item.title(for: deviceType),
                                            snappedRow: resolved.row,
                                            snappedCol: resolved.col,
                                            snappedColSpan: resolved.colSpan,
                                            snappedRowSpan: resolved.rowSpan,
                                            originX: CGFloat(resolved.col) * (cellW + spacing),
                                            originY: CGFloat(resolved.row - rowOffset) * (cellH + spacing),
                                            liveWidth: min(maxW, rawW),
                                            liveHeight: min(maxH, rawH)
                                        )
                                    }
                                    .onEnded { _ in
                                        guard let finalDrag = resizeDrag else { return }
                                        resizeDrag = nil
                                        HapticFeedback.medium()
                                        panelStore.updatePreset(id: preset.id, for: deviceType) { p in
                                            _ = p.resizeWidget(
                                                id: finalDrag.widgetID,
                                                colSpan: finalDrag.snappedColSpan,
                                                rowSpan: finalDrag.snappedRowSpan
                                            )
                                        }
                                    }
                            )
                    }
                }
            }
        } else {
            liveWidgetView(placement: placement, preset: preset, pixelWidth: w, pixelHeight: h)
        }
    }

    // MARK: - Live Functional Component Renderers

    @ViewBuilder
    private func liveWidgetView(
        placement: ModularWidgetPlacement,
        preset: ModularPanelPreset,
        pixelWidth: CGFloat,
        pixelHeight: CGFloat
    ) -> some View {
        let isLarge = (placement.colSpan >= 2 || placement.rowSpan >= 2)
        let stackVertically = (pixelWidth < 68 && pixelHeight >= 46)
            || (pixelWidth < 114 && pixelHeight >= 56 && placement.item == .module(.fullKeyboard))
        switch placement.item {
        case .interactive(let widget):
            liveInteractiveWidget(widget, preset: preset, isLarge: isLarge, pixelHeight: pixelHeight)

        case .module(let module):
            liveFeatureModuleWidget(module, placement: placement, isLarge: isLarge, prefersVerticalStack: stackVertically)

        case .presenter(let action):
            livePresenterWidget(action, placement: placement, isLarge: isLarge)

        case .subpanel(let def):
            CustomizableShortcutChip(
                title: def.localizedTitle,
                icon: "square.grid.2x2.fill",
                isLargeTile: isLarge,
                prefersVerticalStack: stackVertically,
                isActive: activeSubpanelID == placement.id,
                onTap: {
                    HapticFeedback.selection()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                        activeSubpanelID = (activeSubpanelID == placement.id) ? nil : placement.id
                    }
                },
                onLongPressCustomize: {
                    enterCustomization()
                }
            )

        case .gamepad(let console):
            // Full-screen console components render directly via GamepadSurfaceView when not editing.
            VStack(spacing: 8) {
                Image(systemName: console.systemImage)
                    .font(.largeTitle)
                    .foregroundStyle(.green)
                Text(console.title)
                    .font(.headline.weight(.bold))
                Text(console.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(uiColor: .secondarySystemBackground)))

        case .plainKey, .plainModifier, .plainFn:
            if let holdAction = placement.item.holdAction(for: deviceType) {
                PhysicalHoldActionChip(
                    title: placement.item.title(for: deviceType),
                    icon: placement.item.systemImage(for: deviceType),
                    action: holdAction,
                    isLargeTile: isLarge,
                    prefersVerticalStack: stackVertically
                )
            }

        case .shortcut, .media:
            if let holdAction = placement.item.holdAction(for: deviceType) {
                let feedbackText: String = {
                    if case .shortcut(let shortcutAction) = placement.item {
                        return shortcutAction.feedbackLabel(for: deviceType)
                    }
                    return placement.item.title(for: deviceType)
                }()
                PhysicalHoldActionChip(
                    title: placement.item.title(for: deviceType),
                    icon: placement.item.systemImage(for: deviceType),
                    action: holdAction,
                    isLargeTile: isLarge,
                    prefersVerticalStack: stackVertically,
                    usesSecondarySurface: true,
                    onPressDown: { showFeedback(feedbackText) }
                )
            } else {
                // Stateful iPadOS App Switcher keeps Command held across trackpad swipes until confirmed.
                CustomizableShortcutChip(
                    title: placement.item.title(for: deviceType),
                    icon: placement.item.systemImage(for: deviceType),
                    isLargeTile: isLarge,
                    prefersVerticalStack: stackVertically,
                    isActive: controller.isTaskSwitcherActive,
                    onTap: {
                        if let legacy = placement.item.asLegacyComboBarItem,
                           let fb = ComboSurfaceActionHelper.executeComboBarItem(
                            legacy,
                            deviceType: deviceType,
                            controller: controller,
                            onOpenKeyboard: { openFullKeyboard() }
                           ) {
                            showFeedback(fb)
                        }
                    },
                    onLongPressCustomize: {
                        selectedWidgetID = placement.id
                        enterCustomization()
                    }
                )
            }
        }
    }

    // MARK: - Expanded Subpanel Overlay (Depth-1 Pure-BLE Subpanel)

    @ViewBuilder
    private func expandedSubpanelOverlay(
        placement: ModularWidgetPlacement,
        definition: ModularSubpanelDefinition,
        preset: ModularPanelPreset
    ) -> some View {
        let isDark = (colorScheme == .dark)
        GeometryReader { outerGeo in
            let cols = max(2, definition.gridColumns)
            let rows = max(2, definition.gridRows)
            let isWideCanvas = outerGeo.size.width >= 600
            let maxCardW = min(
                outerGeo.size.width - 28,
                isWideCanvas ? (cols >= 6 ? 760 : 680) : outerGeo.size.width - 24
            )
            let maxCardH = min(outerGeo.size.height - 64, outerGeo.size.height * 0.82)
            let innerPad: CGFloat = 14
            let gap: CGFloat = 8
            let headerH: CGFloat = 46
            let availableW = max(120, maxCardW - innerPad * 2)
            let cellW = (availableW - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let idealCellH = min(
                max(cellW * (cols >= 7 ? 1.05 : 0.96), isWideCanvas ? 72 : 58),
                isWideCanvas ? 104 : 82
            )
            let desiredGridH = idealCellH * CGFloat(rows) + gap * CGFloat(rows - 1)
            let gridH = min(max(150, desiredGridH), max(150, maxCardH - headerH - innerPad * 2))

            ZStack {
                Color.black.opacity(isDark ? 0.56 : 0.36)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        HapticFeedback.light()
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                            activeSubpanelID = nil
                        }
                    }

                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.indigo)
                        Text(definition.localizedTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text("\(cols)×\(rows)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.indigo.opacity(0.16)))
                            .foregroundStyle(.indigo)

                        Spacer(minLength: 6)

                        Button {
                            HapticFeedback.light()
                            withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                                activeSubpanelID = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(height: headerH)
                    .padding(.horizontal, innerPad)

                    Divider()

                    GeometryReader { gridGeo in
                        let stepW = (gridGeo.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
                        let stepH = (gridGeo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
                        ZStack(alignment: .topLeading) {
                            ForEach(definition.widgets) { child in
                                let w = max(24, stepW * CGFloat(child.colSpan) + gap * CGFloat(max(0, child.colSpan - 1)))
                                let h = max(24, stepH * CGFloat(child.rowSpan) + gap * CGFloat(max(0, child.rowSpan - 1)))
                                let x = CGFloat(child.col) * (stepW + gap)
                                let y = CGFloat(child.row) * (stepH + gap)
                                liveWidgetView(placement: child, preset: preset, pixelWidth: w, pixelHeight: h)
                                    .frame(width: w, height: h)
                                    .offset(x: x, y: y)
                            }
                        }
                    }
                    .frame(height: gridH)
                    .padding(innerPad)
                }
                .frame(width: maxCardW)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.regularMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.indigo.opacity(isDark ? 0.42 : 0.24), lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(isDark ? 0.52 : 0.22), radius: 24, y: 12)
            }
        }
    }

    @ViewBuilder
    private func liveInteractiveWidget(
        _ widget: ModularInteractiveWidget,
        preset: ModularPanelPreset,
        isLarge: Bool,
        pixelHeight: CGFloat
    ) -> some View {
        switch widget {
        case .trackpad:
            modularTrackpadWidget(pixelHeight: pixelHeight)

        case .airMouseRadar:
            unifiedAirMouseControlModule(preset: preset, pixelHeight: pixelHeight)

        case .tapticDial:
            TapticDialView(deviceType: deviceType)

        case .mouseLeft:
            AirMousePhysicalButton(
                title: AppL10n.tr("左键"),
                icon: pixelHeight >= 76 ? "cursorarrow.click" : nil,
                isActive: isLeftMouseActive
            ) { pressed in
                HapticFeedback.light()
                if controller.isTaskSwitcherActive {
                    if !pressed {
                        controller.confirmTaskSwitcher()
                        showFeedback(AppL10n.tr("✓ 已进入选中应用"))
                    }
                } else {
                    routeMouseButton(.left, pressed: pressed)
                }
            }

        case .mouseMiddleWheel:
            AirMouseMiddleWheelPad(
                scrollSensitivity: scrollSensitivity,
                naturalScrolling: naturalScrolling,
                highResolutionScroll: deviceType.usesHighResolutionScroll,
                compact: pixelHeight < 76,
                fillsWidth: true,
                isMiddleActive: isMiddleMouseActive,
                onMiddlePressChange: { pressed in
                    HapticFeedback.light()
                    routeMouseButton(.middle, pressed: pressed)
                },
                onMiddleClick: {
                    HapticFeedback.light()
                    routeMouseClick(.middle)
                },
                onContinuousScroll: { vertical in
                    controller.scrollContinuous(horizontal: 0, vertical: vertical)
                },
                onScrollEnd: {
                    controller.resetPointerAccumulators()
                }
            )

        case .mouseRight:
            AirMousePhysicalButton(
                title: AppL10n.tr("右键"),
                icon: pixelHeight >= 76 ? "cursorarrow.click.2" : nil,
                isActive: isRightMouseActive
            ) { pressed in
                HapticFeedback.light()
                routeMouseButton(.right, pressed: pressed)
            }
        }
    }

    // MARK: - Unified Air Mouse Radar + Built-In 4-Button Control Bar Module

    private func unifiedAirMouseControlModule(preset: ModularPanelPreset, pixelHeight: CGFloat) -> some View {
        let barHeight: CGFloat = pixelHeight < 175 ? 30 : 34
        return VStack(spacing: 6) {
            AirMouseRadarCard(
                telemetry: motion.telemetry,
                trackingMode: airMouseTrackingMode,
                horizontalFOV: horizontalFOV,
                relativeSensitivity: relativeSensitivity,
                status: motion.status,
                laserColor: airMouseStatusColor,
                borderColor: airMouseRadarBorderColor,
                footerIcon: airMouseFooterIcon,
                footerHint: airMouseFooterHint,
                footerColor: airMouseFooterColor,
                gestureFeedback: nil,
                swipeMapping: preset.radarSwipes,
                deviceType: deviceType,
                onRecenter: { motion.recenterNow() },
                onTouchDown: { motion.notifyButtonTouchDown() },
                onClick: { button in
                    HapticFeedback.light()
                    if button == .left && controller.isTaskSwitcherActive {
                        controller.confirmTaskSwitcher()
                        showFeedback(AppL10n.tr("✓ 已进入选中应用"))
                    } else {
                        routeMouseClick(button)
                    }
                },
                onSwipeDirection: { direction in
                    let action = preset.radarSwipes[direction]
                    guard action != .none else { return }
                    HapticFeedback.medium()
                    if let fb = ComboSurfaceActionHelper.executeRadarSwipeAction(
                        action,
                        deviceType: deviceType,
                        controller: controller,
                        onRecenter: { motion.recenterNow() },
                        onOpenKeyboard: { openFullKeyboard() }
                    ) {
                        showFeedback(fb)
                    }
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Integrated 4-button Air Mouse control strip docked directly inside the Air Mouse module
            HStack(spacing: 6) {
                Button {
                    HapticFeedback.selection()
                    isAirMouseUserPaused.toggle()
                    motion.setUserPaused(isAirMouseUserPaused)
                    showFeedback(isAirMouseUserPaused ? AppL10n.tr("空鼠已暂停") : AppL10n.tr("空鼠已恢复"))
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: isAirMouseUserPaused ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(isAirMouseUserPaused ? AppL10n.tr("已暂停") : AppL10n.tr("追踪开"))
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isAirMouseUserPaused ? Color.orange.opacity(0.22) : Color.cyan.opacity(0.20))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder((isAirMouseUserPaused ? Color.orange : Color.cyan).opacity(0.45), lineWidth: 0.9)
                    )
                    .foregroundStyle(isAirMouseUserPaused ? Color.orange : Color.cyan)
                }
                .buttonStyle(.plain)

                AirMouseHoldChip(
                    title: holdToAim
                        ? (isHoldAimPressed ? AppL10n.tr("瞄准中") : AppL10n.tr("按住移动"))
                        : (isClutchHeld ? AppL10n.tr("已暂停") : AppL10n.tr("按住暂停")),
                    icon: holdToAim ? "hand.point.up.left.fill" : "hand.raised.fill",
                    height: barHeight,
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
                .layoutPriority(1.2)

                Button {
                    HapticFeedback.light()
                    motion.recenterNow()
                    showFeedback(AppL10n.tr("◎ 空鼠已回中"))
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "scope")
                            .font(.system(size: 11, weight: .semibold))
                        Text("回中")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color(uiColor: .separator).opacity(0.32), lineWidth: 0.8)
                    )
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)

                Button {
                    HapticFeedback.selection()
                    isTuningSheetPresented = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .semibold))
                        Text("调参")
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color(uiColor: .separator).opacity(0.32), lineWidth: 0.8)
                    )
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .frame(height: barHeight)
        }
    }

    // MARK: - Live Presentation Clicker Widgets (PPT / Keynote / Slides)

    @ViewBuilder
    private func livePresenterWidget(
        _ action: ModularPresenterAction,
        placement: ModularWidgetPlacement,
        isLarge: Bool
    ) -> some View {
        let radius: CGFloat = isLarge ? 18 : 11
        let isPrimaryNext = (action == .nextSlide)
        let isLargeSlideCard = (action == .previousSlide || action == .nextSlide) && (placement.rowSpan >= 2 || placement.colSpan >= 2)
        let holdAction = action.holdAction(for: deviceType)
        let feedback = action.feedbackLabel(for: deviceType)

        HIDHoldActionTouchView(
            action: holdAction,
            hapticStyle: (action == .nextSlide || action == .startPresentation) ? .medium : .light,
            onPressDown: { showFeedback(feedback) }
        ) { isPressed in
            Group {
                if isLargeSlideCard {
                    VStack(spacing: 8) {
                        Image(systemName: action.systemImage)
                            .font(.system(size: isPrimaryNext ? 34 : 26, weight: .bold))
                        Text(action.title)
                            .font(isPrimaryNext ? .title3.weight(.bold) : .headline.weight(.semibold))
                            .lineLimit(1)
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: action.systemImage)
                            .font(.system(size: isLarge ? 15 : 12, weight: .semibold))
                            .foregroundStyle((isPrimaryNext || isPressed) ? .white : presenterTint(action))
                        Text(action.title)
                            .font(isLarge ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        isPrimaryNext
                            ? AnyShapeStyle(LinearGradient(colors: isPressed ? [.orange.opacity(0.82), .orange.opacity(0.68)] : [.orange, .orange.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(isPressed ? presenterTint(action) : Color(uiColor: .secondarySystemBackground))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        (isPrimaryNext || isPressed) ? Color.white.opacity(0.22) : presenterTint(action).opacity(0.32),
                        lineWidth: (isPrimaryNext || isPressed) ? 1 : 0.9
                    )
            )
            .foregroundStyle((isPrimaryNext || isPressed) ? .white : .primary)
            .scaleEffect(isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(action.title)
    }

    private func presenterTint(_ action: ModularPresenterAction) -> Color {
        switch action {
        case .previousSlide, .nextSlide: return .orange
        case .startPresentation: return .indigo
        case .blackScreen: return .secondary
        case .exitPresentation: return .red
        }
    }

    @ViewBuilder
    private func liveFeatureModuleWidget(
        _ module: ModularFeatureModule,
        placement: ModularWidgetPlacement,
        isLarge: Bool,
        prefersVerticalStack: Bool
    ) -> some View {
        switch module {
        case .fullKeyboard:
            CustomizableShortcutChip(
                title: AppL10n.tr("全功能键盘"),
                icon: "keyboard",
                isLargeTile: isLarge,
                prefersVerticalStack: prefersVerticalStack,
                isActive: true,
                activeColor: .accentColor,
                onTap: { openFullKeyboard() },
                onLongPressCustomize: {
                    selectedWidgetID = placement.id
                    enterCustomization()
                }
            )

        case .quickShortcutsMenu:
            quickShortcutsMenuWidgetTile(
                placement: placement,
                isLarge: isLarge,
                prefersVerticalStack: prefersVerticalStack
            )

        case .openDevices:
            CustomizableShortcutChip(
                title: module.title,
                icon: module.systemImage,
                isLargeTile: isLarge,
                prefersVerticalStack: prefersVerticalStack,
                idleIconColor: .purple,
                onTap: { onTriggerFeatureModule(module) },
                onLongPressCustomize: {
                    selectedWidgetID = placement.id
                    enterCustomization()
                }
            )
        }
    }

    private func quickShortcutsMenuWidgetTile(
        placement: ModularWidgetPlacement,
        isLarge: Bool,
        prefersVerticalStack: Bool
    ) -> some View {
        CustomizableShortcutChip(
            title: isLarge ? AppL10n.tr("全部功能") : AppL10n.tr("快捷"),
            icon: "bolt.fill",
            isLargeTile: isLarge,
            prefersVerticalStack: prefersVerticalStack,
            idleIconColor: .orange,
            onTap: {
                isAllActionsDrawerPresented = true
            },
            onLongPressCustomize: {
                selectedWidgetID = placement.id
                enterCustomization()
            }
        )
    }

    // MARK: - Elevated Magic Trackpad Widget + Zero-Device First-Run Onboarding Card

    private var shouldShowZeroDeviceOnboarding: Bool {
        controller.unifiedHosts.isEmpty
            && !controller.hasActiveHost
            && !isCustomizing
            && !dismissedOnboardingCard
    }

    private func modularTrackpadWidget(pixelHeight: CGFloat) -> some View {
        let isHighlighted = isThreeFingerDragging || isDragLockedActive || controller.isTaskSwitcherActive
        let showFullOnboarding = shouldShowZeroDeviceOnboarding && pixelHeight >= 195
        let showCompactOnboarding = shouldShowZeroDeviceOnboarding && !showFullOnboarding
        return ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(
                            isHighlighted ? Color.accentColor : Color(uiColor: .separator).opacity(0.32),
                            lineWidth: isHighlighted ? 2 : 0.9
                        )
                )
                .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)

            if !shouldShowZeroDeviceOnboarding {
                VStack(spacing: 6) {
                    Image(systemName: controller.isTaskSwitcherActive ? "square.stack.fill" : (isThreeFingerDragging ? "hand.draw.fill" : "hand.point.up.left"))
                        .font(.system(size: pixelHeight < 140 ? 22 : 28, weight: .ultraLight))
                        .foregroundStyle(isHighlighted ? Color.accentColor : Color.secondary.opacity(0.42))

                    Text(trackpadHintText)
                        .font(.caption2)
                        .foregroundStyle(isHighlighted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.secondary.opacity(0.75)))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 16)
                }
                .allowsHitTesting(false)
            }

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
                onScroll: { h, v in
                    controller.scrollContinuous(horizontal: h, vertical: v)
                },
                onLeftClick: {
                    HapticFeedback.light()
                    if controller.isTaskSwitcherActive {
                        controller.confirmTaskSwitcher()
                        showFeedback(AppL10n.tr("✓ 已进入选中应用"))
                    } else {
                        routeMouseClick(.left)
                    }
                },
                onRightClick: {
                    HapticFeedback.light()
                    routeMouseClick(.right)
                },
                onTapDragChange: { dragging in
                    HapticFeedback.light()
                    routeMouseButton(.left, pressed: dragging)
                },
                onThreeFingerDragChange: { dragging in
                    isThreeFingerDragging = dragging
                    if dragging {
                        HapticFeedback.light()
                        routeMouseButton(.left, pressed: true)
                    } else if !isDragLockedActive {
                        routeMouseButton(.left, pressed: false)
                    }
                },
                onMultiFingerSwipe: { direction in
                    let fb = ComboSurfaceActionHelper.handleMultiFingerSwipe(
                        direction,
                        deviceType: deviceType,
                        naturalScrolling: naturalScrolling,
                        controller: controller
                    )
                    showFeedback(fb)
                },
                onPinchZoom: { step in
                    if let fb = ComboSurfaceActionHelper.handlePinchZoom(
                        step,
                        deviceType: deviceType,
                        controller: controller
                    ) {
                        showFeedback(fb)
                    }
                },
                onTaskSwitcherStep: { steps in
                    let backward = steps < 0
                    for _ in 0..<abs(steps) {
                        HapticFeedback.selection()
                        controller.triggerOrStepTaskSwitcher(backward: backward)
                    }
                    showFeedback(backward ? AppL10n.tr("← 上一个应用") : AppL10n.tr("→ 下一个应用"))
                },
                onGestureEnd: {
                    controller.resetPointerAccumulators()
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            if showFullOnboarding {
                zeroDeviceOnboardingCard
                    .padding(14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if showCompactOnboarding {
                Button {
                    HapticFeedback.selection()
                    onTriggerFeatureModule(.openDevices)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.caption.weight(.semibold))
                        Text("轻点连接蓝牙设备")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var zeroDeviceOnboardingCard: some View {
        let targets: [HostDeviceType] = [.macOS, .windows, .iPadOS, .androidTablet]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("3 步快速连接你的设备", systemImage: "dot.radiowaves.left.and.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Spacer()
                Button("跳过") {
                    withAnimation(.easeOut(duration: 0.18)) {
                        dismissedOnboardingCard = true
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(targets) { type in
                    let selected = (deviceType == type)
                    Button {
                        HapticFeedback.selection()
                        shortcutPlatformRaw = type.rawValue
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: type.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                            Text(type.shortName)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background(
                            Capsule()
                                .fill(selected ? Color.accentColor : Color(uiColor: .tertiarySystemFill))
                        )
                        .foregroundStyle(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(controller.isDiscoverableForNewHost ? Color.green : Color.blue)
                    .frame(width: 7, height: 7)
                Text("在电脑蓝牙设置中搜索「\(controller.peripheral.effectiveAdvertisedName)」即可配对")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Button {
                HapticFeedback.medium()
                if !controller.isDiscoverableForNewHost && controller.bluetoothState == .poweredOn {
                    controller.startDiscoverableForNewHost()
                }
                onTriggerFeatureModule(.openDevices)
            } label: {
                Label("开始蓝牙配对", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.accentColor.gradient))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        )
    }

    private var trackpadHintText: String {
        if controller.isTaskSwitcherActive { return AppL10n.tr("多任务选择中 · 左右滑选应用，轻点进入") }
        if isThreeFingerDragging { return AppL10n.tr("三指拖放中") }
        let zoom = (pinchToZoomEnabled && deviceType.supportsPinchZoom) ? AppL10n.tr("双指滚动/缩放") : AppL10n.tr("双指滚动")
        let swipe = fourFingerGesturesEnabled ? AppL10n.tr(" · 多指切屏") : ""
        return "\(deviceType.shortName) · \(zoom)\(swipe)"
    }

    // MARK: - Fixed 1×1 Bottom-Right Customize Cell

    private func fixedCustomizeCell(prefersVerticalStack: Bool) -> some View {
        Button {
            HapticFeedback.selection()
            if isCustomizing {
                exitCustomization()
            } else {
                enterCustomization()
            }
        } label: {
            Group {
                if prefersVerticalStack {
                    VStack(spacing: 3) {
                        Image(systemName: isCustomizing ? "checkmark" : "slider.horizontal.2.square.on.square")
                            .font(.system(size: 13, weight: .bold))
                        Text(isCustomizing ? AppL10n.tr("完成") : AppL10n.tr("自定义"))
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .padding(.horizontal, 2)
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: isCustomizing ? "checkmark" : "slider.horizontal.2.square.on.square")
                            .font(.caption2.weight(.bold))
                        Text(isCustomizing ? AppL10n.tr("完成") : AppL10n.tr("自定义"))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.74)
                    }
                    .padding(.horizontal, 4)
                }
            }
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
        .accessibilityLabel(isCustomizing ? AppL10n.tr("完成面板自定义") : AppL10n.tr("自定义组件面板"))
    }

    // MARK: - Routing, Lifecycle & Helpers

    private func routeMouseButton(_ button: MouseButtons, pressed: Bool) {
        if currentPreset.requiresAirMouseSensor {
            motion.setButton(button, pressed: pressed)
        } else {
            controller.setMouseButton(button, pressed: pressed)
        }
    }

    private func routeMouseClick(_ button: MouseButtons) {
        if currentPreset.requiresAirMouseSensor {
            motion.clickButton(button)
        } else {
            controller.clickMouse(button)
        }
    }

    private func openFullKeyboard() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isCustomizing = false
            isKeyboardPresented = true
        }
    }

    private func enterCustomization(snapshotOverride: ModularPanelPreset? = nil) {
        isClutchHeld = false
        isHoldAimPressed = false
        motion.setClutchHeld(false)
        motion.setHoldToAimActive(false)
        controller.releaseAllInputs()
        resetTrackpadDragState(releaseMouseButton: true)
        editingSnapshot = snapshotOverride ?? currentPreset
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isCustomizing = true
        }
    }

    private func exitCustomization() {
        editingSnapshot = nil
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isCustomizing = false
        }
    }

    private func cancelCustomization() {
        if let snapshot = editingSnapshot {
            panelStore.restorePreset(snapshot, for: deviceType)
            showFeedback(AppL10n.tr("已取消本次修改"))
        }
        editingSnapshot = nil
        selectedWidgetID = nil
        resizeDrag = nil
        pickerTarget = nil
        activeRadarSwipeDirection = nil
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            isCustomizing = false
        }
    }

    private func resetTrackpadDragState(releaseMouseButton: Bool) {
        trackpadResetToken &+= 1
        if isThreeFingerDragging {
            isThreeFingerDragging = false
            if releaseMouseButton && !isDragLockedActive {
                routeMouseButton(.left, pressed: false)
            }
        }
    }

    private func applyPickedComponent(_ item: ModularPanelItem, to target: ModularPickerTarget) {
        panelStore.updatePreset(id: currentPreset.id, for: deviceType) { preset in
            switch target {
            case .replaceWidget(let id, _, _):
                _ = preset.replaceItem(of: id, with: item)
            case .insertAtEmptyCell(let row, let col):
                if let insertedID = preset.insert(item, atRow: row, col: col) {
                    selectedWidgetID = insertedID
                }
            }
        }
    }

    private func syncAirMouseConfiguration() {
        motion.configure(
            mode: airMouseTrackingMode,
            horizontalFOVDegrees: horizontalFOV,
            relativeSensitivity: relativeSensitivity,
            smoothingStrength: smoothing,
            shakeToRecenterEnabled: shakeRecenter,
            holdToAimEnabled: holdToAim
        )
    }

    private func syncAirMouseLifecycle() {
        syncAirMouseConfiguration()
        let needsSensor = currentPreset.requiresAirMouseSensor && scenePhase == .active
        if needsSensor {
            motion.setTypingPaused(isKeyboardPresented || isCustomizing || isAllActionsDrawerPresented)
            if !motion.isRunning {
                motion.start()
            }
        } else if motion.isRunning {
            motion.stop()
        }
    }

    private func syncOrientationLock() {
        AppOrientationDelegate.apply(orientationLock: currentPreset.enforcedOrientationLock)
    }

    private func gamepadPreset(for console: ModularGamepadWidget) -> GamepadPreset {
        switch console {
        case .xboxController: return .xbox
        case .switchJoyConController: return .nintendoSwitch
        case .joyConLeftController: return .joyConLeft
        case .joyConRightController: return .joyConRight
        case .pspController: return .psp
        }
    }

    private func evaluateAutoPresetRecommendation(for hostID: UUID) {
        guard let detected = controller.hostDeviceType(for: hostID),
              detected == .iPadOS || detected == .androidTablet || detected == .androidTV else {
            return
        }

        let key = "\(hostID.uuidString):\(detected.rawValue)"
        let storeKey = "settings.autoRecommendedHostPresetKeys.v1"
        var seen = Set(UserDefaults.standard.stringArray(forKey: storeKey) ?? [])
        guard !seen.contains(key) else { return }

        // Respect active editing, user custom panels, and full-screen gamepads.
        guard !isCustomizing,
              currentPreset.isBuiltIn,
              currentPreset.fullScreenGamepadConsole == nil else {
            return
        }

        let recommendedID = ModularPanelPreset.recommendedBuiltInPresetID(for: detected)
        seen.insert(key)
        UserDefaults.standard.set(Array(seen), forKey: storeKey)

        guard activePresetID != recommendedID else { return }
        let previousID = activePresetID
        let targetPreset = panelStore.preset(id: recommendedID, for: detected)
        onSelectPreset(recommendedID)
        showFeedback(AppL10n.tr("已为你切换至「%@」", "\(targetPreset.name)"), actionLabel: AppL10n.tr("切回原面板")) {
            onSelectPreset(previousID)
        }
    }

    private func showFeedback(
        _ text: String,
        actionLabel: String? = nil,
        action: (() -> Void)? = nil
    ) {
        feedbackTask?.cancel()
        feedbackBanner = text
        feedbackActionLabel = actionLabel
        feedbackAction = action
        let durationNs: UInt64 = action != nil ? 4_500_000_000 : 1_200_000_000
        feedbackTask = Task {
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            feedbackBanner = nil
            feedbackActionLabel = nil
            feedbackAction = nil
        }
    }

    // MARK: - Air Mouse Status Colors & Labels

    private var airMouseStatusColor: Color {
        switch motion.status {
        case .active, .sensorUnavailable: return .cyan
        case .recenteredFlash: return .green
        case .settlingShake, .shakeSuppressed: return .purple
        case .stabilizingClick: return .blue
        case .paused, .holdToAimWaiting: return .orange
        }
    }

    private var airMouseRadarBorderColor: Color {
        switch motion.status {
        case .recenteredFlash: return .green.opacity(0.85)
        case .settlingShake, .shakeSuppressed: return .purple.opacity(0.8)
        default: return colorScheme == .dark ? .white.opacity(0.14) : Color(uiColor: .separator).opacity(0.5)
        }
    }

    private var airMouseFooterIcon: String {
        switch motion.status {
        case .recenteredFlash: return "checkmark.circle.fill"
        case .settlingShake, .shakeSuppressed: return "waveform.path.ecg"
        default: return "hand.draw.fill"
        }
    }

    private var airMouseFooterHint: String {
        switch motion.status {
        case .recenteredFlash:
            return motion.lastRecenterReason == .shake ? AppL10n.tr("晃动校准完成 · 已回中") : AppL10n.tr("参考系已回中")
        case .settlingShake: return AppL10n.tr("对准屏幕中央稳住手部...")
        case .shakeSuppressed: return AppL10n.tr("防甩飞冻结")
        default: return AppL10n.tr("单指左键 · 双指右键 · 四向轻扫")
        }
    }

    private var airMouseFooterColor: Color {
        switch motion.status {
        case .recenteredFlash: return .green
        case .settlingShake, .shakeSuppressed: return .purple
        default: return colorScheme == .dark ? .white.opacity(0.75) : .secondary
        }
    }
}

// MARK: - Edit Mode Tiles & Component Picker Sheet

private struct ModularEmptyCellTile: View {
    let onTapAdd: () -> Void
    let onDropWidget: (UUID) -> Void
    @State private var isTargeted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.22) : Color(uiColor: .secondarySystemBackground).opacity(0.42))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            isTargeted ? Color.accentColor : Color.secondary.opacity(0.30),
                            style: StrokeStyle(lineWidth: isTargeted ? 1.8 : 1, dash: [4, 3])
                        )
                )

            Image(systemName: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.6))
        }
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onTapGesture {
            HapticFeedback.selection()
            onTapAdd()
        }
        .dropDestination(for: String.self) { payloads, _ in
            guard let first = payloads.first,
                  first.hasPrefix("modw:"),
                  let uuid = UUID(uuidString: String(first.dropFirst("modw:".count))) else {
                return false
            }
            HapticFeedback.medium()
            onDropWidget(uuid)
            return true
        } isTargeted: { targeted in
            isTargeted = targeted
        }
    }
}

private struct ModularEditableWidgetBody: View {
    let placement: ModularWidgetPlacement
    let deviceType: HostDeviceType
    let isSelected: Bool
    let onTap: () -> Void
    let onDropWidget: (UUID) -> Void

    @State private var isTargeted = false

    private var tint: Color {
        if placement.item.isInteractiveWidget { return .cyan }
        if placement.item.isCustomModuleItem { return .purple }
        if placement.item.isPresenterItem { return .orange }
        if placement.item.isGamepadWidget { return .green }
        if placement.item.isPlainPhysicalKey { return .teal }
        return .accentColor
    }

    var body: some View {
        let icon = placement.item.systemImage(for: deviceType)
        let title = placement.item.title(for: deviceType)
        let isLarge = (placement.colSpan >= 2 || placement.rowSpan >= 2)
        let radius: CGFloat = isLarge ? 16 : 11
        let isRadar = (placement.item == .interactive(.airMouseRadar))

        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    isTargeted
                        ? Color.accentColor.opacity(0.24)
                        : (isSelected ? tint.opacity(0.16) : tint.opacity(isLarge ? 0.08 : 0.05))
                )
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            isTargeted ? Color.accentColor : (isSelected ? tint : tint.opacity(0.42)),
                            lineWidth: (isTargeted || isSelected) ? 2 : 1
                        )
                )

            if !isRadar {
                VStack(spacing: isLarge ? 4 : 2) {
                    HStack(spacing: isLarge ? 6 : 3) {
                        if !icon.isEmpty {
                            Image(systemName: icon)
                                .font(.system(size: isLarge ? 16 : 11, weight: .semibold))
                                .foregroundStyle(tint)
                        }
                        Text(title)
                            .font(isLarge ? .subheadline.weight(.bold) : .caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .foregroundStyle(.primary)
                    }
                    if isLarge || isSelected {
                        Text(isSelected ? AppL10n.tr("点按换组件 · %@", "\(placement.sizeLabel)") : placement.sizeLabel)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(isSelected ? tint : .secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
            } else {
                VStack {
                    HStack {
                        Label("空中飞鼠 · \(placement.sizeLabel)", systemImage: "scope")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.cyan)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.cyan.opacity(0.16)))
                        Spacer()
                    }
                    .padding(.top, 6)
                    .padding(.leading, 18)
                    Spacer()
                }
            }
        }
        .scaleEffect(isTargeted ? 1.03 : 1.0)
        .animation(.spring(response: 0.20, dampingFraction: 0.78), value: isTargeted)
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onTapGesture {
            HapticFeedback.selection()
            onTap()
        }
        .draggable("modw:\(placement.id.uuidString)") {
            HStack(spacing: 5) {
                if !icon.isEmpty {
                    Image(systemName: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)
                }
                Text("\(title) \(placement.sizeLabel)")
                    .font(.caption.weight(.bold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint, lineWidth: 1.4))
        }
        .dropDestination(for: String.self) { payloads, _ in
            guard let first = payloads.first,
                  first.hasPrefix("modw:"),
                  let uuid = UUID(uuidString: String(first.dropFirst("modw:".count))) else {
                return false
            }
            guard uuid != placement.id else { return false }
            HapticFeedback.medium()
            onDropWidget(uuid)
            return true
        } isTargeted: { targeted in
            isTargeted = targeted
        }
    }
}

private struct ModularComponentPickerSheet: View {
    let target: ModularPickerTarget
    let deviceType: HostDeviceType
    let onPick: (ModularPanelItem) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCategory: ModularComponentCategory = .interactive
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)

    private var headerTitle: String {
        switch target {
        case .insertAtEmptyCell(let r, let c):
            return AppL10n.tr("添加组件到第 %@ 行第 %@ 列", "\(r + 1)", "\(c + 1)")
        case .replaceWidget(_, let title, let size):
            return AppL10n.tr("替换「%@」（%@）", "\(title)", "\(size)")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(ModularComponentCategory.allCases) { category in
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
                    ForEach(ModularComponentCategory.allCases) { category in
                        ScrollView(.vertical, showsIndicators: true) {
                            let sections = ModularComponentCatalog.sections(in: category)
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
                                            componentTile(item)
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

    private func categoryTint(_ category: ModularComponentCategory) -> Color {
        switch category {
        case .interactive: return .cyan
        case .customModules: return .purple
        case .editingShortcuts: return .blue
        case .browserShortcuts: return .indigo
        case .systemShortcuts: return .orange
        case .mediaAndPresenter: return .pink
        case .controlAndFunctionKeys, .lettersAndSymbols: return .teal
        case .gamepad: return .green
        }
    }

    private func componentTile(_ item: ModularPanelItem) -> some View {
        let icon = item.systemImage(for: deviceType)
        let title = item.title(for: deviceType)
        let subtitle = item.subtitle(for: deviceType)
        let tint: Color = {
            if item.isInteractiveWidget { return .cyan }
            if item.isCustomModuleItem { return .purple }
            if item.isPresenterItem { return .orange }
            if item.isGamepadWidget { return .green }
            if item.isPlainPhysicalKey { return .teal }
            return .accentColor
        }()

        return Button {
            HapticFeedback.medium()
            onPick(item)
            dismiss()
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    if !icon.isEmpty {
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    Text(title)
                        .font(icon.isEmpty ? .subheadline.weight(.bold) : .caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .foregroundStyle(.primary)
                }

                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tint.opacity(0.9))
                    .lineLimit(1)

                if item.defaultColSpan > 1 || item.defaultRowSpan > 1 {
                    let hasMinConstraint = item.minColSpan > 1 || item.minRowSpan > 1
                    Text(hasMinConstraint
                         ? AppL10n.tr("最小 %@×%@ · 默认 %@×%@", "\(item.minColSpan)", "\(item.minRowSpan)", "\(item.defaultColSpan)", "\(item.defaultRowSpan)")
                         : AppL10n.tr("默认 %@×%@", "\(item.defaultColSpan)", "\(item.defaultRowSpan)"))
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct AirMouseTuningSheet: View {
    let trackingMode: AirMouseTrackingMode
    @Binding var horizontalFOV: Double
    @Binding var relativeSensitivity: Double
    @Binding var smoothing: Double
    @Binding var shakeRecenter: Bool
    @Binding var holdToAim: Bool
    @Environment(\.dismiss) private var dismiss

    private var smoothingLabel: String {
        if smoothing < 0.25 { return AppL10n.tr("极速跟手") }
        if smoothing < 0.85 { return AppL10n.tr("轻度平滑") }
        if smoothing <= 1.35 { return AppL10n.tr("均衡（推荐）") }
        return AppL10n.tr("超稳抗抖")
    }

    var body: some View {
        NavigationStack {
            Form {
                if trackingMode == .absoluteRaycast {
                    Section("指向视场角（摆臂幅度）") {
                        HStack {
                            Text("水平视角")
                            Spacer()
                            Text("±\(Int((horizontalFOV * 0.5).rounded()))°")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $horizontalFOV, in: AppSettingsDefault.airMouseHorizontalFOVRange, step: 2)
                    }
                } else {
                    Section("相对空鼠灵敏度") {
                        HStack {
                            Text("灵敏度倍率")
                            Spacer()
                            Text(String(format: "%.1fx", relativeSensitivity))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $relativeSensitivity, in: AppSettingsDefault.airMouseRelativeSensitivityRange, step: 0.1)
                    }
                }

                Section("防手抖平滑与手势") {
                    HStack {
                        Text("1€ 防手抖平滑")
                        Spacer()
                        Text(smoothingLabel).foregroundStyle(.secondary)
                    }
                    Slider(value: $smoothing, in: AppSettingsDefault.airMouseSmoothingRange, step: 0.1)

                    Toggle("大幅晃动自动回中", isOn: $shakeRecenter)
                    Toggle("按住才移动光标", isOn: $holdToAim)
                }
            }
            .navigationTitle("空中飞鼠调参")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Near-Full-Screen All-Actions Lightning Drawer

private enum AllActionsDrawerSection: String, CaseIterable, Identifiable {
    case all
    case featureModules
    case editingShortcuts
    case browserShortcuts
    case systemShortcuts
    case mediaAndPresenter
    case controlAndFunctionKeys
    case lettersAndSymbols
    case gamepad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return AppL10n.tr("全部")
        case .featureModules: return AppL10n.tr("功能模块")
        case .editingShortcuts: return AppL10n.tr("编辑缩放")
        case .browserShortcuts: return AppL10n.tr("浏览标签")
        case .systemShortcuts: return AppL10n.tr("系统窗口")
        case .mediaAndPresenter: return AppL10n.tr("媒体演示")
        case .controlAndFunctionKeys: return AppL10n.tr("控制与F键")
        case .lettersAndSymbols: return AppL10n.tr("字母符号")
        case .gamepad: return AppL10n.tr("手柄按键")
        }
    }

    var tint: Color {
        switch self {
        case .all: return .accentColor
        case .featureModules: return .purple
        case .editingShortcuts: return .blue
        case .browserShortcuts: return .indigo
        case .systemShortcuts: return .orange
        case .mediaAndPresenter: return .pink
        case .controlAndFunctionKeys, .lettersAndSymbols: return .teal
        case .gamepad: return .green
        }
    }
}

private enum DrawerGamepadTapKey: String, CaseIterable {
    case buttonA, buttonB, buttonX, buttonY
    case leftShoulder, rightShoulder, leftTrigger, rightTrigger
    case buttonL3, buttonR3, buttonSelect, buttonStart
    case buttonHome, buttonShare, gyroAimToggle

    var title: String {
        switch self {
        case .buttonA: return AppL10n.tr("A 键")
        case .buttonB: return AppL10n.tr("B 键")
        case .buttonX: return AppL10n.tr("X 键")
        case .buttonY: return AppL10n.tr("Y 键")
        case .leftShoulder: return "LB / L"
        case .rightShoulder: return "RB / R"
        case .leftTrigger: return "LT / ZL"
        case .rightTrigger: return "RT / ZR"
        case .buttonL3: return "L3"
        case .buttonR3: return "R3"
        case .buttonSelect: return "View / -"
        case .buttonStart: return "Menu / +"
        case .buttonHome: return "Home"
        case .buttonShare: return AppL10n.tr("截图键")
        case .gyroAimToggle: return AppL10n.tr("体感瞄准")
        }
    }

    var systemImage: String {
        switch self {
        case .buttonA: return "a.circle.fill"
        case .buttonB: return "b.circle.fill"
        case .buttonX: return "x.circle.fill"
        case .buttonY: return "y.circle.fill"
        case .leftShoulder: return "lb.rectangle.roundedbottom.fill"
        case .rightShoulder: return "rb.rectangle.roundedbottom.fill"
        case .leftTrigger: return "lt.rectangle.roundedtop.fill"
        case .rightTrigger: return "rt.rectangle.roundedtop.fill"
        case .buttonL3: return "l.joystick.press.down.fill"
        case .buttonR3: return "r.joystick.press.down.fill"
        case .buttonSelect: return "minus.circle"
        case .buttonStart: return "plus.circle"
        case .buttonHome: return "house.circle.fill"
        case .buttonShare: return "square.and.arrow.up"
        case .gyroAimToggle: return "gyroscope"
        }
    }
}

private struct ModularAllActionsDrawer: View {
    let deviceType: HostDeviceType
    @Binding var gamepadMotionModeRaw: String
    let onOpenKeyboard: () -> Void
    let onTriggerFeatureModule: (ModularFeatureModule, Bool) -> Void

    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSection: AllActionsDrawerSection = .all
    @State private var searchText = ""
    @State private var autoDismissOnAction = false
    @State private var drawerToast: String?
    @State private var drawerToastTask: Task<Void, Never>?
    @State private var proHookTarget: (slide: ProUpgradeSlide, title: String)?

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
    private let wideGridColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let compactKeyColumns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 6)

    private var normalizedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func matchesSearch(_ texts: String...) -> Bool {
        guard !normalizedQuery.isEmpty else { return true }
        return texts.contains { $0.lowercased().contains(normalizedQuery) }
    }

    private var featureModules: [ModularFeatureModule] {
        let excluded: Set<ModularFeatureModule> = [.quickShortcutsMenu]
        return ModularFeatureModule.allCases.filter {
            !excluded.contains($0) && matchesSearch($0.title, $0.subtitle)
        }
    }

    private func filteredShortcuts(in group: ComboShortcutGroup) -> [ModularPanelItem] {
        ComboShortcutAction.actions(in: group)
            .map { ModularPanelItem.shortcut($0) }
            .filter { matchesSearch($0.title(for: deviceType), $0.subtitle(for: deviceType)) }
    }

    private var presenterItems: [ModularPresenterAction] {
        ModularPresenterAction.allCases.filter { matchesSearch($0.title, $0.subtitle) }
    }

    private var mediaItems: [ModularPanelItem] {
        ComboMediaAction.allCases
            .map { ModularPanelItem.media($0) }
            .filter { matchesSearch($0.title(for: deviceType), $0.subtitle(for: deviceType)) }
    }

    private func filteredCatalogSections(in category: ModularComponentCategory) -> [ModularComponentSection] {
        ModularComponentCatalog.sections(in: category).compactMap { section in
            let matching = section.items.filter {
                matchesSearch($0.title(for: deviceType), $0.subtitle(for: deviceType), section.title)
            }
            guard !matching.isEmpty else { return nil }
            return ModularComponentSection(id: section.id, title: section.title, items: matching)
        }
    }

    private var discreteGamepadItems: [DrawerGamepadTapKey] {
        DrawerGamepadTapKey.allCases.filter { matchesSearch($0.title) }
    }

    private var hasAnySearchMatch: Bool {
        !featureModules.isEmpty
            || !filteredShortcuts(in: .editing).isEmpty
            || !filteredShortcuts(in: .browser).isEmpty
            || !filteredShortcuts(in: .system).isEmpty
            || !mediaItems.isEmpty
            || !presenterItems.isEmpty
            || !filteredCatalogSections(in: .controlAndFunctionKeys).isEmpty
            || !filteredCatalogSections(in: .lettersAndSymbols).isEmpty
            || !discreteGamepadItems.isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                VStack(spacing: 10) {
                    // Instant search bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        TextField("搜索任意功能、快捷键、F键、媒体或按键...", text: $searchText)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )
                    .padding(.horizontal, 14)

                    // Category filter pills (auto-centers active pill as user swipes tabs left/right)
                    if normalizedQuery.isEmpty {
                        ScrollViewReader { proxy in
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 7) {
                                    ForEach(AllActionsDrawerSection.allCases) { sec in
                                        let isSelected = (sec == selectedSection)
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.20)) {
                                                selectedSection = sec
                                            }
                                        } label: {
                                            Text(sec.title)
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(
                                                    Capsule()
                                                        .fill(isSelected ? sec.tint : Color(uiColor: .secondarySystemGroupedBackground))
                                                )
                                                .foregroundStyle(isSelected ? .white : .primary)
                                        }
                                        .buttonStyle(.plain)
                                        .id(sec)
                                    }
                                }
                                .padding(.horizontal, 14)
                            }
                            .onChange(of: selectedSection) { _, next in
                                HapticFeedback.selection()
                                withAnimation(.easeInOut(duration: 0.20)) {
                                    proxy.scrollTo(next, anchor: .center)
                                }
                            }
                        }
                    }

                    if !normalizedQuery.isEmpty {
                        ScrollView(.vertical, showsIndicators: true) {
                            if hasAnySearchMatch {
                                drawerPageContent(for: .all)
                            } else {
                                ContentUnavailableView.search(text: searchText)
                                    .padding(.top, 36)
                            }
                        }
                    } else {
                        TabView(selection: $selectedSection) {
                            ForEach(AllActionsDrawerSection.allCases) { section in
                                ScrollView(.vertical, showsIndicators: true) {
                                    drawerPageContent(for: section)
                                }
                                .tag(section)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                    }
                }
                .padding(.top, 6)

                if let drawerToast {
                    Text(drawerToast)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(Color.accentColor.opacity(0.95))
                                .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
                        )
                        .padding(.top, 4)
                        .allowsHitTesting(false)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { proHookTarget != nil },
                    set: { if !$0 { proHookTarget = nil } }
                )
            ) {
                if let target = proHookTarget {
                    ProUpgradeShowcaseSheet(
                        initialSlide: target.slide,
                        triggeredFeatureName: target.title
                    )
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("全部功能快捷抽屉")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        HapticFeedback.selection()
                        autoDismissOnAction.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: autoDismissOnAction ? "arrow.down.circle.fill" : "hand.tap.fill")
                                .font(.caption)
                            Text(autoDismissOnAction ? AppL10n.tr("松手收起") : AppL10n.tr("连点模式"))
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(autoDismissOnAction ? Color.orange : Color.accentColor)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .animation(.easeInOut(duration: 0.16), value: drawerToast)
        .presentationDetents([.fraction(0.92), .large])
        .presentationDragIndicator(.visible)
        .onDisappear {
            drawerToastTask?.cancel()
            drawerToastTask = nil
        }
    }

    private func includes(_ target: AllActionsDrawerSection, in page: AllActionsDrawerSection) -> Bool {
        page == .all || page == target
    }

    @ViewBuilder
    private func drawerPageContent(for page: AllActionsDrawerSection) -> some View {
        let editingItems = filteredShortcuts(in: .editing)
        let browserItems = filteredShortcuts(in: .browser)
        let systemItems = filteredShortcuts(in: .system)
        let controlSections = filteredCatalogSections(in: .controlAndFunctionKeys)
        let letterSymbolSections = filteredCatalogSections(in: .lettersAndSymbols)

        VStack(alignment: .leading, spacing: 18) {
            if includes(.featureModules, in: page), !featureModules.isEmpty {
                drawerSectionHeader(AppL10n.tr("功能模块"), icon: "square.grid.2x2.fill", tint: .purple)
                LazyVGrid(columns: wideGridColumns, spacing: 8) {
                    ForEach(featureModules, id: \.rawValue) { module in
                        featureModuleDrawerTile(module)
                    }
                }
            }

            if includes(.featureModules, in: page) && normalizedQuery.isEmpty {
                drawerSectionHeader(AppL10n.tr("BT 外设 Pro 伴侣超能力"), icon: "crown.fill", tint: Color(red: 0.84, green: 0.67, blue: 0.34))
                LazyVGrid(columns: wideGridColumns, spacing: 8) {
                    proDrawerHookTile(title: AppL10n.tr("灵感白板"), subtitle: AppL10n.tr("单窗口抓屏 · 批注"), icon: "scribble.variable", slide: .whiteboardAndOverlay)
                    proDrawerHookTile(title: AppL10n.tr("AI 主题面板"), subtitle: AppL10n.tr("Agent 自动定制"), icon: "wand.and.stars", slide: .agentCustomPanels)
                    proDrawerHookTile(title: AppL10n.tr("120Hz 伴侣"), subtitle: AppL10n.tr("全语种语音 · 触控"), icon: "hand.draw.fill", slide: .smoothTrackpad)
                    proDrawerHookTile(title: AppL10n.tr("无线耳麦"), subtitle: AppL10n.tr("全双工 · 灵动岛"), icon: "headphones", slide: .audioBridge)
                    proDrawerHookTile(title: AppL10n.tr("拖拽传文件"), subtitle: AppL10n.tr("剪贴板 · 拍照 OCR"), icon: "tray.and.arrow.down.fill", slide: .clipboardAndMedia)
                    proDrawerHookTile(title: AppL10n.tr("版本对比"), subtitle: AppL10n.tr("开源 vs Pro"), icon: "crown.fill", slide: .comparison)
                }
            }

            if includes(.editingShortcuts, in: page), !editingItems.isEmpty {
                drawerSectionHeader(AppL10n.tr("编辑与缩放（%@）", "\(deviceType.shortName)"), icon: "pencil.and.outline", tint: .blue)
                LazyVGrid(columns: gridColumns, spacing: 8) {
                    ForEach(editingItems) { item in
                        modularDrawerTile(item, subtitle: item.subtitle(for: deviceType), tint: .blue)
                    }
                }
            }

            if includes(.browserShortcuts, in: page), !browserItems.isEmpty {
                drawerSectionHeader(AppL10n.tr("浏览与标签（%@）", "\(deviceType.shortName)"), icon: "safari", tint: .indigo)
                LazyVGrid(columns: gridColumns, spacing: 8) {
                    ForEach(browserItems) { item in
                        modularDrawerTile(item, subtitle: item.subtitle(for: deviceType), tint: .indigo)
                    }
                }
            }

            if includes(.systemShortcuts, in: page), !systemItems.isEmpty {
                drawerSectionHeader(AppL10n.tr("系统与窗口（%@）", "\(deviceType.shortName)"), icon: "macwindow.on.rectangle", tint: .orange)
                LazyVGrid(columns: gridColumns, spacing: 8) {
                    ForEach(systemItems) { item in
                        modularDrawerTile(item, subtitle: item.subtitle(for: deviceType), tint: .orange)
                    }
                }
            }

            if includes(.mediaAndPresenter, in: page) {
                if !mediaItems.isEmpty {
                    drawerSectionHeader(AppL10n.tr("影音与亮度控制"), icon: "speaker.wave.2.fill", tint: .pink)
                    LazyVGrid(columns: gridColumns, spacing: 8) {
                        ForEach(mediaItems) { item in
                            modularDrawerTile(item, subtitle: item.subtitle(for: deviceType), tint: .pink)
                        }
                    }
                }
                if !presenterItems.isEmpty {
                    drawerSectionHeader(AppL10n.tr("PPT / Keynote 演示翻页"), icon: "play.tv", tint: .orange)
                    LazyVGrid(columns: wideGridColumns, spacing: 8) {
                        ForEach(presenterItems, id: \.rawValue) { action in
                            holdActionTile(
                                title: action.title,
                                subtitle: action.subtitle,
                                icon: action.systemImage,
                                tint: .orange,
                                action: action.holdAction(for: deviceType),
                                hapticStyle: (action == .nextSlide || action == .startPresentation) ? .medium : .light,
                                feedbackLabel: action.feedbackLabel(for: deviceType)
                            )
                        }
                    }
                }
            }

            if includes(.controlAndFunctionKeys, in: page), !controlSections.isEmpty {
                ForEach(controlSections) { sec in
                    drawerSectionHeader(sec.title, icon: sec.id == "fkeys" ? "fx" : "keyboard", tint: .teal)
                    LazyVGrid(columns: gridColumns, spacing: 8) {
                        ForEach(sec.items) { item in
                            modularDrawerTile(
                                item,
                                subtitle: nil,
                                iconOverride: sec.id == "fkeys" ? "" : nil,
                                tint: .teal
                            )
                        }
                    }
                }
            }

            if includes(.lettersAndSymbols, in: page), !letterSymbolSections.isEmpty {
                ForEach(letterSymbolSections) { sec in
                    drawerSectionHeader(sec.title, icon: "textformat.abc", tint: .teal)
                    LazyVGrid(columns: compactKeyColumns, spacing: 7) {
                        ForEach(sec.items) { item in
                            modularDrawerTile(item, subtitle: nil, iconOverride: "", tint: .teal, compact: true)
                        }
                    }
                }
            }

            if includes(.gamepad, in: page), !discreteGamepadItems.isEmpty {
                drawerSectionHeader(AppL10n.tr("游戏手柄按键"), icon: "gamecontroller.fill", tint: .green)
                LazyVGrid(columns: gridColumns, spacing: 8) {
                    ForEach(discreteGamepadItems, id: \.rawValue) { padWidget in
                        if padWidget == .gyroAimToggle {
                            let isGyroActive = (GamepadMotionMode(rawValue: gamepadMotionModeRaw) ?? .off) != .off
                            actionTile(
                                title: isGyroActive ? AppL10n.tr("体感开") : padWidget.title,
                                subtitle: nil,
                                icon: padWidget.systemImage,
                                tint: isGyroActive ? .cyan : .green,
                                highlighted: isGyroActive
                            ) {
                                toggleDrawerGyroAim()
                            }
                        } else {
                            DrawerGamepadHoldTile(
                                widget: padWidget,
                                deviceType: deviceType,
                                onPressDown: { notifyHolding(padWidget.title) },
                                onPressUp: { notifyTriggered(padWidget.title) }
                            )
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 28)
    }

    private func drawerSectionHeader(_ title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
        }
    }

    @ViewBuilder
    private func featureModuleDrawerTile(_ module: ModularFeatureModule) -> some View {
        switch module {
        case .fullKeyboard:
            actionTile(
                title: module.title,
                subtitle: module.subtitle,
                icon: module.systemImage,
                tint: .accentColor,
                highlighted: true
            ) {
                HapticFeedback.selection()
                onOpenKeyboard()
            }

        case .quickShortcutsMenu, .openDevices:
            actionTile(
                title: module.title,
                subtitle: module.subtitle,
                icon: module.systemImage,
                tint: .purple
            ) {
                HapticFeedback.selection()
                onTriggerFeatureModule(module, true)
            }
        }
    }

    private func drawerTileFace(
        title: String,
        subtitle: String?,
        icon: String,
        tint: Color,
        compact: Bool,
        highlighted: Bool
    ) -> some View {
        VStack(spacing: compact ? 2 : 4) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: compact ? 13 : 16, weight: .semibold))
                    .foregroundStyle(highlighted ? .white : tint)
            }
            Text(title)
                .font(compact ? .caption.weight(.bold) : (icon.isEmpty ? .subheadline.weight(.bold) : .caption.weight(.semibold)))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(highlighted ? .white : .primary)

            if let subtitle, !subtitle.isEmpty, !compact {
                Text(subtitle)
                    .font(.system(size: 9.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(highlighted ? .white.opacity(0.86) : .secondary)
            }
        }
        .padding(.horizontal, compact ? 4 : 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: compact ? 42 : 58)
        .background(
            RoundedRectangle(cornerRadius: compact ? 10 : 13, style: .continuous)
                .fill(highlighted ? tint : Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 10 : 13, style: .continuous)
                .strokeBorder(highlighted ? tint : tint.opacity(0.26), lineWidth: 0.9)
        )
    }

    private func actionTile(
        title: String,
        subtitle: String?,
        icon: String,
        tint: Color,
        compact: Bool = false,
        highlighted: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            drawerTileFace(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                compact: compact,
                highlighted: highlighted
            )
        }
        .buttonStyle(.plain)
    }

    private func holdActionTile(
        title: String,
        subtitle: String?,
        icon: String,
        tint: Color,
        action: HIDHoldAction,
        compact: Bool = false,
        isEnabled: Bool = true,
        hapticStyle: HoldHapticStyle = .light,
        feedbackLabel: String? = nil
    ) -> some View {
        let label = feedbackLabel ?? title
        return HIDHoldActionTouchView(
            action: action,
            isEnabled: isEnabled,
            hapticStyle: hapticStyle,
            onPressDown: { notifyHolding(label) },
            onPressUp: { notifyTriggered(label) }
        ) { isPressed in
            drawerTileFace(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                compact: compact,
                highlighted: isPressed
            )
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
        }
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private func modularDrawerTile(
        _ item: ModularPanelItem,
        subtitle: String?,
        iconOverride: String? = nil,
        tint: Color,
        compact: Bool = false
    ) -> some View {
        let title = item.title(for: deviceType)
        let icon = iconOverride ?? item.systemImage(for: deviceType)
        if let holdAction = item.holdAction(for: deviceType) {
            let label: String = {
                if case .shortcut(let shortcutAction) = item {
                    return shortcutAction.feedbackLabel(for: deviceType)
                }
                return title
            }()
            holdActionTile(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                action: holdAction,
                compact: compact,
                feedbackLabel: label
            )
        } else {
            // Stateful iPadOS App Switcher keeps Command held across trackpad swipes.
            actionTile(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                compact: compact,
                highlighted: controller.isTaskSwitcherActive
            ) {
                HapticFeedback.light()
                if let legacy = item.asLegacyComboBarItem,
                   let fb = ComboSurfaceActionHelper.executeComboBarItem(
                    legacy,
                    deviceType: deviceType,
                    controller: controller,
                    onOpenKeyboard: { onOpenKeyboard() }
                   ) {
                    notifyTriggered(fb)
                }
            }
        }
    }

    private func toggleDrawerGyroAim() {
        HapticFeedback.selection()
        let current = GamepadMotionMode(rawValue: gamepadMotionModeRaw) ?? .off
        let next: GamepadMotionMode = (current != .off) ? .off : .gyroAim
        gamepadMotionModeRaw = next.rawValue
        notifyTriggered(next == .off ? AppL10n.tr("体感瞄准已关闭") : AppL10n.tr("已开启体感瞄准"))
    }

    private func proDrawerHookTile(
        title: String,
        subtitle: String,
        icon: String,
        slide: ProUpgradeSlide
    ) -> some View {
        let gold = Color(red: 0.84, green: 0.67, blue: 0.34)
        return Button {
            HapticFeedback.selection()
            proHookTarget = (slide, title)
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(gold)
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(gold.opacity(0.30), lineWidth: 0.9)
                )

                Text("PRO")
                    .font(.system(size: 8, weight: .heavy))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(gold.opacity(0.20)))
                    .foregroundStyle(gold)
                    .padding(5)
            }
        }
        .buttonStyle(.plain)
    }

    private func notifyHolding(_ text: String) {
        drawerToastTask?.cancel()
        drawerToastTask = nil
        drawerToast = "↓ \(text)"
    }

    private func notifyTriggered(_ text: String) {
        drawerToastTask?.cancel()
        drawerToast = "✓ \(text)"
        if autoDismissOnAction {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                dismiss()
            }
            return
        }
        drawerToastTask = Task {
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            guard !Task.isCancelled else { return }
            drawerToast = nil
        }
    }
}

private struct DrawerGamepadHoldTile: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @Environment(\.scenePhase) private var scenePhase

    let widget: DrawerGamepadTapKey
    let deviceType: HostDeviceType
    let onPressDown: () -> Void
    let onPressUp: () -> Void

    @State private var isTouching = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: widget.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isTouching ? .white : Color.green)
            Text(widget.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(isTouching ? .white : .primary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isTouching ? Color.green : Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(isTouching ? Color.green : Color.green.opacity(0.26), lineWidth: 0.9)
        )
        .scaleEffect(isTouching ? 0.95 : 1.0)
        .animation(.easeOut(duration: 0.08), value: isTouching)
        .allowsHitTesting(false)
        .overlay(
            RawPhysicalKeyTouchOverlay { pressed in
                setPressed(pressed)
            }
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(widget.title)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                setPressed(false)
            }
        }
        .onDisappear {
            setPressed(false)
        }
    }

    private func setPressed(_ pressed: Bool) {
        guard pressed != isTouching else { return }
        isTouching = pressed
        if pressed {
            if !controller.capabilities.contains(.gamepad) {
                let target = HIDProfileResolutionPolicy.recommendedGamepadProfile(for: deviceType)
                controller.switchProfile(target)
            }
            HapticFeedback.light()
            applyGamepadInput(pressed: true)
            onPressDown()
        } else {
            applyGamepadInput(pressed: false)
            onPressUp()
        }
    }

    private func applyGamepadInput(pressed: Bool) {
        switch widget {
        case .leftTrigger:
            controller.setLeftTrigger(pressed ? 1.0 : 0.0)
        case .rightTrigger:
            controller.setRightTrigger(pressed ? 1.0 : 0.0)
        case .buttonShare:
            controller.setGamepadShare(pressed: pressed)
        case .buttonA: controller.setGamepadButton(.south, pressed: pressed)
        case .buttonB: controller.setGamepadButton(.east, pressed: pressed)
        case .buttonX: controller.setGamepadButton(.west, pressed: pressed)
        case .buttonY: controller.setGamepadButton(.north, pressed: pressed)
        case .leftShoulder: controller.setGamepadButton(.leftShoulder, pressed: pressed)
        case .rightShoulder: controller.setGamepadButton(.rightShoulder, pressed: pressed)
        case .buttonL3: controller.setGamepadButton(.leftThumb, pressed: pressed)
        case .buttonR3: controller.setGamepadButton(.rightThumb, pressed: pressed)
        case .buttonSelect: controller.setGamepadButton(.select, pressed: pressed)
        case .buttonStart: controller.setGamepadButton(.start, pressed: pressed)
        case .buttonHome: controller.setGamepadButton(.home, pressed: pressed)
        case .gyroAimToggle:
            break
        }
    }
}

private enum OpenCustomPanelCompatibilityOption: String, CaseIterable, Identifiable {
    case universal
    case macOnly
    case windowsOnly
    case ipadOnly
    case androidOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .universal: return AppL10n.tr("全平台通用")
        case .macOnly: return AppL10n.tr("Mac 专用")
        case .windowsOnly: return AppL10n.tr("Windows 专用")
        case .ipadOnly: return AppL10n.tr("iPad 专用")
        case .androidOnly: return AppL10n.tr("Android 专用")
        }
    }

    var deviceTypes: [HostDeviceType]? {
        switch self {
        case .universal: return nil
        case .macOnly: return [.macOS]
        case .windowsOnly: return [.windows]
        case .ipadOnly: return [.iPadOS]
        case .androidOnly: return [.androidTablet, .androidTV]
        }
    }
}

struct CreateCustomPanelSheet: View {
    let currentPreset: ModularPanelPreset
    let canvasSize: CGSize
    let availableGroups: [ModularPanelGroup]
    let onCreate: (String, ModularPanelOrientation, ModularPanelGridDimensions, Bool, String, String?, [HostDeviceType]?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var orientation: ModularPanelOrientation
    @State private var duplicateCurrent: Bool = false
    @State private var selectedGroup: String
    @State private var customGroupDraft: String = ""
    @State private var subgroupDraft: String
    @State private var compatibilityOption: OpenCustomPanelCompatibilityOption = .universal

    private static let createNewGroupTag = "__create_new_group__"

    init(
        currentPreset: ModularPanelPreset,
        canvasSize: CGSize,
        defaultOrientation: ModularPanelOrientation,
        availableGroups: [ModularPanelGroup] = [],
        initialGroup: String? = nil,
        initialSubgroup: String? = nil,
        onCreate: @escaping (String, ModularPanelOrientation, ModularPanelGridDimensions, Bool, String, String?, [HostDeviceType]?) -> Void
    ) {
        self.currentPreset = currentPreset
        self.canvasSize = canvasSize
        self.availableGroups = availableGroups
        self.onCreate = onCreate
        _orientation = State(initialValue: defaultOrientation)
        let resolvedInitial = (initialGroup?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            (!$0.isEmpty && !ModularPanelPreset.reservedGroupNames.contains($0)) ? $0 : nil
        } ?? ModularPanelPreset.defaultCustomGroup
        _selectedGroup = State(initialValue: resolvedInitial)
        _subgroupDraft = State(initialValue: initialSubgroup ?? "")
    }

    private var groupPickerOptions: [String] {
        var list = [ModularPanelPreset.defaultCustomGroup]
        for g in availableGroups where g.name != ModularPanelPreset.defaultCustomGroup && !list.contains(g.name) {
            list.append(g.name)
        }
        if selectedGroup != Self.createNewGroupTag && !list.contains(selectedGroup) {
            list.append(selectedGroup)
        }
        return list
    }

    private var resolvedFinalGroup: String {
        if selectedGroup == Self.createNewGroupTag {
            let trimmed = customGroupDraft.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !ModularPanelPreset.reservedGroupNames.contains(trimmed) {
                return trimmed
            }
            return ModularPanelPreset.defaultCustomGroup
        }
        return selectedGroup
    }

    private var resolvedFinalSubgroup: String? {
        let trimmed = subgroupDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var forcesLandscape: Bool {
        duplicateCurrent && currentPreset.fullScreenGamepadConsole != nil
    }

    private var effectiveOrientation: ModularPanelOrientation {
        forcesLandscape ? .landscape : orientation
    }

    private var adaptiveDimensions: ModularPanelGridDimensions {
        let refSize: CGSize = {
            if canvasSize.width > 100 && canvasSize.height > 100 {
                return canvasSize
            }
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                let bounds = scene.screen.bounds.size
                return CGSize(width: max(200, bounds.width - 20), height: max(200, bounds.height - 96))
            }
            return .zero
        }()
        return ModularPanelGridDimensions.recommended(
            canvasWidth: Double(refSize.width),
            canvasHeight: Double(refSize.height),
            orientation: effectiveOrientation
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("面板名称") {
                    TextField("例如：剪辑工作台、PPT 遥控", text: $name)
                        .submitLabel(.done)
                }

                Section("所属两层分组") {
                    Picker("一级分组", selection: $selectedGroup) {
                        ForEach(groupPickerOptions, id: \.self) { groupName in
                            Text(groupName).tag(groupName)
                        }
                        Text("＋ 新建分组…").tag(Self.createNewGroupTag)
                    }
                    if selectedGroup == Self.createNewGroupTag {
                        TextField("输入新分组名称", text: $customGroupDraft)
                    }
                    TextField("二级小组（可选）", text: $subgroupDraft)
                }

                Section {
                    Picker("适用系统", selection: $compatibilityOption) {
                        ForEach(OpenCustomPanelCompatibilityOption.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                } header: {
                    Text("跨系统适用标记")
                } footer: {
                    Text("默认跨 Mac / Windows / iPad / Android 全平台通用，快捷键自动转换；若包含单系统专属快捷键可标记专用。")
                }

                Section {
                    Picker("起始模板", selection: $duplicateCurrent) {
                        Text("空白画布").tag(false)
                        Text("复制「\(currentPreset.localizedName)」").tag(true)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("创建方式")
                }

                Section {
                    Picker("面板方向", selection: $orientation) {
                        ForEach(ModularPanelOrientation.allCases) { item in
                            Label(item.title, systemImage: item.systemImage)
                                .tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(forcesLandscape)

                    if !forcesLandscape {
                        HStack {
                            Text("自适应网格尺寸")
                            Spacer()
                            Text("\(adaptiveDimensions.columns) 列 × \(adaptiveDimensions.rows) 行")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("屏幕方向与网格（创建后不可更改）")
                } footer: {
                    Text(
                        forcesLandscape
                            ? AppL10n.tr("复制全屏游戏手柄面板时固定为横屏，创建后不可更改。")
                            : AppL10n.tr("根据当前设备屏幕尺寸自动适配最优网格（如 iPhone 竖屏 5×12、横屏 12×5，iPad 自动扩展更多行列），创建后方向与网格固定不可更改。")
                    )
                }
            }
            .navigationTitle("新建自定义面板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        HapticFeedback.medium()
                        onCreate(name, effectiveOrientation, adaptiveDimensions, duplicateCurrent, resolvedFinalGroup, resolvedFinalSubgroup, compatibilityOption.deviceTypes)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: duplicateCurrent) { _, duplicating in
                if duplicating {
                    orientation = currentPreset.effectiveOrientationLock
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
