import Foundation

/// Inputs describing the user's active control surface and target host OS so the app can
/// automatically select the optimal BLE HID GATT profile without exposing low-level profile
/// jargon to users.
public struct HIDProfileResolutionInput: Sendable, Equatable {
    public var requiresGamepad: Bool
    public var isFullScreenGamepad: Bool
    public var requiresAirMouse: Bool
    public var requestedAirMouseMode: AirMouseTrackingMode
    public var hostDeviceType: HostDeviceType
    public var isCompanionPointerActive: Bool
    public var currentProfile: HIDDeviceProfileKind
    public var strictKeyboardMouseOnly: Bool

    public init(
        requiresGamepad: Bool = false,
        isFullScreenGamepad: Bool = false,
        requiresAirMouse: Bool = false,
        requestedAirMouseMode: AirMouseTrackingMode = .absoluteRaycast,
        hostDeviceType: HostDeviceType = .macOS,
        isCompanionPointerActive: Bool = false,
        currentProfile: HIDDeviceProfileKind = .universalComposite,
        strictKeyboardMouseOnly: Bool = false
    ) {
        self.requiresGamepad = requiresGamepad
        self.isFullScreenGamepad = isFullScreenGamepad
        self.requiresAirMouse = requiresAirMouse
        self.requestedAirMouseMode = requestedAirMouseMode
        self.hostDeviceType = hostDeviceType
        self.isCompanionPointerActive = isCompanionPointerActive
        self.currentProfile = currentProfile
        self.strictKeyboardMouseOnly = strictKeyboardMouseOnly
    }
}

public struct HIDProfileResolutionResult: Sendable, Equatable {
    public let targetProfile: HIDDeviceProfileKind
    public let supportsAbsoluteAirMouse: Bool
    public let effectiveAirMouseMode: AirMouseTrackingMode
}

/// Centralized, pure BLE HID profile resolver driven by active control surface and host OS.
///
/// Protocol invariants enforced automatically:
/// - iPadOS & Android never receive Report ID 8 (Absolute Mouse) or composite Gamepad.
/// - Dedicated gamepad consoles (Xbox / Switch / PSP) pick the optimal protocol per host OS:
///   macOS -> `xboxSeriesXNative` (045E:0B13 `GCController` + rumble),
///   Windows / iPadOS / Android -> `gamepadOnly` (collision-free SDL3 standard HID).
/// - Pure-BLE macOS / Windows absolute Air Mouse automatically promotes to `desktopProComposite` and
///   avoids thrashing back on Combo/Media while focused on desktop, while immediately returning to
///   `universalComposite` for iPadOS / Android.
public enum HIDProfileResolutionPolicy {
    public static func hostSupportsAbsoluteAirMouse(
        hostDeviceType: HostDeviceType,
        isCompanionPointerActive: Bool = false
    ) -> Bool {
        if isCompanionPointerActive {
            return true
        }
        switch hostDeviceType {
        case .macOS, .windows:
            return true
        case .iPadOS, .androidTablet, .androidTV:
            return false
        }
    }

    public static func recommendedGamepadProfile(for hostDeviceType: HostDeviceType) -> HIDDeviceProfileKind {
        switch hostDeviceType {
        case .macOS:
            return .xboxSeriesXNative
        case .windows, .iPadOS, .androidTablet, .androidTV:
            return .gamepadOnly
        }
    }

    public static func resolve(_ input: HIDProfileResolutionInput) -> HIDProfileResolutionResult {
        let supportsAbsolute = hostSupportsAbsoluteAirMouse(
            hostDeviceType: input.hostDeviceType,
            isCompanionPointerActive: input.isCompanionPointerActive
        )
        let effectiveAirMouseMode: AirMouseTrackingMode =
            (input.requestedAirMouseMode == .absoluteRaycast && supportsAbsolute)
            ? .absoluteRaycast
            : .relativeAngular

        if input.isFullScreenGamepad {
            return HIDProfileResolutionResult(
                targetProfile: recommendedGamepadProfile(for: input.hostDeviceType),
                supportsAbsoluteAirMouse: supportsAbsolute,
                effectiveAirMouseMode: effectiveAirMouseMode
            )
        }
        if input.requiresGamepad {
            let target: HIDDeviceProfileKind = switch input.hostDeviceType {
            case .macOS, .windows:
                .desktopProComposite
            case .iPadOS, .androidTablet, .androidTV:
                recommendedGamepadProfile(for: input.hostDeviceType)
            }
            return HIDProfileResolutionResult(
                targetProfile: target,
                supportsAbsoluteAirMouse: supportsAbsolute,
                effectiveAirMouseMode: effectiveAirMouseMode
            )
        }

        if input.requiresAirMouse
            && effectiveAirMouseMode == .absoluteRaycast
            && !input.isCompanionPointerActive {
            return HIDProfileResolutionResult(
                targetProfile: .desktopProComposite,
                supportsAbsoluteAirMouse: true,
                effectiveAirMouseMode: .absoluteRaycast
            )
        }

        if input.strictKeyboardMouseOnly {
            return HIDProfileResolutionResult(
                targetProfile: .keyboardMouseOnly,
                supportsAbsoluteAirMouse: supportsAbsolute,
                effectiveAirMouseMode: effectiveAirMouseMode
            )
        }

        if input.currentProfile == .desktopProComposite
            && !input.isCompanionPointerActive
            && (input.hostDeviceType == .macOS || input.hostDeviceType == .windows) {
            return HIDProfileResolutionResult(
                targetProfile: .desktopProComposite,
                supportsAbsoluteAirMouse: true,
                effectiveAirMouseMode: effectiveAirMouseMode
            )
        }

        return HIDProfileResolutionResult(
            targetProfile: .universalComposite,
            supportsAbsoluteAirMouse: supportsAbsolute,
            effectiveAirMouseMode: effectiveAirMouseMode
        )
    }
}
