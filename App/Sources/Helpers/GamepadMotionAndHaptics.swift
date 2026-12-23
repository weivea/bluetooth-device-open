import BLEHIDOpenCore
import Combine
import CoreHaptics
import CoreMotion
import Foundation
import UIKit

/// CoreHaptics dual-motor rumble engine for BLE Gamepad Output Report ID 7
/// and tactile trigger/button feedback.
@MainActor
final class GamepadHapticsEngine {
    static let shared = GamepadHapticsEngine()

    private var engine: CHHapticEngine?
    private var continuousPlayer: CHHapticPatternPlayer?
    private var isEngineRunning = false

    private init() {}

    var isSupported: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    func prepare() {
        guard isSupported, engine == nil else { return }
        do {
            let created = try CHHapticEngine()
            created.playsHapticsOnly = true
            created.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    self?.isEngineRunning = false
                }
            }
            created.resetHandler = { [weak self] in
                Task { @MainActor in
                    self?.isEngineRunning = false
                    self?.startEngineIfNeeded()
                }
            }
            engine = created
            startEngineIfNeeded()
        } catch {
            engine = nil
        }
    }

    private func startEngineIfNeeded() {
        guard let engine, !isEngineRunning else { return }
        do {
            try engine.start()
            isEngineRunning = true
        } catch {
            isEngineRunning = false
        }
    }

    func stopRumble() {
        try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
        continuousPlayer = nil
    }

    /// Renders a host-sent dual-motor rumble packet (low-frequency left + high-frequency right).
    func playRumble(_ command: GamepadRumbleCommand) {
        guard UserDefaults.standard.bool(forKey: AppSettingsKey.gamepadRumbleEnabled) else { return }
        stopRumble()
        guard !command.isStopped else { return }

        guard isSupported else {
            let heavy = max(command.leftMotor, command.rightMotor) > 140
            UIImpactFeedbackGenerator(style: heavy ? .heavy : .medium).impactOccurred()
            return
        }

        prepare()
        startEngineIfNeeded()
        guard let engine else { return }

        let leftIntensity = Float(command.leftMotor) / 255.0
        let rightIntensity = Float(command.rightMotor) / 255.0
        let duration = TimeInterval(command.durationMilliseconds) / 1000.0
        let gap: TimeInterval = 0.06

        var events: [CHHapticEvent] = []
        for index in 0..<command.repeatCount {
            let start = TimeInterval(index) * (duration + gap)
            if leftIntensity > 0.02 {
                events.append(
                    CHHapticEvent(
                        eventType: .hapticContinuous,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: leftIntensity),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.20)
                        ],
                        relativeTime: start,
                        duration: duration
                    )
                )
            }
            if rightIntensity > 0.02 {
                events.append(
                    CHHapticEvent(
                        eventType: .hapticContinuous,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: rightIntensity),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.85)
                        ],
                        relativeTime: start,
                        duration: duration
                    )
                )
            }
        }

        guard !events.isEmpty else { return }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            continuousPlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    /// Plays a tactile mechanical click scaled by button weight.
    func playButtonClick(sharpness: Float = 0.72, intensity: Float = 0.65) {
        guard UserDefaults.standard.bool(forKey: AppSettingsKey.gamepadRumbleEnabled) else { return }
        guard isSupported else {
            HapticFeedback.light()
            return
        }
        prepare()
        startEngineIfNeeded()
        guard let engine else { return }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: 0
        )
        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            HapticFeedback.light()
        }
    }

    /// Plays a short dual-motor test pulse so the user can feel low + high frequency motors.
    func playTestRumble() {
        playRumble(GamepadRumbleCommand(leftMotor: 215, rightMotor: 160, durationMilliseconds: 260, repeatCount: 2))
    }
}

