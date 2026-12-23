import Foundation

/// Lightweight 3D vector in CoreMotion's right-handed coordinate convention.
public struct MotionVec3: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var z: Double

    public static let zero = MotionVec3(x: 0, y: 0, z: 0)
    public static let unitX = MotionVec3(x: 1, y: 0, z: 0)
    public static let unitY = MotionVec3(x: 0, y: 1, z: 0)
    public static let unitZ = MotionVec3(x: 0, y: 0, z: 1)

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var lengthSquared: Double {
        x * x + y * y + z * z
    }

    public var length: Double {
        sqrt(lengthSquared)
    }

    public func normalized(fallback: MotionVec3 = .unitY) -> MotionVec3 {
        let len = length
        guard len > 1e-9, len.isFinite else { return fallback }
        return MotionVec3(x: x / len, y: y / len, z: z / len)
    }

    public func dot(_ other: MotionVec3) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: MotionVec3) -> MotionVec3 {
        MotionVec3(
            x: y * other.z - z * other.y,
            y: z * other.x - x * other.z,
            z: x * other.y - y * other.x
        )
    }

    public static func + (lhs: MotionVec3, rhs: MotionVec3) -> MotionVec3 {
        MotionVec3(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    public static func - (lhs: MotionVec3, rhs: MotionVec3) -> MotionVec3 {
        MotionVec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    public static func * (lhs: MotionVec3, scalar: Double) -> MotionVec3 {
        MotionVec3(x: lhs.x * scalar, y: lhs.y * scalar, z: lhs.z * scalar)
    }
}

/// Unit quaternion matching Apple CoreMotion's `CMQuaternion` convention:
/// rotates a vector from Device Body Frame into the World Reference Frame (`+Z` vertical up).
public struct MotionQuaternion: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var z: Double
    public var w: Double

    public static let identity = MotionQuaternion(x: 0, y: 0, z: 0, w: 1)

    public init(x: Double, y: Double, z: Double, w: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    public static func fromAxisAngle(axis: MotionVec3, angleRadians: Double) -> MotionQuaternion {
        let unit = axis.normalized(fallback: .unitZ)
        let half = angleRadians * 0.5
        let s = sin(half)
        return MotionQuaternion(
            x: unit.x * s,
            y: unit.y * s,
            z: unit.z * s,
            w: cos(half)
        )
    }

    public var normalized: MotionQuaternion {
        let len = sqrt(x * x + y * y + z * z + w * w)
        guard len > 1e-9, len.isFinite else { return .identity }
        return MotionQuaternion(x: x / len, y: y / len, z: z / len, w: w / len)
    }

    public var inverse: MotionQuaternion {
        let q = normalized
        return MotionQuaternion(x: -q.x, y: -q.y, z: -q.z, w: q.w)
    }

    public static func * (lhs: MotionQuaternion, rhs: MotionQuaternion) -> MotionQuaternion {
        MotionQuaternion(
            x: lhs.w * rhs.x + lhs.x * rhs.w + lhs.y * rhs.z - lhs.z * rhs.y,
            y: lhs.w * rhs.y - lhs.x * rhs.z + lhs.y * rhs.w + lhs.z * rhs.x,
            z: lhs.w * rhs.z + lhs.x * rhs.y - lhs.y * rhs.x + lhs.z * rhs.w,
            w: lhs.w * rhs.w - lhs.x * rhs.x - lhs.y * rhs.y - lhs.z * rhs.z
        ).normalized
    }

    /// Rotates a 3D vector using `q * (0, v) * q^-1`.
    public func rotate(_ v: MotionVec3) -> MotionVec3 {
        let q = normalized
        let u = MotionVec3(x: q.x, y: q.y, z: q.z)
        let t = u.cross(v) * 2.0
        return v + t * q.w + u.cross(t)
    }
}

/// Snapshot of 6-axis IMU telemetry for a single motion tick.
public struct AirMouseMotionSample: Sendable, Equatable {
    public var timestamp: TimeInterval
    public var attitude: MotionQuaternion
    public var rotationRate: MotionVec3
    public var userAcceleration: MotionVec3
    public var gravity: MotionVec3

    public init(
        timestamp: TimeInterval,
        attitude: MotionQuaternion,
        rotationRate: MotionVec3 = .zero,
        userAcceleration: MotionVec3 = .zero,
        gravity: MotionVec3 = MotionVec3(x: 0, y: 0, z: -1)
    ) {
        self.timestamp = timestamp
        self.attitude = attitude
        self.rotationRate = rotationRate
        self.userAcceleration = userAcceleration
        self.gravity = gravity
    }
}

/// Pointer tracking strategy for the Air Mouse surface.
public enum AirMouseTrackingMode: String, CaseIterable, Identifiable, Sendable {
    /// Point-and-shoot 3D raycast to normalized absolute coordinates `0...32767` (Report ID 8).
    case absoluteRaycast
    /// World-space gravity-aligned angular velocity to relative mouse deltas (Report ID 1).
    case relativeAngular

    public var id: String { rawValue }
}

/// Reason a reference frame recenter occurred.
public enum AirMouseRecenterReason: Sendable, Equatable {
    case initial
    case manual
    case shake
}

/// Normalized or delta 2D point value.
public struct AirMousePoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public static let zero = AirMousePoint(x: 0, y: 0)
    public static let center = AirMousePoint(x: 0.5, y: 0.5)

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// UI orientation of the iOS device so Air Mouse aiming aligns with the screen's visual top edge
/// (pointing away from the user toward the display) in both portrait and landscape grips.
public enum AirMouseDeviceOrientation: String, CaseIterable, Sendable, Equatable {
    case portrait
    case landscapeLeft
    case landscapeRight
    case portraitUpsideDown

    /// Unit vector in CoreMotion Device Body Frame pointing toward the visual top edge of the UI:
    /// - `.portrait`: `+Y` (earpiece/Dynamic Island at top)
    /// - `.landscapeRight`: `+X` (rotated 90° CCW, earpiece on left, portrait right edge at top)
    /// - `.landscapeLeft`: `-X` (rotated 90° CW, earpiece on right, portrait left edge at top)
    /// - `.portraitUpsideDown`: `-Y`
    public var screenTopAxisBody: MotionVec3 {
        switch self {
        case .portrait:
            return MotionVec3(x: 0, y: 1, z: 0)
        case .landscapeRight:
            return MotionVec3(x: 1, y: 0, z: 0)
        case .landscapeLeft:
            return MotionVec3(x: -1, y: 0, z: 0)
        case .portraitUpsideDown:
            return MotionVec3(x: 0, y: -1, z: 0)
        }
    }
}

/// Configurable parameters for the Air Mouse processing pipeline.
public struct AirMouseConfiguration: Sendable, Equatable {
    public var mode: AirMouseTrackingMode
    public var orientation: AirMouseDeviceOrientation
    /// Total horizontal field-of-view cone (degrees) mapped from left to right screen edge in absolute mode.
    /// Default 44° = ±22° elbow/wrist sweep from center to screen edge.
    public var horizontalFOVDegrees: Double
    /// Virtual screen aspect ratio used to derive vertical FOV from horizontal FOV (default 16:9).
    public var aspectRatio: Double
    /// Relative HID counts corresponding to one full screen width while dragging in absolute mode.
    /// Used so drags emit native Relative Mouse reports (Report ID 1), fixing macOS IOHIDEventSystem
    /// continuous-drag drops on absolute mouse collections while staying 1:1 with the configured FOV.
    public var absoluteDragScreenWidthCounts: Double
    /// Sensitivity multiplier for relative angular velocity mode (`0.3...3.0`, default `1.0`).
    public var relativeSensitivity: Double
    /// Smoothing strength (`0.0` = minimal lag, `1.0` = balanced 1€ filter, `2.0` = extra steady).
    public var smoothingStrength: Double
    /// Anti-tap-jitter freeze window right after a touchscreen mouse button is pressed down (seconds).
    public var clickStabilizeDuration: TimeInterval
    /// Angular escape threshold (degrees) to immediately break click stabilization during intentional drag.
    public var clickEscapeAngleDegrees: Double
    /// Enables vigorous shake detection to recenter the aiming reference frame.
    public var shakeToRecenterEnabled: Bool
    /// Minimum linear acceleration peak (in g) counted as part of an intentional shake oscillation.
    public var shakeAccelerationThresholdG: Double
    /// Linear acceleration threshold (in g) above which cursor updates are immediately suppressed so
    /// the start of a shake never flings the cursor across the screen.
    public var shakeSuppressThresholdG: Double
    /// Number of alternating-direction acceleration peaks required within `shakeWindowDuration`.
    public var shakeRequiredPeaks: Int
    /// Rolling time window (seconds) for counting alternating shake peaks.
    public var shakeWindowDuration: TimeInterval
    /// Calm settle period (seconds) after shake trigger before locking the new center reference frame.
    public var shakeSettleDuration: TimeInterval
    /// Maximum wait (seconds) after shake trigger before forcibly locking the new reference frame.
    public var shakeSettleMaxWait: TimeInterval
    public var invertX: Bool
    public var invertY: Bool

    public init(
        mode: AirMouseTrackingMode = .absoluteRaycast,
        orientation: AirMouseDeviceOrientation = .portrait,
        horizontalFOVDegrees: Double = 44.0,
        aspectRatio: Double = 16.0 / 9.0,
        absoluteDragScreenWidthCounts: Double = 1500.0,
        relativeSensitivity: Double = 1.0,
        smoothingStrength: Double = 1.0,
        clickStabilizeDuration: TimeInterval = 0.13,
        clickEscapeAngleDegrees: Double = 2.4,
        shakeToRecenterEnabled: Bool = true,
        shakeAccelerationThresholdG: Double = 1.15,
        shakeSuppressThresholdG: Double = 0.90,
        shakeRequiredPeaks: Int = 3,
        shakeWindowDuration: TimeInterval = 0.55,
        shakeSettleDuration: TimeInterval = 0.14,
        shakeSettleMaxWait: TimeInterval = 0.45,
        invertX: Bool = false,
        invertY: Bool = false
    ) {
        self.mode = mode
        self.orientation = orientation
        self.horizontalFOVDegrees = max(16.0, min(90.0, horizontalFOVDegrees))
        self.aspectRatio = max(1.0, min(3.5, aspectRatio))
        self.absoluteDragScreenWidthCounts = max(400.0, min(4000.0, absoluteDragScreenWidthCounts))
        self.relativeSensitivity = max(0.3, min(3.0, relativeSensitivity))
        self.smoothingStrength = max(0.0, min(2.0, smoothingStrength))
        self.clickStabilizeDuration = max(0.0, min(0.3, clickStabilizeDuration))
        self.clickEscapeAngleDegrees = max(0.5, min(10.0, clickEscapeAngleDegrees))
        self.shakeToRecenterEnabled = shakeToRecenterEnabled
        self.shakeAccelerationThresholdG = max(0.6, shakeAccelerationThresholdG)
        self.shakeSuppressThresholdG = max(0.4, min(shakeSuppressThresholdG, shakeAccelerationThresholdG))
        self.shakeRequiredPeaks = max(2, shakeRequiredPeaks)
        self.shakeWindowDuration = max(0.2, shakeWindowDuration)
        self.shakeSettleDuration = max(0.0, shakeSettleDuration)
        self.shakeSettleMaxWait = max(shakeSettleDuration, shakeSettleMaxWait)
        self.invertX = invertX
        self.invertY = invertY
    }

    public var verticalFOVDegrees: Double {
        let halfH = (horizontalFOVDegrees * 0.5) * .pi / 180.0
        let halfV = atan(tan(halfH) / aspectRatio)
        return (halfV * 2.0) * 180.0 / .pi
    }
}

/// Output emitted by `AirMouseProcessor` on each IMU sample.
public struct AirMouseOutput: Sendable, Equatable {
    public var absolutePosition: AirMousePoint?
    public var relativeDelta: AirMousePoint?
    public var previewPoint: AirMousePoint
    public var isSuppressedForShake: Bool
    public var isSettlingShake: Bool
    public var isStabilizingClick: Bool
    public var recentered: AirMouseRecenterReason?
    public var yawDegrees: Double
    public var pitchDegrees: Double

    public init(
        absolutePosition: AirMousePoint? = nil,
        relativeDelta: AirMousePoint? = nil,
        previewPoint: AirMousePoint = .center,
        isSuppressedForShake: Bool = false,
        isSettlingShake: Bool = false,
        isStabilizingClick: Bool = false,
        recentered: AirMouseRecenterReason? = nil,
        yawDegrees: Double = 0,
        pitchDegrees: Double = 0
    ) {
        self.absolutePosition = absolutePosition
        self.relativeDelta = relativeDelta
        self.previewPoint = previewPoint
        self.isSuppressedForShake = isSuppressedForShake
        self.isSettlingShake = isSettlingShake
        self.isStabilizingClick = isStabilizingClick
        self.recentered = recentered
        self.yawDegrees = yawDegrees
        self.pitchDegrees = pitchDegrees
    }
}

/// Adaptive One-Euro (1€) low-pass filter (Casiez et al., CHI 2012).
///
/// Strongly smooths physiological hand tremor during slow aiming while opening its cutoff
/// frequency automatically during rapid arm sweeps to eliminate perceived latency.
public struct OneEuroFilter: Sendable {
    public var minCutoff: Double
    public var beta: Double
    public var dCutoff: Double

    private var lastValue: Double?
    private var lastDerivative: Double = 0

    public init(minCutoff: Double = 1.8, beta: Double = 20.0, dCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.dCutoff = dCutoff
    }

    public mutating func reset(to value: Double? = nil) {
        lastValue = value
        lastDerivative = 0
    }

    public mutating func filter(_ value: Double, dt: TimeInterval) -> Double {
        guard value.isFinite else { return lastValue ?? 0 }
        guard let previous = lastValue, dt > 1e-5, dt < 0.5 else {
            lastValue = value
            lastDerivative = 0
            return value
        }

        let rawDerivative = (value - previous) / dt
        let alphaD = Self.smoothingFactor(dt: dt, cutoff: dCutoff)
        let filteredDerivative = lastDerivative + alphaD * (rawDerivative - lastDerivative)
        lastDerivative = filteredDerivative

        let adaptiveCutoff = max(0.05, minCutoff + beta * abs(filteredDerivative))
        let alpha = Self.smoothingFactor(dt: dt, cutoff: adaptiveCutoff)
        let filtered = previous + alpha * (value - previous)
        lastValue = filtered
        return filtered
    }

    private static func smoothingFactor(dt: TimeInterval, cutoff: Double) -> Double {
        let tau = 1.0 / (2.0 * .pi * max(0.01, cutoff))
        return 1.0 / (1.0 + tau / dt)
    }
}

/// Pure-Swift 6-DOF Air Mouse engine supporting:
/// - Roll-invariant 3D raycast onto a gravity-aligned virtual screen plane (Absolute HID Mode)
/// - World-space gravity-aligned angular velocity mapping (Relative HID Fallback Mode)
/// - One-Euro adaptive anti-tremor filtering
/// - Touchscreen click stabilization freeze with intentional-drag escape
/// - Vigorous shake-to-recenter detection with pre-shake cursor suppression
public struct AirMouseProcessor: Sendable {
    private struct ReferenceFrame: Sendable {
        /// Horizontal unit vector pointing toward screen center in World Frame (`z == 0`).
        let worldForward: MotionVec3
        /// Horizontal unit vector pointing right across screen in World Frame (`z == 0`).
        let worldRight: MotionVec3
        /// World vertical up vector `(0, 0, 1)`.
        let worldUp: MotionVec3
        /// Calibrated aiming laser beam frozen in the phone's local Body Frame.
        /// Works seamlessly across flat remote grips (0°) through upright viewing tilts (90°).
        let calibratedBeamBody: MotionVec3
    }

    private struct ShakePeak: Sendable {
        let timestamp: TimeInterval
        let vector: MotionVec3
    }

    public var configuration: AirMouseConfiguration {
        didSet {
            if configuration.orientation != oldValue.orientation, reference != nil {
                requestManualRecenter()
            }
            updateFilterTuning()
        }
    }

    private var reference: ReferenceFrame?
    private var pendingManualRecenter = false
    private var lastTimestamp: TimeInterval?

    // Filters for absolute normalized screen coords [0, 1]
    private var absFilterX = OneEuroFilter(minCutoff: 1.8, beta: 20.0, dCutoff: 1.0)
    private var absFilterY = OneEuroFilter(minCutoff: 1.8, beta: 20.0, dCutoff: 1.0)

    // Filters for relative world-space angular rates (rad/s)
    private var relFilterX = OneEuroFilter(minCutoff: 2.4, beta: 3.5, dCutoff: 1.0)
    private var relFilterY = OneEuroFilter(minCutoff: 2.4, beta: 3.5, dCutoff: 1.0)

    // Last emitted normalized absolute position & unclamped filtered coordinates for seamless relative drag
    private var currentAbsolutePoint: AirMousePoint = .center
    private var lastFilteredUnclampedX: Double = 0.5
    private var lastFilteredUnclampedY: Double = 0.5
    private var lastRawYawDegrees: Double = 0
    private var lastRawPitchDegrees: Double = 0

    // Click stabilization state
    private var clickFreezeUntil: TimeInterval = 0
    private var clickFreezeAnchorYaw: Double = 0
    private var clickFreezeAnchorPitch: Double = 0
    private var clickFrozenPoint: AirMousePoint = .center

    // Shake-to-recenter state
    private var shakePeaks: [ShakePeak] = []
    private var shakeCooldownUntil: TimeInterval = 0
    private var shakeTriggeredAt: TimeInterval?
    private var calmSince: TimeInterval?

    public init(configuration: AirMouseConfiguration = AirMouseConfiguration()) {
        self.configuration = configuration
        updateFilterTuning()
    }

    public var hasReference: Bool {
        reference != nil
    }

    /// Requests a manual recenter on the next incoming IMU sample.
    public mutating func requestManualRecenter() {
        pendingManualRecenter = true
        shakeTriggeredAt = nil
        calmSince = nil
        shakePeaks.removeAll()
    }

    /// Resets all reference, filter, click-freeze, and shake states.
    public mutating func reset() {
        reference = nil
        pendingManualRecenter = false
        lastTimestamp = nil
        absFilterX.reset(to: 0.5)
        absFilterY.reset(to: 0.5)
        relFilterX.reset(to: 0)
        relFilterY.reset(to: 0)
        currentAbsolutePoint = .center
        lastFilteredUnclampedX = 0.5
        lastFilteredUnclampedY = 0.5
        lastRawYawDegrees = 0
        lastRawPitchDegrees = 0
        clickFreezeUntil = 0
        shakePeaks.removeAll()
        shakeCooldownUntil = 0
        shakeTriggeredAt = nil
        calmSince = nil
    }

    /// Activates the short anti-tap-jitter stabilization lock when the user touches a mouse button.
    public mutating func notifyButtonTouchDown(at timestamp: TimeInterval) {
        guard configuration.clickStabilizeDuration > 0 else { return }
        clickFreezeUntil = timestamp + configuration.clickStabilizeDuration
        clickFreezeAnchorYaw = lastRawYawDegrees
        clickFreezeAnchorPitch = lastRawPitchDegrees
        clickFrozenPoint = currentAbsolutePoint
    }

    /// Processes a single 6-DOF IMU sample and returns cursor output and state flags.
    ///
    /// When `isDragging` is `true` in `.absoluteRaycast` mode, emits continuous unclamped `relativeDelta`
    /// counts (for Report ID 1) instead of `absolutePosition` (Report ID 8) so macOS & Windows sustain
    /// uninterrupted drag operations while preserving point-and-shoot absolute positioning when unpressed.
    public mutating func process(
        _ sample: AirMouseMotionSample,
        isPaused: Bool = false,
        isDragging: Bool = false
    ) -> AirMouseOutput {
        let dt: TimeInterval
        if let prev = lastTimestamp {
            let rawDt = sample.timestamp - prev
            dt = (rawDt > 1e-4 && rawDt < 0.5) ? rawDt : (1.0 / 100.0)
        } else {
            dt = 1.0 / 100.0
        }
        lastTimestamp = sample.timestamp

        // 1. Handle initial calibration or explicit manual recenter immediately.
        if reference == nil || pendingManualRecenter {
            let reason: AirMouseRecenterReason = reference == nil ? .initial : .manual
            pendingManualRecenter = false
            lockReference(from: sample.attitude)
            return AirMouseOutput(
                absolutePosition: (!isPaused && !isDragging && configuration.mode == .absoluteRaycast) ? .center : nil,
                relativeDelta: nil,
                previewPoint: .center,
                recentered: reason,
                yawDegrees: 0,
                pitchDegrees: 0
            )
        }

        // 2. Vigorous shake-to-recenter state machine (with pre-shake output suppression).
        let accelMag = sample.userAcceleration.length
        let gyroMag = sample.rotationRate.length

        if let triggerTime = shakeTriggeredAt {
            // Wait briefly for hand to settle back toward screen center after the shake.
            let isCalm = accelMag < 0.38 && gyroMag < 1.35
            if isCalm {
                if calmSince == nil {
                    calmSince = sample.timestamp
                }
            } else {
                calmSince = nil
            }

            let settledLongEnough = calmSince.map { sample.timestamp - $0 >= configuration.shakeSettleDuration } ?? false
            let timedOut = (sample.timestamp - triggerTime) >= configuration.shakeSettleMaxWait

            if settledLongEnough || timedOut {
                shakeTriggeredAt = nil
                calmSince = nil
                shakePeaks.removeAll()
                shakeCooldownUntil = sample.timestamp + 0.45
                lockReference(from: sample.attitude)
                return AirMouseOutput(
                    absolutePosition: (!isPaused && !isDragging && configuration.mode == .absoluteRaycast) ? .center : nil,
                    relativeDelta: nil,
                    previewPoint: .center,
                    isSuppressedForShake: false,
                    isSettlingShake: false,
                    recentered: .shake,
                    yawDegrees: 0,
                    pitchDegrees: 0
                )
            }

            return AirMouseOutput(
                absolutePosition: nil,
                relativeDelta: nil,
                previewPoint: currentAbsolutePoint,
                isSuppressedForShake: true,
                isSettlingShake: true,
                yawDegrees: lastRawYawDegrees,
                pitchDegrees: lastRawPitchDegrees
            )
        }

        if configuration.shakeToRecenterEnabled && sample.timestamp >= shakeCooldownUntil {
            updateShakePeaks(sample: sample, accelMag: accelMag)
            if shakePeaks.count >= configuration.shakeRequiredPeaks {
                shakeTriggeredAt = sample.timestamp
                calmSince = nil
                shakePeaks.removeAll()
                return AirMouseOutput(
                    absolutePosition: nil,
                    relativeDelta: nil,
                    previewPoint: currentAbsolutePoint,
                    isSuppressedForShake: true,
                    isSettlingShake: true,
                    yawDegrees: lastRawYawDegrees,
                    pitchDegrees: lastRawPitchDegrees
                )
            }
            if accelMag >= configuration.shakeSuppressThresholdG {
                // High linear jolt detected: freeze cursor before shake peaks accumulate so it never flings.
                return AirMouseOutput(
                    absolutePosition: nil,
                    relativeDelta: nil,
                    previewPoint: currentAbsolutePoint,
                    isSuppressedForShake: true,
                    yawDegrees: lastRawYawDegrees,
                    pitchDegrees: lastRawPitchDegrees
                )
            }
        }

        // 3. Compute exact pointing angles relative to reference frame (used for both abs mode and click escape).
        guard let ref = reference else {
            return AirMouseOutput(previewPoint: .center)
        }
        let ray = sample.attitude.rotate(ref.calibratedBeamBody)
        let rForward = ray.dot(ref.worldForward)
        let rRight = ray.dot(ref.worldRight)
        let rUp = ray.dot(ref.worldUp)

        let rawYawRad = atan2(rRight, rForward)
        let rawPitchRad = atan2(rUp, hypot(rForward, rRight))
        let yawDeg = rawYawRad * 180.0 / .pi
        let pitchDeg = rawPitchRad * 180.0 / .pi
        lastRawYawDegrees = yawDeg
        lastRawPitchDegrees = pitchDeg

        // 4. Click stabilization freeze with automatic escape on intentional drag motion.
        var stabilizingClick = false
        if sample.timestamp < clickFreezeUntil {
            let escapeDist = hypot(yawDeg - clickFreezeAnchorYaw, pitchDeg - clickFreezeAnchorPitch)
            if escapeDist < configuration.clickEscapeAngleDegrees {
                stabilizingClick = true
            } else {
                clickFreezeUntil = 0
            }
        }

        if isPaused {
            return AirMouseOutput(
                absolutePosition: nil,
                relativeDelta: nil,
                previewPoint: currentAbsolutePoint,
                isStabilizingClick: stabilizingClick,
                yawDegrees: yawDeg,
                pitchDegrees: pitchDeg
            )
        }

        if stabilizingClick {
            return AirMouseOutput(
                absolutePosition: nil,
                relativeDelta: nil,
                previewPoint: clickFrozenPoint,
                isStabilizingClick: true,
                yawDegrees: yawDeg,
                pitchDegrees: pitchDeg
            )
        }

        // 5. Mode-specific pointer output.
        switch configuration.mode {
        case .absoluteRaycast:
            let halfFovX = max(1e-4, (configuration.horizontalFOVDegrees * 0.5) * .pi / 180.0)
            let halfFovY = max(1e-4, (configuration.verticalFOVDegrees * 0.5) * .pi / 180.0)

            let signedYaw = configuration.invertX ? -rawYawRad : rawYawRad
            let signedPitch = configuration.invertY ? -rawPitchRad : rawPitchRad

            // Unclamped normalized linear screen coordinates (0.0...1.0 across configured FOV, smooth past edges).
            let unclampedLinearX = 0.5 + 0.5 * (signedYaw / halfFovX)
            let unclampedLinearY = 0.5 - 0.5 * (signedPitch / halfFovY)

            let filteredX: Double
            let filteredY: Double
            if configuration.smoothingStrength > 0.01 {
                filteredX = absFilterX.filter(unclampedLinearX, dt: dt)
                filteredY = absFilterY.filter(unclampedLinearY, dt: dt)
            } else {
                filteredX = unclampedLinearX
                filteredY = unclampedLinearY
            }

            let deltaLinearX = filteredX - lastFilteredUnclampedX
            let deltaLinearY = filteredY - lastFilteredUnclampedY
            lastFilteredUnclampedX = filteredX
            lastFilteredUnclampedY = filteredY

            // Flat-plane perspective projection clamped to [0, 1] for absolute hover & radar preview.
            let clampedSignedX = max(-1.0, min(1.0, (filteredX - 0.5) * 2.0))
            let clampedSignedY = max(-1.0, min(1.0, (0.5 - filteredY) * 2.0))
            let tanHalfX = max(1e-4, tan(halfFovX))
            let tanHalfY = max(1e-4, tan(halfFovY))
            let outX = max(0.0, min(1.0, 0.5 + 0.5 * (tan(clampedSignedX * halfFovX) / tanHalfX)))
            let outY = max(0.0, min(1.0, 0.5 - 0.5 * (tan(clampedSignedY * halfFovY) / tanHalfY)))
            let point = AirMousePoint(x: outX, y: outY)
            currentAbsolutePoint = point

            if isDragging {
                // Emit continuous relative drag deltas (Report ID 1) so macOS & Windows sustain drag seamlessly.
                let dragScaleX = configuration.absoluteDragScreenWidthCounts
                let dragScaleY = dragScaleX / configuration.aspectRatio
                let dx = deltaLinearX * dragScaleX
                let dy = deltaLinearY * dragScaleY
                let delta: AirMousePoint? = (abs(dx) > 1e-4 || abs(dy) > 1e-4)
                    ? AirMousePoint(x: dx, y: dy)
                    : nil
                return AirMouseOutput(
                    absolutePosition: nil,
                    relativeDelta: delta,
                    previewPoint: point,
                    yawDegrees: yawDeg,
                    pitchDegrees: pitchDeg
                )
            }

            return AirMouseOutput(
                absolutePosition: point,
                relativeDelta: nil,
                previewPoint: point,
                yawDegrees: yawDeg,
                pitchDegrees: pitchDeg
            )

        case .relativeAngular:
            // Project body angular velocity into gravity-aligned World Space so wrist roll never skews cursor axes.
            let omegaWorld = sample.attitude.rotate(sample.rotationRate)
            let curForward = Self.horizontalForward(for: sample.attitude, orientation: configuration.orientation)
            let curRight = curForward.cross(.unitZ).normalized(fallback: .unitX)

            // Right-hand rule around +Z_world: turning right is negative Z rotation -> negate for +X screen.
            var yawRate = -omegaWorld.z
            // Right-hand rule around curRight: pitching nose up is positive -> negate for -Y screen (upward).
            var pitchDownRate = -omegaWorld.dot(curRight)

            if configuration.invertX { yawRate = -yawRate }
            if configuration.invertY { pitchDownRate = -pitchDownRate }

            let deadzoneRadPerSec = 0.028 // ~1.6 deg/s suppresses micro-tremor at rest
            let speedMag = hypot(yawRate, pitchDownRate)
            if speedMag <= deadzoneRadPerSec {
                yawRate = 0
                pitchDownRate = 0
            } else {
                // Smooth radial deadzone subtraction to avoid jump discontinuity at threshold
                let scale = (speedMag - deadzoneRadPerSec) / speedMag
                yawRate *= scale
                pitchDownRate *= scale
            }

            let filteredYawRate: Double
            let filteredPitchRate: Double
            if configuration.smoothingStrength > 0.01 {
                filteredYawRate = relFilterX.filter(yawRate, dt: dt)
                filteredPitchRate = relFilterY.filter(pitchDownRate, dt: dt)
            } else {
                filteredYawRate = yawRate
                filteredPitchRate = pitchDownRate
            }

            // Base scale: ~900 HID counts per radian at 1.0x sensitivity for snappy Retina/4K sweeps.
            let pixelsPerRad = 900.0 * configuration.relativeSensitivity
            let dx = filteredYawRate * dt * pixelsPerRad
            let dy = filteredPitchRate * dt * pixelsPerRad

            // Radar preview deflects gently from center proportionally to instantaneous angular rate.
            let preview = AirMousePoint(
                x: max(0.08, min(0.92, 0.5 + filteredYawRate * 0.14)),
                y: max(0.08, min(0.92, 0.5 + filteredPitchRate * 0.14))
            )
            currentAbsolutePoint = preview

            let delta: AirMousePoint? = (abs(dx) > 1e-4 || abs(dy) > 1e-4)
                ? AirMousePoint(x: dx, y: dy)
                : nil
            return AirMouseOutput(
                absolutePosition: nil,
                relativeDelta: delta,
                previewPoint: preview,
                yawDegrees: yawDeg,
                pitchDegrees: pitchDeg
            )
        }
    }

    // MARK: - Helpers

    private mutating func lockReference(from attitude: MotionQuaternion) {
        let worldForward = Self.horizontalForward(for: attitude, orientation: configuration.orientation)
        let worldUp = MotionVec3.unitZ
        let worldRight = worldForward.cross(worldUp).normalized(fallback: .unitX)
        let beamBody = attitude.inverse.rotate(worldForward).normalized(fallback: configuration.orientation.screenTopAxisBody)

        reference = ReferenceFrame(
            worldForward: worldForward,
            worldRight: worldRight,
            worldUp: worldUp,
            calibratedBeamBody: beamBody
        )
        absFilterX.reset(to: 0.5)
        absFilterY.reset(to: 0.5)
        relFilterX.reset(to: 0)
        relFilterY.reset(to: 0)
        currentAbsolutePoint = .center
        lastFilteredUnclampedX = 0.5
        lastFilteredUnclampedY = 0.5
        lastRawYawDegrees = 0
        lastRawPitchDegrees = 0
        clickFreezeUntil = 0
    }

    private mutating func updateFilterTuning() {
        let strength = configuration.smoothingStrength
        // Higher smoothingStrength -> lower minCutoff (steadier hover) and gentler beta.
        let absMinCutoff = max(0.6, 2.7 - 0.9 * strength)
        let absBeta = max(6.0, 28.0 - 8.0 * strength)
        absFilterX.minCutoff = absMinCutoff
        absFilterX.beta = absBeta
        absFilterY.minCutoff = absMinCutoff
        absFilterY.beta = absBeta

        let relMinCutoff = max(1.0, 3.4 - 1.0 * strength)
        let relBeta = max(1.5, 4.5 - 1.0 * strength)
        relFilterX.minCutoff = relMinCutoff
        relFilterX.beta = relBeta
        relFilterY.minCutoff = relMinCutoff
        relFilterY.beta = relBeta
    }

    private mutating func updateShakePeaks(sample: AirMouseMotionSample, accelMag: Double) {
        let cutoff = sample.timestamp - configuration.shakeWindowDuration
        shakePeaks.removeAll { $0.timestamp < cutoff }

        guard accelMag >= configuration.shakeAccelerationThresholdG else { return }

        if let last = shakePeaks.last {
            // Require at least 55ms between peaks and an opposing acceleration vector (real back-and-forth shake).
            guard sample.timestamp - last.timestamp >= 0.055 else { return }
            let lastMag = max(1e-6, last.vector.length)
            let cosAngle = sample.userAcceleration.dot(last.vector) / (accelMag * lastMag)
            if cosAngle <= -0.35 {
                shakePeaks.append(ShakePeak(timestamp: sample.timestamp, vector: sample.userAcceleration))
            }
        } else {
            shakePeaks.append(ShakePeak(timestamp: sample.timestamp, vector: sample.userAcceleration))
        }
    }

    /// Computes a singularity-free horizontal forward vector in World Frame (`z == 0`)
    /// across portrait and landscape grips from nose-down (-80°), flat TV remote (0°), to vertical camera aim (+90°).
    static func horizontalForward(
        for attitude: MotionQuaternion,
        orientation: AirMouseDeviceOrientation = .portrait
    ) -> MotionVec3 {
        let topAxis = orientation.screenTopAxisBody
        let topWorld = attitude.rotate(topAxis)
        let backWorld = attitude.rotate(MotionVec3(x: 0, y: 0, z: -1))
        let backWeight = max(0.0, topWorld.z)
        let horiz = MotionVec3(
            x: topWorld.x + backWeight * backWorld.x,
            y: topWorld.y + backWeight * backWorld.y,
            z: 0
        )
        if horiz.lengthSquared > 1e-4 {
            return horiz.normalized(fallback: topAxis)
        }
        let fallbackHoriz = MotionVec3(x: backWorld.x, y: backWorld.y, z: 0)
        return fallbackHoriz.normalized(fallback: topAxis)
    }
}
