import Foundation

/// Pure state machine governing macOS-style three-finger drag with a short continuation
/// ("ratchet") grace window and lower-finger suppression during/after 3-finger touches.
///
/// Key invariants:
/// - `activeTouchIDs` is always replaced with the ground-truth set of live touches rather than
///   incremented/decremented, eliminating ghost-touch count drift.
/// - Lower-finger suppression is tracked per touch identity (`suppressedTouchIDs`), so even if
///   UIKit misses `touchesEnded`/`touchesCancelled`, a fresh 1-finger touch immediately clears
///   suppression instead of locking out pointer movement forever.
/// - Whenever the drag button is held (`isButtonHeld`) without an active 3-finger pan
///   (`!isActivelyDragging`), leaving a 3-finger touch state (`count != 3`) always ensures a
///   release timer is armed so the drag state can never stay latched indefinitely.
public struct ThreeFingerDragStateMachine<TouchID: Hashable & Sendable>: Sendable, Equatable {
    public enum Action: Sendable, Equatable {
        case pressButton
        case releaseButton
        case scheduleReleaseTimer
        case cancelReleaseTimer
    }

    public private(set) var isEnabled: Bool
    public private(set) var activeTouchIDs: Set<TouchID> = []
    public private(set) var suppressedTouchIDs: Set<TouchID> = []
    public private(set) var isActivelyDragging: Bool = false
    public private(set) var isButtonHeld: Bool = false
    public private(set) var isReleaseTimerArmed: Bool = false

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public var activeTouchCount: Int {
        activeTouchIDs.count
    }

    /// True while 1-finger move/tap and 2-finger scroll/tap must be suppressed to avoid
    /// stray pointer jumps or scroll events during staggered 3-finger touchdown/liftoff.
    public var shouldSuppressLowerFingers: Bool {
        isActivelyDragging || (isEnabled && activeTouchIDs.count >= 3) || !suppressedTouchIDs.isEmpty
    }

    @discardableResult
    public mutating func setEnabled(_ enabled: Bool) -> [Action] {
        guard isEnabled != enabled else { return [] }
        isEnabled = enabled
        if !enabled {
            return endDragImmediately(clearSuppressed: true)
        }
        return []
    }

    /// Reconciles the state machine with the exact set of currently live touches on the surface.
    @discardableResult
    public mutating func updateActiveTouches(_ liveTouchIDs: Set<TouchID>) -> [Action] {
        guard liveTouchIDs != activeTouchIDs else { return [] }
        activeTouchIDs = liveTouchIDs

        if isEnabled && liveTouchIDs.count >= 3 {
            suppressedTouchIDs.formUnion(liveTouchIDs)
        }
        suppressedTouchIDs.formIntersection(liveTouchIDs)

        var actions: [Action] = []

        if liveTouchIDs.count == 3 && isEnabled {
            if isReleaseTimerArmed {
                isReleaseTimerArmed = false
                actions.append(.cancelReleaseTimer)
            }
        } else {
            // If all touches lifted, or a brand-new <3-finger touch sequence replaced a dropped
            // 3-finger gesture (empty intersection with suppressedTouchIDs), dragging cannot still be active.
            if liveTouchIDs.isEmpty || (liveTouchIDs.count < 3 && suppressedTouchIDs.isEmpty) {
                isActivelyDragging = false
            }

            if isButtonHeld && !isActivelyDragging && !isReleaseTimerArmed {
                isReleaseTimerArmed = true
                actions.append(.scheduleReleaseTimer)
            }
        }

        return actions
    }

    /// Called when the 3-finger pan recognizer transitions to `.began`.
    @discardableResult
    public mutating func beginDrag() -> [Action] {
        guard isEnabled else { return [] }
        var actions: [Action] = []
        if isReleaseTimerArmed {
            isReleaseTimerArmed = false
            actions.append(.cancelReleaseTimer)
        }
        suppressedTouchIDs.formUnion(activeTouchIDs)
        isActivelyDragging = true
        if !isButtonHeld {
            isButtonHeld = true
            actions.append(.pressButton)
        }
        return actions
    }

    /// Called when the 3-finger pan recognizer transitions to `.ended`, `.cancelled`, or `.failed`.
    @discardableResult
    public mutating func endDrag() -> [Action] {
        isActivelyDragging = false
        guard isButtonHeld else { return [] }
        isReleaseTimerArmed = true
        return [.scheduleReleaseTimer]
    }

    /// Called when the continuation grace timer expires.
    @discardableResult
    public mutating func releaseTimerFired() -> [Action] {
        guard isReleaseTimerArmed else { return [] }
        isReleaseTimerArmed = false
        guard !isActivelyDragging && isButtonHeld else { return [] }
        isButtonHeld = false
        return [.releaseButton]
    }

    /// Immediately ends three-finger drag and cancels any pending grace release timer.
    @discardableResult
    public mutating func endDragImmediately(clearSuppressed: Bool = false) -> [Action] {
        var actions: [Action] = []
        if isReleaseTimerArmed {
            isReleaseTimerArmed = false
            actions.append(.cancelReleaseTimer)
        }
        isActivelyDragging = false
        if clearSuppressed {
            suppressedTouchIDs.removeAll()
        }
        if isButtonHeld {
            isButtonHeld = false
            actions.append(.releaseButton)
        }
        return actions
    }

    /// Full reset for lifecycle transitions (view dismantle, scene deactivation, keyboard overlay, external release).
    @discardableResult
    public mutating func reset() -> [Action] {
        activeTouchIDs.removeAll()
        suppressedTouchIDs.removeAll()
        return endDragImmediately(clearSuppressed: true)
    }
}
