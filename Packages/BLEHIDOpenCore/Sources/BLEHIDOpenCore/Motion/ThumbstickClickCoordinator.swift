import Foundation

/// Pure state coordinator unifying a thumbstick (`LS`/`RS`) with its clickable stick button (`L3`/`R3`).
///
/// Supports three seamless, non-conflicting interactions:
/// 1. Direct press-and-drag on the `L3`/`R3` button: holds click DOWN and steers the stick 360°
///    once finger travel exceeds a tiny tap deadzone; releases both cleanly on lift.
/// 2. Double-tap-and-hold (or tap pulse) directly on the thumbstick cap: holds click DOWN while steering.
/// 3. Multi-touch: holding `L3`/`R3` with one finger while steering the thumbstick with another finger.
public struct ThumbstickClickCoordinator: Sendable, Equatable {
    public struct Vector: Sendable, Equatable {
        public var x: Double
        public var y: Double

        public static let zero = Vector(x: 0, y: 0)

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public private(set) var isStickActive = false
    public private(set) var stickVector: Vector = .zero
    public private(set) var isStickClickHeld = false

    public private(set) var isButtonHeld = false
    public private(set) var isButtonDragging = false
    public private(set) var buttonDragVector: Vector = .zero

    public init() {}

    public var isClickPressed: Bool {
        isStickClickHeld || isButtonHeld
    }

    public var effectiveVector: Vector {
        if isStickActive {
            return stickVector
        }
        if isButtonHeld && isButtonDragging {
            return buttonDragVector
        }
        return .zero
    }

    public var isVisuallyActive: Bool {
        isStickActive || (isButtonHeld && isButtonDragging)
    }

    /// Normalizes raw pixel offset `(dx, dy)` relative to touch-down or stick center into the unit circle `[-1, 1]`.
    public static func normalize(
        dx: Double,
        dy: Double,
        radius: Double,
        deadzonePixels: Double = 0
    ) -> Vector {
        let safeRadius = max(1.0, radius)
        let distPixels = hypot(dx, dy)
        if deadzonePixels > 0 && distPixels < deadzonePixels {
            return .zero
        }
        var nx = dx / safeRadius
        var ny = dy / safeRadius
        let mag = hypot(nx, ny)
        if mag > 1.0 {
            nx /= mag
            ny /= mag
        }
        return Vector(x: nx, y: ny)
    }

    public mutating func updateStick(x: Double, y: Double, active: Bool) {
        isStickActive = active
        stickVector = active ? Vector(x: max(-1, min(1, x)), y: max(-1, min(1, y))) : .zero
    }

    public mutating func setStickClickHeld(_ held: Bool) {
        isStickClickHeld = held
    }

    public mutating func beginButtonPress() {
        isButtonHeld = true
        isButtonDragging = false
        buttonDragVector = .zero
    }

    public mutating func updateButtonDrag(dx: Double, dy: Double, radius: Double, engageThresholdPixels: Double = 7.0) {
        guard isButtonHeld else { return }
        if !isButtonDragging {
            guard hypot(dx, dy) >= engageThresholdPixels else { return }
            isButtonDragging = true
        }
        buttonDragVector = Self.normalize(dx: dx, dy: dy, radius: radius)
    }

    public mutating func endButtonPress() {
        isButtonHeld = false
        isButtonDragging = false
        buttonDragVector = .zero
    }

    public mutating func reset() {
        isStickActive = false
        stickVector = .zero
        isStickClickHeld = false
        isButtonHeld = false
        isButtonDragging = false
        buttonDragVector = .zero
    }
}
