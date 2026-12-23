import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Automatic BLE HID Profile Resolution Policy")
struct HIDProfileResolutionPolicyTests {
    @Test("iPadOS and Android disable absolute Air Mouse and always stay on universalComposite")
    func iPadAndAndroidNeverReceiveAbsoluteMouseOrDesktopComposite() {
        for os in [HostDeviceType.iPadOS, .androidTablet, .androidTV] {
            let airResult = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    requiresAirMouse: true,
                    requestedAirMouseMode: .absoluteRaycast,
                    hostDeviceType: os,
                    currentProfile: .desktopProComposite
                )
            )
            #expect(!airResult.supportsAbsoluteAirMouse)
            #expect(airResult.effectiveAirMouseMode == .relativeAngular)
            #expect(airResult.targetProfile == .universalComposite)

            let comboAfterDesktop = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    hostDeviceType: os,
                    currentProfile: .desktopProComposite
                )
            )
            #expect(comboAfterDesktop.targetProfile == .universalComposite)
        }
    }

    @Test("Pure-BLE macOS and Windows automatically promote to desktopProComposite for absolute Air Mouse")
    func pureBLEDesktopAbsoluteAirMousePromotesAndAvoidsThrashing() {
        for os in [HostDeviceType.macOS, .windows] {
            let airAbs = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    requiresAirMouse: true,
                    requestedAirMouseMode: .absoluteRaycast,
                    hostDeviceType: os,
                    currentProfile: .universalComposite
                )
            )
            #expect(airAbs.supportsAbsoluteAirMouse)
            #expect(airAbs.effectiveAirMouseMode == .absoluteRaycast)
            #expect(airAbs.targetProfile == .desktopProComposite)

            let comboStay = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    hostDeviceType: os,
                    currentProfile: .desktopProComposite
                )
            )
            #expect(comboStay.targetProfile == .desktopProComposite)

            let airRel = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    requiresAirMouse: true,
                    requestedAirMouseMode: .relativeAngular,
                    hostDeviceType: os,
                    currentProfile: .universalComposite
                )
            )
            #expect(airRel.effectiveAirMouseMode == .relativeAngular)
            #expect(airRel.targetProfile == .universalComposite)
        }
    }

    @Test("Full-screen gamepad consoles automatically select OS-optimal gamepad protocol")
    func gamepadSelectsOptimalProtocolPerHostOS() {
        let macPad = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: true,
                isFullScreenGamepad: true,
                hostDeviceType: .macOS,
                currentProfile: .universalComposite
            )
        )
        #expect(macPad.targetProfile == .xboxSeriesXNative)

        for os in [HostDeviceType.windows, .iPadOS, .androidTablet, .androidTV] {
            let pad = HIDProfileResolutionPolicy.resolve(
                HIDProfileResolutionInput(
                    requiresGamepad: true,
                    isFullScreenGamepad: true,
                    hostDeviceType: os,
                    currentProfile: .universalComposite
                )
            )
            #expect(pad.targetProfile == .gamepadOnly)
        }

        let macHybrid = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: true,
                isFullScreenGamepad: false,
                hostDeviceType: .macOS
            )
        )
        #expect(macHybrid.targetProfile == .desktopProComposite)

        let ipadHybrid = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: true,
                isFullScreenGamepad: false,
                hostDeviceType: .iPadOS
            )
        )
        #expect(ipadHybrid.targetProfile == .gamepadOnly)
    }

    @Test("Strict keyboard+mouse compatibility mode applies to non-gamepad/non-absolute surfaces")
    func strictKeyboardMouseOnlyFallback() {
        let combo = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                hostDeviceType: .windows,
                strictKeyboardMouseOnly: true
            )
        )
        #expect(combo.targetProfile == .keyboardMouseOnly)

        let gamepad = HIDProfileResolutionPolicy.resolve(
            HIDProfileResolutionInput(
                requiresGamepad: true,
                isFullScreenGamepad: true,
                hostDeviceType: .windows,
                strictKeyboardMouseOnly: true
            )
        )
        #expect(gamepad.targetProfile == .gamepadOnly)
    }
}
