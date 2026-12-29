import BLEHIDOpenCore
import SwiftUI
import UIKit

@MainActor
final class AppOrientationSceneDelegate: NSObject, UIWindowSceneDelegate {
    @objc(supportedInterfaceOrientationsForWindowScene:)
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        AppOrientationDelegate.orientationMask
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        didUpdate previousCoordinateSpace: UICoordinateSpace,
        interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation,
        traitCollection previousTraitCollection: UITraitCollection
    ) {
        AppOrientationDelegate.enforceOrientation(on: windowScene)
    }

    @available(iOS 26.0, *)
    func windowScene(
        _ windowScene: UIWindowScene,
        didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry
    ) {
        AppOrientationDelegate.enforceOrientation(on: windowScene)
    }
}

@MainActor
final class AppOrientationDelegate: NSObject, UIApplicationDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .portrait

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = AppOrientationSceneDelegate.self
        return config
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }

    static func apply(landscapeOnly: Bool) {
        apply(orientationLock: landscapeOnly ? .landscape : nil)
    }

    static func apply(orientationLock: ModularPanelOrientation?) {
        let target: UIInterfaceOrientationMask = switch orientationLock {
        case .portrait: .portrait
        case .landscape: .landscape
        case nil: .allButUpsideDown
        }
        let maskChanged = (orientationMask != target)
        orientationMask = target
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            if maskChanged || !isCurrentOrientationAllowed(in: windowScene) {
                windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { _ in }
            }
        }
    }

    static func enforceOrientation(on windowScene: UIWindowScene) {
        for window in windowScene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
        if !isCurrentOrientationAllowed(in: windowScene) {
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask)) { _ in }
        }
    }

    private static func isCurrentOrientationAllowed(in windowScene: UIWindowScene) -> Bool {
        let current = windowScene.effectiveGeometry.interfaceOrientation
        switch current {
        case .portrait:
            return orientationMask.contains(.portrait)
        case .portraitUpsideDown:
            return orientationMask.contains(.portraitUpsideDown)
        case .landscapeLeft:
            return orientationMask.contains(.landscapeLeft)
        case .landscapeRight:
            return orientationMask.contains(.landscapeRight)
        default:
            return true
        }
    }
}

@main
struct BluetoothDevicesApp: App {
    @UIApplicationDelegateAdaptor(AppOrientationDelegate.self) private var orientationDelegate
    @StateObject private var controller: HIDDeviceController
    @StateObject private var hostAliases: HostAliasStore
    @StateObject private var updateManager = AppUpdateManager()
    @StateObject private var languageManager = AppLanguageManager()
    @AppStorage(AppSettingsKey.autoAdvertise) private var autoAdvertise = AppSettingsDefault.autoAdvertise
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppSettingsDefault.registerDefaults()
        let defaults = UserDefaults.standard
        let savedName = defaults.string(forKey: AppSettingsKey.deviceName) ?? AppSettingsDefault.deviceName
        let savedSurface = ControlSurfaceKind(
            legacyRawValue: defaults.string(forKey: AppSettingsKey.activeSurface) ?? AppSettingsDefault.activeSurface
        )
        let savedPlatform = HostDeviceType.fromStoredRawValue(
            defaults.string(forKey: AppSettingsKey.shortcutPlatform) ?? AppSettingsDefault.shortcutPlatform
        ) ?? .macOS
        let savedAirMode = AirMouseTrackingMode(
            rawValue: defaults.string(forKey: AppSettingsKey.airMouseMode) ?? AppSettingsDefault.airMouseMode
        ) ?? .absoluteRaycast
        let strictKM = defaults.bool(forKey: AppSettingsKey.strictKeyboardMouseOnly)
        let initialProfile = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: savedSurface.isGamepadConsole,
                isFullScreenGamepad: savedSurface.isGamepadConsole,
                requiresAirMouse: savedSurface.isAirMouseSurface,
                requestedAirMouseMode: savedAirMode,
                hostDeviceType: savedPlatform,
                isCompanionPointerActive: false,
                currentProfile: .universalComposite,
                strictKeyboardMouseOnly: strictKM
            )
        ).targetProfile
        let config = HIDDeviceConfiguration(deviceName: savedName, profileKind: initialProfile)
        let hidController = HIDDeviceController(configuration: config)
        hidController.setServiceChangedWorkaround(true)
        hidController.onGamepadRumble = { command in
            GamepadHapticsEngine.shared.playRumble(command)
        }
        let aliases = HostAliasStore()
        _controller = StateObject(wrappedValue: hidController)
        _hostAliases = StateObject(wrappedValue: aliases)
    }

    var body: some Scene {
        WindowGroup {
            RemoteWorkspaceView()
                .environmentObject(controller)
                .environmentObject(hostAliases)
                .environmentObject(updateManager)
                .environmentObject(languageManager)
                .environment(\.locale, languageManager.effectiveLocale)
                .onAppear {
                    configureBatteryReporting()
                    if autoAdvertise {
                        controller.start()
                    } else {
                        controller.monitor.start()
                    }
                    updateManager.checkAutomaticallyIfNeeded()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background {
                        // Safety: release any held buttons/keys and pause foreground reconnect timers
                        // while keeping BLE GATT state & pairing intact (never removing 0x1812).
                        controller.releaseAllInputs()
                        controller.handleAppDidEnterBackground()
                    } else if phase == .active {
                        syncBatteryLevel()
                        controller.handleAppDidBecomeActive(autoAdvertise: autoAdvertise)
                        updateManager.checkAutomaticallyIfNeeded()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                    syncBatteryLevel()
                }
        }
    }

    private func configureBatteryReporting() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        syncBatteryLevel()
    }

    private func syncBatteryLevel() {
        let raw = UIDevice.current.batteryLevel
        if raw >= 0 {
            controller.updateBatteryLevel(UInt8(min(100, max(0, Int((raw * 100).rounded())))))
        }
    }
}
