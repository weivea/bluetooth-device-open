import BLEHIDOpenCore
import Combine
import CoreMotion
import Foundation
import UIKit

enum AirMouseTrackingStatus: Equatable {
    case active
    case paused
    case holdToAimWaiting
    case stabilizingClick
    case shakeSuppressed
    case settlingShake
    case recenteredFlash
    case sensorUnavailable
}

/// High-frequency visual telemetry isolated from `AirMouseMotionController` so 30–100 Hz radar
/// updates only re-render the radar card instead of invalidating buttons and segmented controls.
@MainActor
final class AirMouseTelemetry: ObservableObject {
    @Published var previewPoint = CGPoint(x: 0.5, y: 0.5)
    @Published var yawDegrees: Double = 0
    @Published var pitchDegrees: Double = 0
}

/// 100 Hz CoreMotion 6-DOF driver bridging `CMDeviceMotion` (`xArbitraryZVertical`) to
/// `AirMouseProcessor` and routing outputs to `HIDDeviceController` (Absolute Report ID 8 or Relative Report ID 1).
@MainActor
final class AirMouseMotionController: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var isSensorAvailable = true
    @Published private(set) var status: AirMouseTrackingStatus = .active
    @Published private(set) var lastRecenterReason: AirMouseRecenterReason?

    let telemetry = AirMouseTelemetry()

    private let motionManager = CMMotionManager()
    private var processor = AirMouseProcessor()
    private weak var controller: HIDDeviceController?

    private var userPaused = false
    private var clutchHeld = false
    private var holdToAimEnabled = false
    private var holdToAimActive = false
    private var typingPaused = false

    private var lastMotionTimestamp: TimeInterval = 0
    private var lastTelemetryUpdateTimestamp: TimeInterval = 0
    private let telemetryUpdateInterval: TimeInterval = 1.0 / 30.0
    private var lastSentQuantizedX: UInt16?
    private var lastSentQuantizedY: UInt16?
    private var recenterFlashTask: Task<Void, Never>?
    private var isRecenterFlashActive = false

    private var effectiveMode: AirMouseTrackingMode {
        let requested = processor.configuration.mode
        if requested == .absoluteRaycast,
           let controller,
           !controller.capabilities.contains(.absoluteMouse) {
            return .relativeAngular
        }
        return requested
    }

    var isEffectivelyPaused: Bool {
        if typingPaused || userPaused || clutchHeld { return true }
        if holdToAimEnabled && !holdToAimActive { return true }
        return false
    }

    func bind(controller: HIDDeviceController) {
        self.controller = controller
    }

    func configure(
        mode: AirMouseTrackingMode,
        horizontalFOVDegrees: Double,
        relativeSensitivity: Double,
        smoothingStrength: Double,
        shakeToRecenterEnabled: Bool,
        holdToAimEnabled: Bool
    ) {
        let previousMode = processor.configuration.mode
        var updated = processor.configuration
        updated.mode = mode
        updated.horizontalFOVDegrees = horizontalFOVDegrees
        updated.relativeSensitivity = relativeSensitivity
        updated.smoothingStrength = smoothingStrength
        updated.shakeToRecenterEnabled = shakeToRecenterEnabled
        processor.configuration = updated
        self.holdToAimEnabled = holdToAimEnabled

        if previousMode != mode {
            lastSentQuantizedX = nil
            lastSentQuantizedY = nil
            controller?.resetPointerAccumulators()
            if mode == .absoluteRaycast {
                processor.requestManualRecenter()
            }
        }
        refreshRestingStatus()
    }

    func start() {
        let available = motionManager.isDeviceMotionAvailable
        isSensorAvailable = available
        guard available else {
            isRunning = false
            status = .sensorUnavailable
            return
        }
        guard !motionManager.isDeviceMotionActive else {
            isRunning = true
            refreshRestingStatus()
            return
        }

        processor.reset()
        syncInterfaceOrientation()
        lastSentQuantizedX = nil
        lastSentQuantizedY = nil
        motionManager.deviceMotionUpdateInterval = 1.0 / 100.0
        motionManager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.processSample(motion)
        }
        isRunning = true
        refreshRestingStatus()
    }

    func stop() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        recenterFlashTask?.cancel()
        recenterFlashTask = nil
        isRecenterFlashActive = false
        isRunning = false
        clutchHeld = false
        holdToAimActive = false
        controller?.resetPointerAccumulators()
    }

    func setUserPaused(_ paused: Bool) {
        userPaused = paused
        if paused {
            controller?.resetPointerAccumulators()
        }
        refreshRestingStatus()
    }

    func setClutchHeld(_ held: Bool) {
        clutchHeld = held
        if held {
            controller?.resetPointerAccumulators()
        }
        refreshRestingStatus()
    }

    func setHoldToAimActive(_ active: Bool) {
        holdToAimActive = active
        if !active {
            controller?.resetPointerAccumulators()
        }
        refreshRestingStatus()
    }

    func setTypingPaused(_ paused: Bool) {
        typingPaused = paused
        if paused {
            controller?.resetPointerAccumulators()
        }
        refreshRestingStatus()
    }

    /// Freezes cursor output briefly on touchscreen button touchDown so thumb impact never nudges the pointer.
    func notifyButtonTouchDown() {
        let ts = lastMotionTimestamp > 0 ? lastMotionTimestamp : ProcessInfo.processInfo.systemUptime
        processor.notifyButtonTouchDown(at: ts)
    }

    /// Requests immediate reference-frame recenter and flashes confirmation feedback.
    func recenterNow() {
        processor.requestManualRecenter()
        lastSentQuantizedX = nil
        lastSentQuantizedY = nil
        telemetry.previewPoint = CGPoint(x: 0.5, y: 0.5)
        telemetry.yawDegrees = 0
        telemetry.pitchDegrees = 0
        if !isSensorAvailable, effectiveMode == .absoluteRaycast {
            controller?.moveAbsolutePointer(normalizedX: 0.5, normalizedY: 0.5, coalesceable: false)
        }
        triggerRecenterFeedback(reason: .manual)
    }

    /// Allows dragging directly inside the radar card (handy in Simulator or for precision touch nudging).
    func handleRadarTouch(normalizedPoint: CGPoint) {
        let clampedX = max(0.0, min(1.0, Double(normalizedPoint.x)))
        let clampedY = max(0.0, min(1.0, Double(normalizedPoint.y)))
        telemetry.previewPoint = CGPoint(x: clampedX, y: clampedY)
        if effectiveMode == .absoluteRaycast {
            controller?.moveAbsolutePointer(normalizedX: clampedX, normalizedY: clampedY, coalesceable: true)
        }
    }

    // MARK: - BLE HID Mouse Button & Wheel Routing
    //
    // Buttons, drags, and scroll route through Report ID 1 (Relative Mouse), while unpressed
    // point-and-shoot aiming routes through Report ID 8 (Absolute Mouse).

    func setButton(_ button: MouseButtons, pressed: Bool) {
        if pressed {
            notifyButtonTouchDown()
        }
        controller?.setMouseButton(button, pressed: pressed)
        if !pressed, controller?.pressedMouseButtons.isEmpty ?? true {
            lastSentQuantizedX = nil
            lastSentQuantizedY = nil
            controller?.resetPointerAccumulators()
        }
    }

    func clickButton(_ button: MouseButtons) {
        notifyButtonTouchDown()
        controller?.clickMouse(button)
    }

    func setDragLock(_ locked: Bool) {
        notifyButtonTouchDown()
        controller?.setDragLock(locked)
        if controller?.pressedMouseButtons.isEmpty ?? true {
            lastSentQuantizedX = nil
            lastSentQuantizedY = nil
            controller?.resetPointerAccumulators()
        }
    }

    func toggleDragLock() {
        setDragLock(!(controller?.isDragLocked ?? false))
    }

    func scrollWheel(delta: Int8) {
        guard delta != 0 else { return }
        controller?.scrollWheel(delta: delta)
    }

    // MARK: - Private Sample Processing

    private func currentAirMouseOrientation() -> AirMouseDeviceOrientation? {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return nil
        }
        switch scene.effectiveGeometry.interfaceOrientation {
        case .portrait:
            return .portrait
        case .landscapeLeft:
            return .landscapeLeft
        case .landscapeRight:
            return .landscapeRight
        case .portraitUpsideDown:
            return .portraitUpsideDown
        default:
            return nil
        }
    }

    private func syncInterfaceOrientation() {
        if let resolved = currentAirMouseOrientation(), processor.configuration.orientation != resolved {
            processor.configuration.orientation = resolved
            lastSentQuantizedX = nil
            lastSentQuantizedY = nil
        }
    }

    private func processSample(_ motion: CMDeviceMotion) {
        guard UIApplication.shared.applicationState == .active else {
            stop()
            return
        }
        syncInterfaceOrientation()
        lastMotionTimestamp = motion.timestamp
        let q = motion.attitude.quaternion
        let r = motion.rotationRate
        let a = motion.userAcceleration
        let g = motion.gravity

        let sample = AirMouseMotionSample(
            timestamp: motion.timestamp,
            attitude: MotionQuaternion(x: q.x, y: q.y, z: q.z, w: q.w),
            rotationRate: MotionVec3(x: r.x, y: r.y, z: r.z),
            userAcceleration: MotionVec3(x: a.x, y: a.y, z: a.z),
            gravity: MotionVec3(x: g.x, y: g.y, z: g.z)
        )

        let paused = isEffectivelyPaused
        let isDragging = !(controller?.pressedMouseButtons.isEmpty ?? true)
        let output = processor.process(sample, isPaused: paused, isDragging: isDragging)

        // Throttle visual telemetry updates to ~30 Hz while keeping transmission at full 100 Hz.
        if output.recentered != nil || (motion.timestamp - lastTelemetryUpdateTimestamp) >= telemetryUpdateInterval {
            lastTelemetryUpdateTimestamp = motion.timestamp
            telemetry.previewPoint = CGPoint(x: output.previewPoint.x, y: output.previewPoint.y)
            telemetry.yawDegrees = output.yawDegrees
            telemetry.pitchDegrees = output.pitchDegrees
        }

        if let reason = output.recentered {
            lastSentQuantizedX = nil
            lastSentQuantizedY = nil
            if reason == .shake || reason == .manual {
                triggerRecenterFeedback(reason: reason)
            }
        }

        if let absPos = output.absolutePosition, effectiveMode == .absoluteRaycast, !isDragging {
            let qx = AbsoluteMouseReport.encodeNormalized(absPos.x)
            let qy = AbsoluteMouseReport.encodeNormalized(absPos.y)
            let forceSend = output.recentered != nil
            if forceSend || qx != lastSentQuantizedX || qy != lastSentQuantizedY {
                lastSentQuantizedX = qx
                lastSentQuantizedY = qy
                controller?.moveAbsolutePointer(
                    normalizedX: absPos.x,
                    normalizedY: absPos.y,
                    coalesceable: !forceSend
                )
            }
        } else if let delta = output.relativeDelta {
            controller?.movePointer(dx: delta.x, dy: delta.y)
        }

        // Update live status pill only on discrete transitions to avoid unnecessary SwiftUI redraws
        let nextStatus: AirMouseTrackingStatus
        if isRecenterFlashActive {
            nextStatus = .recenteredFlash
        } else if output.isSettlingShake {
            nextStatus = .settlingShake
        } else if output.isSuppressedForShake {
            nextStatus = .shakeSuppressed
        } else if paused {
            nextStatus = (holdToAimEnabled && !userPaused && !clutchHeld && !typingPaused) ? .holdToAimWaiting : .paused
        } else if output.isStabilizingClick {
            nextStatus = .stabilizingClick
        } else {
            nextStatus = .active
        }
        if status != nextStatus {
            status = nextStatus
        }
    }

    private func triggerRecenterFeedback(reason: AirMouseRecenterReason) {
        lastRecenterReason = reason
        isRecenterFlashActive = true
        status = .recenteredFlash

        if UserDefaults.standard.bool(forKey: AppSettingsKey.hapticsEnabled) {
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(.success)
        }

        recenterFlashTask?.cancel()
        recenterFlashTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_150_000_000)
            guard let self, !Task.isCancelled else { return }
            self.isRecenterFlashActive = false
            self.refreshRestingStatus()
        }
    }

    private func refreshRestingStatus() {
        if !isSensorAvailable {
            status = .sensorUnavailable
            return
        }
        if isRecenterFlashActive {
            status = .recenteredFlash
            return
        }
        if isEffectivelyPaused {
            status = (holdToAimEnabled && !userPaused && !clutchHeld && !typingPaused) ? .holdToAimWaiting : .paused
        } else {
            status = .active
        }
    }
}
