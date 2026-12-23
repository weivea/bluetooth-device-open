import Foundation

/// Cardinal swipe direction recognized for multi-finger Mac trackpad gestures.
public enum MacTrackpadSwipeDirection: Sendable, Equatable {
    case up
    case down
    case left
    case right
}

public enum AndroidTabletSwipeAction: Sendable, Equatable {
    case home
    case back
    case recentApps

    public static func action(for direction: MacTrackpadSwipeDirection, naturalScrolling: Bool) -> Self {
        _ = naturalScrolling
        switch direction {
        case .up:
            return .home
        case .down:
            return .back
        case .left, .right:
            return .recentApps
        }
    }
}

/// Discrete zoom step emitted during a two-finger pinch gesture.
public enum MacTrackpadZoomStep: Sendable, Equatable {
    case zoomIn
    case zoomOut
}

/// Disambiguation lock between parallel two-finger scrolling and opposing two-finger pinch zoom.
public enum TwoFingerGestureMode: Sendable, Equatable {
    case undecided
    case scrolling
    case pinching
}

public struct TrackpadTouchPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Pure, deterministic recognizer logic for Mac-style trackpad gestures:
/// - Mutual exclusion between two-finger vertical/horizontal scrolling and two-finger pinch-to-zoom.
/// - Single-shot directional detection for 4-finger (or 3-finger when 3-finger drag is off) swipes
///   using per-finger average displacement so staggered lift-off never causes false centroid jumps.
public struct TrackpadMacGestureEngine<TouchID: Hashable & Sendable>: Sendable, Equatable {
    public static var swipeTriggerThreshold: Double { 28.0 }
    public static var swipeAxisDominanceRatio: Double { 1.30 }
    public static var scrollLockThreshold: Double { 14.0 }
    public static var pinchEngageInScale: Double { 1.18 }
    public static var pinchEngageOutScale: Double { 0.85 }
    public static var pinchStepInScale: Double { 1.16 }
    public static var pinchStepOutScale: Double { 0.86 }
    public static var continuousPinchEngageInScale: Double { 1.05 }
    public static var continuousPinchEngageOutScale: Double { 0.95 }

    public private(set) var twoFingerMode: TwoFingerGestureMode = .undecided
    public private(set) var hasFiredMultiFingerSwipe: Bool = false
    private var undecidedScrollX: Double = 0
    private var undecidedScrollY: Double = 0
    private var swipeAnchorByTouch: [TouchID: TrackpadTouchPoint] = [:]
    private var swipeMinimumTrackedCount: Int = 3

    public init() {}

    /// Evaluates 2D two-finger pan travel. Returns `true` once the interaction is
    /// locked as scrolling; returns `false` while undecided or locked into pinch-to-zoom.
    public mutating func processTwoFingerScroll(deltaX: Double = 0, deltaY: Double, pinchEnabled: Bool) -> Bool {
        guard deltaX.isFinite, deltaY.isFinite else { return false }
        if !pinchEnabled {
            twoFingerMode = .scrolling
            return true
        }
        switch twoFingerMode {
        case .scrolling:
            return true
        case .pinching:
            return false
        case .undecided:
            undecidedScrollX += deltaX
            undecidedScrollY += deltaY
            if hypot(undecidedScrollX, undecidedScrollY) >= Self.scrollLockThreshold {
                twoFingerMode = .scrolling
                return true
            }
            return false
        }
    }

    /// Gently dampens tiny cross-axis hand wobble during near-cardinal scrolling
    /// while preserving full 2D diagonal panning whenever both axes move intentionally.
    public static func stabilizeScrollDeltas(dx: Double, dy: Double) -> (dx: Double, dy: Double) {
        let absX = abs(dx)
        let absY = abs(dy)
        if absY >= absX * 4.0 && absX < 2.0 {
            return (0, dy)
        }
        if absX >= absY * 4.0 && absY < 2.0 {
            return (dx, 0)
        }
        return (dx, dy)
    }

    /// Evaluates incremental two-finger pinch scale (reset to `1.0` by caller whenever a step fires).
    /// Returns `.zoomIn` / `.zoomOut` when a zoom step threshold is crossed, or `nil` otherwise.
    public mutating func processTwoFingerPinch(scale: Double, pinchEnabled: Bool) -> MacTrackpadZoomStep? {
        guard pinchEnabled, scale.isFinite, scale > 0 else { return nil }
        switch twoFingerMode {
        case .scrolling:
            return nil
        case .undecided:
            if scale >= Self.pinchEngageInScale {
                twoFingerMode = .pinching
                return .zoomIn
            }
            if scale <= Self.pinchEngageOutScale {
                twoFingerMode = .pinching
                return .zoomOut
            }
            return nil
        case .pinching:
            if scale >= Self.pinchStepInScale {
                return .zoomIn
            }
            if scale <= Self.pinchStepOutScale {
                return .zoomOut
            }
            return nil
        }
    }

