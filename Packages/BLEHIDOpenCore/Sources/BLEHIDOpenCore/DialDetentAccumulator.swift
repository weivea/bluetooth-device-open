import Foundation

/// Selectable function modes for the pure-BLE CoreHaptics mechanical ratchet dial (`TapticDialView`).
public enum TapticDialMode: UInt8, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case scroll = 0
    case volume = 1
    case zoom = 2
    case timeline = 3
    case tabSwitch = 4
    case undoRedo = 5
    case brightness = 6

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .scroll: return CoreL10n.tr("页面滚动")
        case .volume: return CoreL10n.tr("系统音量")
        case .zoom: return CoreL10n.tr("快捷缩放")
        case .timeline: return CoreL10n.tr("时间轴")
        case .tabSwitch: return CoreL10n.tr("切标签页")
        case .undoRedo: return CoreL10n.tr("撤销重做")
        case .brightness: return CoreL10n.tr("屏幕亮度")
        }
    }

    public var shortLabel: String {
        switch self {
        case .scroll: return CoreL10n.tr("滚动")
        case .volume: return CoreL10n.tr("音量")
        case .zoom: return CoreL10n.tr("缩放")
        case .timeline: return CoreL10n.tr("帧进")
        case .tabSwitch: return CoreL10n.tr("标签")
        case .undoRedo: return CoreL10n.tr("撤回")
        case .brightness: return CoreL10n.tr("亮度")
        }
    }

    public var systemImage: String {
        switch self {
        case .scroll: return "arrow.up.and.down"
        case .volume: return "speaker.wave.2.fill"
        case .zoom: return "plus.magnifyingglass"
        case .timeline: return "film"
        case .tabSwitch: return "rectangle.stack"
        case .undoRedo: return "arrow.uturn.backward"
        case .brightness: return "sun.max.fill"
        }
    }

    /// Recommended mechanical ratchet angle (degrees per click) for each mode.
    public var defaultStepDegrees: Double {
        switch self {
        case .timeline: return 8.0
        case .scroll, .zoom: return 12.0
        case .volume, .brightness: return 15.0
        case .tabSwitch, .undoRedo: return 24.0
        }
    }

    public func nextMode() -> TapticDialMode {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .scroll }
        return all[(idx + 1) % all.count]
    }
}

/// Pure rotary dial angle accumulator converting continuous touch angle deltas into
/// quantized mechanical ratchet detent steps (`steps`, positive = clockwise, negative = counter-clockwise).
public struct DialDetentAccumulator: Sendable, Equatable {
    public var stepDegrees: Double
    private var accumulatedDegrees: Double = 0
    private var lastAngleRadians: Double?

    public init(stepDegrees: Double = 15.0) {
        self.stepDegrees = max(4.0, min(60.0, stepDegrees))
    }

    public mutating func begin(atAngleRadians angle: Double) {
        lastAngleRadians = angle
    }

    public mutating func end() {
        lastAngleRadians = nil
        accumulatedDegrees = 0
    }

    /// Feeds the current touch angle around the dial center (in radians, e.g. `atan2(dy, dx)`).
    public mutating func update(angleRadians currentAngle: Double) -> (steps: Int16, fractionalDelta: Float) {
        guard let prev = lastAngleRadians else {
            lastAngleRadians = currentAngle
            return (0, 0)
        }
        lastAngleRadians = currentAngle

        var deltaRad = currentAngle - prev
        while deltaRad > .pi { deltaRad -= 2.0 * .pi }
        while deltaRad <= -.pi { deltaRad += 2.0 * .pi }

        let deltaDeg = deltaRad * 180.0 / .pi
        accumulatedDegrees += deltaDeg

        let ratio = accumulatedDegrees / stepDegrees
        let eps = accumulatedDegrees >= 0 ? 1e-9 : -1e-9
        let rawSteps = Int((ratio + eps).rounded(.towardZero))
        if rawSteps != 0 {
            accumulatedDegrees -= Double(rawSteps) * stepDegrees
            if abs(accumulatedDegrees) < 1e-9 {
                accumulatedDegrees = 0
            }
        }

        let clampedSteps = Int16(max(Int(Int16.min), min(Int(Int16.max), rawSteps)))
        let fractional = Float(deltaDeg / stepDegrees)
        return (clampedSteps, fractional)
    }
}
