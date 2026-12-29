import BLEHIDOpenCore
import SwiftUI

/// Two-layer root workspace:
/// - Layer 0: Full-screen pluggable remote control surface (Trackpad, Combo, Keyboard, Media/Presenter, Gamepad)
/// - Layer 1: Draggable edge-snapping floating trigger + frosted quick command overlay
struct RemoteWorkspaceView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @AppStorage(AppSettingsKey.activeSurface) private var activeSurfaceRaw = AppSettingsDefault.activeSurface
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform
    @AppStorage(AppSettingsKey.airMouseMode) private var airMouseModeRaw = AppSettingsDefault.airMouseMode
    @AppStorage(AppSettingsKey.strictKeyboardMouseOnly) private var strictKeyboardMouseOnly = AppSettingsDefault.strictKeyboardMouseOnly

    @StateObject private var panelStore = ModularPanelStore()
    @State private var isMenuExpanded = false
    @State private var triggerCreateCustomPanel = false
    @State private var triggerEditActivePanel = false
    @State private var presentedSheet: ControlCenterDestination?

    private var activeSurfaceBinding: Binding<ControlSurfaceKind> {
        Binding(
            get: { ControlSurfaceKind(legacyRawValue: activeSurfaceRaw) },
            set: { activeSurfaceRaw = $0.rawValue }
        )
    }

    private var resolvedDeviceType: HostDeviceType {
        controller.resolvedDeviceType(fallbackRaw: shortcutPlatformRaw)
    }

    private var activeModularPresetID: String {
        if let customID = panelStore.activeCustomPanelID,
           panelStore.presets(for: resolvedDeviceType).contains(where: { $0.id == customID }) {
            return customID
        }
        switch activeSurfaceBinding.wrappedValue {
        case .combo:
            return ModularPanelPreset.comboBuiltInID
        case .comboLandscape:
            return ModularPanelPreset.comboLandscapeBuiltInID
        case .airMouse:
            return ModularPanelPreset.airMouseBuiltInID
        case .airMouseLandscape:
            return ModularPanelPreset.airMouseLandscapeBuiltInID
        case .mediaPresenter:
            return ModularPanelPreset.mediaPresenterBuiltInID
        case .creativeDial:
            return ModularPanelPreset.creativeDialBuiltInID
        case .iPadWorkspace:
            return ModularPanelPreset.iPadBuiltInID
        case .androidTabletWorkspace:
            return ModularPanelPreset.androidTabletBuiltInID
        case .androidTVRemote:
            return ModularPanelPreset.androidTVBuiltInID
        case .gamepadXbox:
            return ModularPanelPreset.xboxGamepadBuiltInID
        case .gamepadSwitch:
            return ModularPanelPreset.switchGamepadBuiltInID
        case .gamepadJoyConLeft:
            return ModularPanelPreset.joyConLeftGamepadBuiltInID
        case .gamepadJoyConRight:
            return ModularPanelPreset.joyConRightGamepadBuiltInID
        case .gamepadPSP:
            return ModularPanelPreset.pspGamepadBuiltInID
        }
    }

    private var isFullScreenGamepadActive: Bool {
        _ = panelStore.version
        return panelStore.preset(id: activeModularPresetID, for: resolvedDeviceType).fullScreenGamepadConsole != nil
    }

    var body: some View {
        ZStack {
            // Layer 0: Full-screen Unified Adaptive Modular Remote Control Canvas on grouped tactile surface
            activeSurfaceView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())

            // Layer 1: Quick Command Overlay (floating FAB only on full-screen gamepads; modular panels use fixed top-bar trigger)
            FloatingOverlayLayer(
                panelStore: panelStore,
                activeSurface: activeSurfaceBinding,
                isMenuExpanded: $isMenuExpanded,
                showsFloatingTrigger: isFullScreenGamepadActive,
                onCreateCustomPanel: {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        isMenuExpanded = false
                    }
                    triggerCreateCustomPanel = true
                },
                openControlCenter: { destination in
                    presentedSheet = destination
                }
            )
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        panelStore.updateScreenClass(
                            canvasWidth: Double(geo.size.width),
                            canvasHeight: Double(geo.size.height)
                        )
                    }
                    .onChange(of: geo.size) { _, newSize in
                        panelStore.updateScreenClass(
                            canvasWidth: Double(newSize.width),
                            canvasHeight: Double(newSize.height)
                        )
                    }
            }
        )
        .sheet(item: $presentedSheet) { destination in
            ControlCenterSheet(
                initialSection: destination,
                activePresetID: activeModularPresetID,
                onSelectPreset: { presetID in
                    selectModularPreset(presetID)
                },
                onCreateCustomPanel: {
                    triggerCreateCustomPanel = true
                },
                onEditActivePanel: {
                    triggerEditActivePanel = true
                }
            )
            .environmentObject(panelStore)
        }
        .onAppear {
            syncResolvedBLEProfile()
        }
        .onChange(of: activeModularPresetID) { _, _ in
            syncResolvedBLEProfile()
        }
        .onChange(of: airMouseModeRaw) { _, _ in
            syncResolvedBLEProfile()
        }
        .onChange(of: resolvedDeviceType) { _, _ in
            syncResolvedBLEProfile()
        }
        .onChange(of: strictKeyboardMouseOnly) { _, _ in
            syncResolvedBLEProfile()
        }
        .onChange(of: panelStore.version) { _, _ in
            syncResolvedBLEProfile()
        }
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-previewSurface"), idx + 1 < args.count {
                let candidate = args[idx + 1]
                if ControlSurfaceKind(rawValue: candidate) != nil {
                    activeSurfaceRaw = candidate
                }
            }
            if args.contains("-previewMenuOpen") {
                isMenuExpanded = true
            }
            if let idx = args.firstIndex(of: "-previewSheet"), idx + 1 < args.count {
                switch args[idx + 1] {
                case "connections":
                    presentedSheet = .connections
                case "settings":
                    presentedSheet = .settings
                default:
                    break
                }
            }
            if let idx = args.firstIndex(of: "-previewGamepadPreset"), idx + 1 < args.count {
                if GamepadPreset(rawValue: args[idx + 1]) != nil {
                    UserDefaults.standard.set(args[idx + 1], forKey: AppSettingsKey.gamepadPreset)
                }
            }
            if args.contains("-previewPortrait") {
                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
                }
            }
            if args.contains("-previewLandscape") {
                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                }
            }
        }
        #endif
    }

    @ViewBuilder
    private var activeSurfaceView: some View {
        ModularPanelSurfaceView(
            panelStore: panelStore,
            activePresetID: activeModularPresetID,
            isQuickMenuExpanded: isMenuExpanded,
            externalCreatePanelTrigger: $triggerCreateCustomPanel,
            externalEditPanelTrigger: $triggerEditActivePanel,
            onToggleQuickMenu: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    isMenuExpanded.toggle()
                }
            },
            onOpenControlCenter: { destination in
                presentedSheet = destination
            },
            onSelectPreset: { presetID in
                selectModularPreset(presetID)
            },
            onTriggerFeatureModule: handleFeatureModule
        )
    }

    private func syncResolvedBLEProfile(for presetOverride: ModularPanelPreset? = nil) {
        let preset = presetOverride ?? panelStore.preset(id: activeModularPresetID, for: resolvedDeviceType)
        let requestedAirMode = AirMouseTrackingMode(rawValue: airMouseModeRaw) ?? .absoluteRaycast
        let resolution = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: preset.requiresGamepadCapability,
                isFullScreenGamepad: preset.fullScreenGamepadConsole != nil,
                requiresAirMouse: preset.requiresAirMouseSensor,
                requestedAirMouseMode: requestedAirMode,
                hostDeviceType: resolvedDeviceType,
                isCompanionPointerActive: false,
                currentProfile: controller.activeProfile.kind,
                strictKeyboardMouseOnly: strictKeyboardMouseOnly
            )
        )
        if controller.activeProfile.kind != resolution.targetProfile {
            controller.switchProfile(resolution.targetProfile)
        }
    }

    private func selectModularPreset(_ presetID: String) {
        let targetPreset = panelStore.preset(id: presetID, for: resolvedDeviceType)
        controller.releaseAllInputs()

        switch presetID {
        case ModularPanelPreset.comboBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.combo.rawValue
        case ModularPanelPreset.comboLandscapeBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.comboLandscape.rawValue
        case ModularPanelPreset.airMouseBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.airMouse.rawValue
        case ModularPanelPreset.airMouseLandscapeBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.airMouseLandscape.rawValue
        case ModularPanelPreset.mediaPresenterBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.mediaPresenter.rawValue
        case ModularPanelPreset.creativeDialBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.creativeDial.rawValue
        case ModularPanelPreset.iPadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.iPadWorkspace.rawValue
        case ModularPanelPreset.androidTabletBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.androidTabletWorkspace.rawValue
        case ModularPanelPreset.androidTVBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.androidTVRemote.rawValue
        case ModularPanelPreset.xboxGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadXbox.rawValue
        case ModularPanelPreset.switchGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadSwitch.rawValue
        case ModularPanelPreset.joyConLeftGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadJoyConLeft.rawValue
        case ModularPanelPreset.joyConRightGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadJoyConRight.rawValue
        case ModularPanelPreset.pspGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadPSP.rawValue
        default:
            panelStore.activeCustomPanelID = presetID
            switch targetPreset.fullScreenGamepadConsole {
            case .xboxController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadXbox.rawValue
            case .switchJoyConController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadSwitch.rawValue
            case .joyConLeftController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadJoyConLeft.rawValue
            case .joyConRightController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadJoyConRight.rawValue
            case .pspController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadPSP.rawValue
            case nil:
                activeSurfaceRaw = ControlSurfaceKind.combo.rawValue
            }
        }
        syncResolvedBLEProfile(for: targetPreset)
    }

    private func handleFeatureModule(_ module: ModularFeatureModule) {
        switch module {
        case .fullKeyboard, .quickShortcutsMenu:
            break
        case .openDevices:
            isMenuExpanded = false
            presentedSheet = .connections
        }
    }
}