/// CoreMotion 6-axis Gyroscope / Accelerometer controller mapping device motion onto
/// standard HID Gamepad sticks (Right Stick for Gyro Aim, Left Stick X for Tilt Steering).
@MainActor
final class GamepadMotionController: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var previewVector: CGPoint = .zero

    private let motionManager = CMMotionManager()
    private var neutralTiltX: Double = 0
    private var neutralTiltY: Double = 0
    private var needsCalibration = false

    private var mode: GamepadMotionMode = .off
    private var sensitivity: Double = 1.0
    private var onlyWhenAiming = false
    private weak var controller: HIDDeviceController?

    // Track manual stick inputs so gyro/tilt blends seamlessly with thumb control
    private var manualLeftX: Double = 0
    private var manualLeftY: Double = 0
    private var manualRightX: Double = 0
    private var manualRightY: Double = 0

    func bind(controller: HIDDeviceController) {
        self.controller = controller
    }

    func updateManualLeftStick(x: Double, y: Double) {
        manualLeftX = x
        manualLeftY = y
        if mode != .tiltSteer {
            controller?.setLeftStick(x: x, y: y)
        }
    }

    func updateManualRightStick(x: Double, y: Double) {
        manualRightX = x
        manualRightY = y
        if mode != .gyroAim {
            controller?.setRightStick(x: x, y: y)
        }
    }

    func configure(mode: GamepadMotionMode, sensitivity: Double, onlyWhenAiming: Bool) {
        let modeChanged = self.mode != mode
        self.mode = mode
        self.sensitivity = max(0.3, min(2.5, sensitivity))
        self.onlyWhenAiming = onlyWhenAiming

        if mode == .off {
            stop()
            return
        }
        if modeChanged {
            needsCalibration = true
        }
        startIfNeeded()
    }

    func calibrateCenter() {
        needsCalibration = true
        HapticFeedback.selection()
    }

    func stop() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        isRunning = false
        previewVector = .zero
        if mode == .tiltSteer {
            controller?.setLeftStick(x: manualLeftX, y: manualLeftY)
        } else if mode == .gyroAim {
            controller?.setRightStick(x: manualRightX, y: manualRightY)
        }
    }

    private func startIfNeeded() {
        guard motionManager.isDeviceMotionAvailable else {
            isRunning = false
            return
        }
        guard !motionManager.isDeviceMotionActive else {
            isRunning = true
            return
        }
        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.processMotionSample(motion)
        }
        isRunning = true
    }

    private func processMotionSample(_ motion: CMDeviceMotion) {
        guard let controller else { return }
        let orientation = currentInterfaceOrientation()

        switch mode {
        case .off:
            stop()

        case .gyroAim:
            let aimHeld = controller.gamepadState.isLeftTriggerPressed
            if onlyWhenAiming && !aimHeld {
                previewVector = .zero
                controller.setRightStick(x: manualRightX, y: manualRightY)
                return
            }

            let rate = motion.rotationRate
            // Map phone gyro axes into screen-relative yaw (horizontal look) & pitch (vertical look).
            let rawYaw: Double
            let rawPitch: Double
            switch orientation {
            case .landscapeRight: // Home/USB-C on right, top on left
                rawYaw = -rate.x
                rawPitch = -rate.y
            case .landscapeLeft: // Home/USB-C on left, top on right
                rawYaw = rate.x
                rawPitch = rate.y
            default: // Portrait
                rawYaw = -rate.y
                rawPitch = -rate.x
            }

            let deadzone = 0.08
            let filteredX = abs(rawYaw) < deadzone ? 0 : rawYaw
            let filteredY = abs(rawPitch) < deadzone ? 0 : rawPitch
            let scale = 0.36 * sensitivity
            let gyroX = max(-1.0, min(1.0, filteredX * scale))
            let gyroY = max(-1.0, min(1.0, filteredY * scale))

            previewVector = CGPoint(x: gyroX, y: gyroY)
            controller.setRightStick(
                x: max(-1.0, min(1.0, manualRightX + gyroX)),
                y: max(-1.0, min(1.0, manualRightY + gyroY))
            )

        case .tiltSteer:
            let g = motion.gravity
            // Map phone steering roll (left/right wheel tilt) in current orientation.
            let rawSteer: Double
            let rawPitch: Double
            switch orientation {
            case .landscapeRight:
                rawSteer = g.y
                rawPitch = g.z
            case .landscapeLeft:
                rawSteer = -g.y
                rawPitch = g.z
            default:
                rawSteer = g.x
                rawPitch = g.z
            }

            if needsCalibration {
                neutralTiltX = rawSteer
                neutralTiltY = rawPitch
                needsCalibration = false
            }

            let deltaX = rawSteer - neutralTiltX
            let deadzone = 0.05
            let adjusted = abs(deltaX) < deadzone ? 0 : (deltaX - (deltaX > 0 ? deadzone : -deadzone))
            // ~38 degrees tilt (~0.62 gravity component) reaches full lock at 1.0x sensitivity.
            let steerX = max(-1.0, min(1.0, (adjusted / 0.56) * sensitivity))
            let visualY = max(-1.0, min(1.0, (rawPitch - neutralTiltY) * 1.4))

            previewVector = CGPoint(x: steerX, y: visualY)
            controller.setLeftStick(
                x: max(-1.0, min(1.0, manualLeftX + steerX)),
                y: manualLeftY
            )
        }
    }

    private func currentInterfaceOrientation() -> UIInterfaceOrientation {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })?.interfaceOrientation
            ?? scenes.first?.interfaceOrientation
            ?? .landscapeRight
    }
}
