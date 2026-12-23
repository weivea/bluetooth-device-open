import BLEHIDCore
import SwiftUI
import UIKit

@MainActor
final class AppOrientationDelegate: NSObject, UIApplicationDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .allButUpsideDown

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }

    static func apply(landscapeOnly: Bool) {
        let target: UIInterfaceOrientationMask = landscapeOnly ? .landscape : .allButUpsideDown
        orientationMask = target
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) { _ in }
        }
    }
}

@main
struct BluetoothDevicesApp: App {
    @UIApplicationDelegateAdaptor(AppOrientationDelegate.self) private var orientationDelegate
    @StateObject private var controller: HIDDeviceController
    @StateObject private var hostAliases: HostAliasStore
    @AppStorage(AppSettingsKey.autoAdvertise) private var autoAdvertise = AppSettingsDefault.autoAdvertise
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppSettingsDefault.registerDefaults()
        let savedName = UserDefaults.standard.string(forKey: AppSettingsKey.deviceName) ?? AppSettingsDefault.deviceName
        let savedProfileRaw = UserDefaults.standard.string(forKey: AppSettingsKey.hidProfileKind) ?? AppSettingsDefault.hidProfileKind
        let profileKind = HIDDeviceProfileKind(rawValue: savedProfileRaw) ?? .universalComposite
        let config = HIDDeviceConfiguration(deviceName: savedName, profileKind: profileKind)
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
                .onAppear {
                    configureBatteryReporting()
                    if autoAdvertise {
                        controller.start()
                    } else {
                        controller.monitor.start()
                    }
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