    /// Evaluates continuous two-finger pinch scale with scroll/pinch mutual exclusion.
    /// Returns `(didJustEngage, magnificationDelta)` once locked into `.pinching`, or `nil` otherwise.
    public mutating func processContinuousTwoFingerPinch(
        scale: Double,
        pinchEnabled: Bool
    ) -> (didJustEngage: Bool, magnificationDelta: Double)? {
        guard pinchEnabled, scale.isFinite, scale > 0 else { return nil }
        switch twoFingerMode {
        case .scrolling:
            return nil
        case .undecided:
            if scale >= Self.continuousPinchEngageInScale || scale <= Self.continuousPinchEngageOutScale {
                twoFingerMode = .pinching
                return (didJustEngage: true, magnificationDelta: scale - 1.0)
            }
            return nil
        case .pinching:
            let delta = scale - 1.0
            guard abs(delta) > 0.001 else { return nil }
            return (didJustEngage: false, magnificationDelta: delta)
        }
    }

    public mutating func endTwoFingerInteraction() {
        twoFingerMode = .undecided
        undecidedScrollX = 0
        undecidedScrollY = 0
    }

    public var isTrackingMultiFingerSwipe: Bool {
        !swipeAnchorByTouch.isEmpty
    }

    public mutating func beginMultiFingerSwipe() {
        hasFiredMultiFingerSwipe = false
        swipeAnchorByTouch.removeAll()
        endTwoFingerInteraction()
    }

    /// Starts tracking a multi-finger swipe directly from raw per-finger positions,
    /// allowing up to one finger to lift early without jumping the reference anchor.
    public mutating func beginMultiFingerSwipe(
        touches: [TouchID: TrackpadTouchPoint],
        minimumRequiredFingers: Int
    ) {
        hasFiredMultiFingerSwipe = false
        swipeMinimumTrackedCount = max(2, minimumRequiredFingers - 1)
        swipeAnchorByTouch = touches
        endTwoFingerInteraction()
    }

    /// Updates a raw multi-finger swipe using the mean displacement of still-active tracked fingers.
    public mutating func updateMultiFingerSwipe(
        touches: [TouchID: TrackpadTouchPoint]
    ) -> MacTrackpadSwipeDirection? {
        guard !swipeAnchorByTouch.isEmpty else { return nil }
        var sumDX: Double = 0
        var sumDY: Double = 0
        var matched = 0
        for (id, current) in touches {
            if let anchor = swipeAnchorByTouch[id] {
                sumDX += current.x - anchor.x
                sumDY += current.y - anchor.y
                matched += 1
            }
        }
        if matched == 0 {
            endMultiFingerSwipe()
            return nil
        }
        guard matched >= swipeMinimumTrackedCount else { return nil }
        return processMultiFingerSwipe(dx: sumDX / Double(matched), dy: sumDY / Double(matched))
    }

    /// Evaluates cumulative translation from the start of a multi-finger swipe.
    /// Fires at most once per gesture once travel exceeds threshold along a clearly dominant axis.
    public mutating func processMultiFingerSwipe(dx: Double, dy: Double) -> MacTrackpadSwipeDirection? {
        guard !hasFiredMultiFingerSwipe, dx.isFinite, dy.isFinite else { return nil }
        let absX = abs(dx)
        let absY = abs(dy)
        let dominant = max(absX, absY)
        let secondary = min(absX, absY)
        guard dominant >= Self.swipeTriggerThreshold else { return nil }
        guard secondary == 0 || dominant >= secondary * Self.swipeAxisDominanceRatio else { return nil }

        hasFiredMultiFingerSwipe = true
        if absX > absY {
            return dx < 0 ? .left : .right
        } else {
            return dy < 0 ? .up : .down
        }
    }

    public mutating func endMultiFingerSwipe() {
        hasFiredMultiFingerSwipe = false
        swipeAnchorByTouch.removeAll()
    }

    public mutating func reset() {
        endTwoFingerInteraction()
        endMultiFingerSwipe()
    }
}

/// Converts raw horizontal trackpad travel (in points) into discrete left/right selection steps
/// while the host's Command+Tab Task Switcher overlay is open and cursor motion is suppressed.
public struct TaskSwitcherScrubAccumulator: Sendable {
    public let stepThreshold: Double
    private var accumulatedX: Double = 0

    public init(stepThreshold: Double = 48.0) {
        self.stepThreshold = max(stepThreshold, 1.0)
    }

    /// Accumulates a raw pan delta and returns the signed number of app slots crossed
    /// (`> 0` = right / next app, `< 0` = left / previous app). Predominantly vertical motion is ignored.
    public mutating func accumulate(deltaX: Double, deltaY: Double = 0) -> Int {
        guard deltaX.isFinite, deltaY.isFinite else { return 0 }
        if abs(deltaY) > abs(deltaX) * 1.5 {
            return 0
        }
        accumulatedX += deltaX
        let steps = Int((accumulatedX / stepThreshold).rounded(.towardZero))
        if steps != 0 {
            accumulatedX -= Double(steps) * stepThreshold
        }
        return steps
    }

    public mutating func reset() {
        accumulatedX = 0
    }
}
