import BLEHIDCore
import SwiftUI

/// Two-layer root workspace:
/// - Layer 0: Full-screen pluggable remote control surface (Trackpad, Combo, Keyboard, Media/Presenter, Gamepad)
/// - Layer 1: Draggable edge-snapping floating trigger + frosted quick command overlay
struct RemoteWorkspaceView: View {
    @EnvironmentObject private var controller: HIDDeviceController
    @AppStorage(AppSettingsKey.activeSurface) private var activeSurfaceRaw = AppSettingsDefault.activeSurface
    @AppStorage(AppSettingsKey.shortcutPlatform) private var shortcutPlatformRaw = AppSettingsDefault.shortcutPlatform

    @StateObject private var panelStore = ModularPanelStore()
    @State private var isMenuExpanded = false
    @State private var triggerCreateCustomPanel = false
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
        case .airMouse:
            return ModularPanelPreset.airMouseBuiltInID
        case .mediaPresenter:
            return ModularPanelPreset.mediaPresenterBuiltInID
        case .gamepadXbox:
            return ModularPanelPreset.xboxGamepadBuiltInID
        case .gamepadSwitch:
            return ModularPanelPreset.switchGamepadBuiltInID
        case .gamepadPSP:
            return ModularPanelPreset.pspGamepadBuiltInID
        }
    }

    var body: some View {
        ZStack {
            // Layer 0: Full-screen Unified 5×12 Modular Remote Control Canvas
            activeSurfaceView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground).ignoresSafeArea())

            // Layer 1: Floating Overlay (draggable button + expandable quick panel)
            FloatingOverlayLayer(
                panelStore: panelStore,
                activeSurface: activeSurfaceBinding,
                isMenuExpanded: $isMenuExpanded,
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
        .sheet(item: $presentedSheet) { destination in
            ControlCenterSheet(initialSection: destination)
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
            externalCreatePanelTrigger: $triggerCreateCustomPanel,
            onSelectPreset: { presetID in
                selectModularPreset(presetID)
            },
            onTriggerFeatureModule: handleFeatureModule
        )
    }

    private func selectModularPreset(_ presetID: String) {
        let targetPreset = panelStore.preset(id: presetID, for: resolvedDeviceType)
        controller.releaseAllInputs()

        // Preserve BLE HID protocol compatibility invariants automatically when switching between
        // Gamepad panels and standard Keyboard/Mouse/Media panels.
        if targetPreset.requiresGamepadCapability && !controller.capabilities.contains(.gamepad) {
            controller.switchProfile(.gamepadOnly)
            UserDefaults.standard.set(HIDDeviceProfileKind.gamepadOnly.rawValue, forKey: AppSettingsKey.hidProfileKind)
        } else if !targetPreset.requiresGamepadCapability
                    && (controller.activeProfile.kind == .gamepadOnly || controller.activeProfile.kind == .xboxSeriesXNative) {
            controller.switchProfile(.universalComposite)
            UserDefaults.standard.set(HIDDeviceProfileKind.universalComposite.rawValue, forKey: AppSettingsKey.hidProfileKind)
        }

        switch presetID {
        case ModularPanelPreset.comboBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.combo.rawValue
        case ModularPanelPreset.airMouseBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.airMouse.rawValue
        case ModularPanelPreset.mediaPresenterBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.mediaPresenter.rawValue
        case ModularPanelPreset.xboxGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadXbox.rawValue
        case ModularPanelPreset.switchGamepadBuiltInID:
            panelStore.activeCustomPanelID = nil
            activeSurfaceRaw = ControlSurfaceKind.gamepadSwitch.rawValue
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
            case .pspController:
                activeSurfaceRaw = ControlSurfaceKind.gamepadPSP.rawValue
            case nil:
                activeSurfaceRaw = ControlSurfaceKind.combo.rawValue
            }
        }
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
