import Testing
@testable import BLEHIDOpenCore

@Suite("Mac Trackpad Gesture Engine")
struct TrackpadMacGestureEngineTests {
    @Test("Android tablet swipes use home, back and recent apps overview instead of arrow keys")
    func androidTabletSwipes() {
        #expect(AndroidTabletSwipeAction.action(for: .up, naturalScrolling: true) == .home)
        #expect(AndroidTabletSwipeAction.action(for: .down, naturalScrolling: true) == .back)
        #expect(AndroidTabletSwipeAction.action(for: .left, naturalScrolling: true) == .recentApps)
        #expect(AndroidTabletSwipeAction.action(for: .right, naturalScrolling: true) == .recentApps)
        #expect(AndroidTabletSwipeAction.action(for: .left, naturalScrolling: false) == .recentApps)
        #expect(AndroidTabletSwipeAction.action(for: .right, naturalScrolling: false) == .recentApps)
    }

    @Test("Parallel two-finger scrolling locks out accidental pinch zoom")
    func scrollingLocksOutPinch() {
        var engine = TrackpadMacGestureEngine<Int>()

        // Small jitter before scroll threshold stays undecided
        #expect(engine.processTwoFingerScroll(deltaY: 6, pinchEnabled: true) == false)
        #expect(engine.twoFingerMode == .undecided)
        #expect(engine.processTwoFingerPinch(scale: 1.07, pinchEnabled: true) == nil)

        // Crossing vertical scroll threshold locks into scrolling
        #expect(engine.processTwoFingerScroll(deltaY: 10, pinchEnabled: true) == true)
        #expect(engine.twoFingerMode == .scrolling)

        // Even large accidental finger spread while scrolling never triggers zoom
        #expect(engine.processTwoFingerPinch(scale: 1.35, pinchEnabled: true) == nil)
        #expect(engine.processTwoFingerPinch(scale: 0.70, pinchEnabled: true) == nil)

        engine.endTwoFingerInteraction()
        #expect(engine.twoFingerMode == .undecided)

        // Horizontal two-finger scroll also locks into scrolling and suppresses pinch
        #expect(engine.processTwoFingerScroll(deltaX: 16, deltaY: 1, pinchEnabled: true) == true)
        #expect(engine.twoFingerMode == .scrolling)
        #expect(engine.processTwoFingerPinch(scale: 1.30, pinchEnabled: true) == nil)
    }

    @Test("Scroll delta stabilizer suppresses micro cross-axis wobble while keeping 2D diagonal panning")
    func scrollDeltaStabilization() {
        let vertical = TrackpadMacGestureEngine<Int>.stabilizeScrollDeltas(dx: 0.8, dy: 10.0)
        #expect(vertical.dx == 0)
        #expect(vertical.dy == 10.0)

        let horizontal = TrackpadMacGestureEngine<Int>.stabilizeScrollDeltas(dx: -12.0, dy: 1.2)
        #expect(horizontal.dx == -12.0)
        #expect(horizontal.dy == 0)

        let diagonal = TrackpadMacGestureEngine<Int>.stabilizeScrollDeltas(dx: 6.0, dy: 8.0)
        #expect(diagonal.dx == 6.0)
        #expect(diagonal.dy == 8.0)
    }

    @Test("Deliberate two-finger pinch locks out scrolling and emits repeatable zoom steps")
    func pinchLocksOutScrollAndRepeats() {
        var engine = TrackpadMacGestureEngine<Int>()

        // Minor vertical drift during pinch setup does not lock scroll
        #expect(engine.processTwoFingerScroll(deltaY: 4, pinchEnabled: true) == false)

        // Crossing engage threshold emits first zoom-in and locks pinching
        #expect(engine.processTwoFingerPinch(scale: 1.20, pinchEnabled: true) == .zoomIn)
        #expect(engine.twoFingerMode == .pinching)

        // Subsequent vertical drift is suppressed while pinching
        #expect(engine.processTwoFingerScroll(deltaY: 30, pinchEnabled: true) == false)

        // Continuing pinch emits stepped zoom-in and zoom-out
        #expect(engine.processTwoFingerPinch(scale: 1.17, pinchEnabled: true) == .zoomIn)
        #expect(engine.processTwoFingerPinch(scale: 0.85, pinchEnabled: true) == .zoomOut)
    }

    @Test("Disabling pinch zoom allows immediate vertical scrolling without disambiguation delay")
    func disabledPinchAllowsImmediateScroll() {
        var engine = TrackpadMacGestureEngine<Int>()

        #expect(engine.processTwoFingerScroll(deltaY: 2, pinchEnabled: false) == true)
        #expect(engine.twoFingerMode == .scrolling)
        #expect(engine.processTwoFingerPinch(scale: 1.5, pinchEnabled: false) == nil)
    }

    @Test("Multi-finger swipe detects dominant cardinal direction once per gesture and rejects diagonals")
    func multiFingerSwipeDirectionAndSingleShot() {
        var engine = TrackpadMacGestureEngine<Int>()
        engine.beginMultiFingerSwipe()

        // Below threshold (28pt) -> nil
        #expect(engine.processMultiFingerSwipe(dx: -20, dy: 0) == nil)

        // Ambiguous 45-degree diagonal -> nil
        #expect(engine.processMultiFingerSwipe(dx: 40, dy: 38) == nil)

        // Clear upward swipe -> .up once, then suppressed until gesture ends
        #expect(engine.processMultiFingerSwipe(dx: 4, dy: -30) == .up)
        #expect(engine.processMultiFingerSwipe(dx: 0, dy: -90) == nil)

        engine.endMultiFingerSwipe()

        // Next gesture fires cleanly for left/right/down
        engine.beginMultiFingerSwipe()
        #expect(engine.processMultiFingerSwipe(dx: -32, dy: 5) == .left)
        engine.endMultiFingerSwipe()

        engine.beginMultiFingerSwipe()
        #expect(engine.processMultiFingerSwipe(dx: 32, dy: -4) == .right)
        engine.endMultiFingerSwipe()

        engine.beginMultiFingerSwipe()
        #expect(engine.processMultiFingerSwipe(dx: -6, dy: 32) == .down)
    }

    @Test("Raw per-finger swipe tracking tolerates early lift of 4th finger without false centroid jump")
    func perFingerMultiTouchSwipeTracking() {
        var engine = TrackpadMacGestureEngine<Int>()
        let start: [Int: TrackpadTouchPoint] = [
            1: .init(x: 60, y: 200),
            2: .init(x: 130, y: 195),
            3: .init(x: 200, y: 195),
            4: .init(x: 270, y: 205)
        ]
        engine.beginMultiFingerSwipe(touches: start, minimumRequiredFingers: 4)

        // Finger 4 lifts without moving -> remaining 3 fingers still at origin -> ZERO false horizontal jump!
        let liftedStationary: [Int: TrackpadTouchPoint] = [
            1: .init(x: 60, y: 200),
            2: .init(x: 130, y: 195),
            3: .init(x: 200, y: 195)
        ]
        #expect(engine.updateMultiFingerSwipe(touches: liftedStationary) == nil)

        // Remaining 3 fingers swipe cleanly upward by 30pt -> fires .up once!
        let swipedUp: [Int: TrackpadTouchPoint] = [
            1: .init(x: 62, y: 170),
            2: .init(x: 131, y: 165),
            3: .init(x: 198, y: 164)
        ]
        #expect(engine.updateMultiFingerSwipe(touches: swipedUp) == .up)
        #expect(engine.updateMultiFingerSwipe(touches: swipedUp) == nil)

        // All fingers lift -> clears tracking cleanly
        #expect(engine.updateMultiFingerSwipe(touches: [:]) == nil)
        #expect(engine.isTrackingMultiFingerSwipe == false)
    }

    @Test("TaskSwitcherScrubAccumulator converts horizontal drag into discrete left/right steps and ignores vertical drift")
    func taskSwitcherScrubAccumulatorSteps() {
        var scrub = TaskSwitcherScrubAccumulator(stepThreshold: 48)

        // Sub-threshold horizontal travel accumulates without firing early
        #expect(scrub.accumulate(deltaX: 20, deltaY: 2) == 0)
        #expect(scrub.accumulate(deltaX: 20, deltaY: -1) == 0)
        // Crossing 48pt emits +1 (next app) and preserves +2pt remainder
        #expect(scrub.accumulate(deltaX: 10, deltaY: 0) == 1)

        // Predominantly vertical movement does not perturb horizontal accumulator
        #expect(scrub.accumulate(deltaX: 10, deltaY: 40) == 0)

        // Swiping left past -48pt emits -1 (previous app)
        #expect(scrub.accumulate(deltaX: -52, deltaY: 3) == -1)

        // Reset clears unconsumed travel cleanly
        #expect(scrub.accumulate(deltaX: 35, deltaY: 0) == 0)
        scrub.reset()
        #expect(scrub.accumulate(deltaX: 20, deltaY: 0) == 0)
    }

    @Test("Continuous two-finger pinch disambiguates cleanly against scrolling and streams smooth magnification deltas")
    func continuousTwoFingerPinchDisambiguation() throws {
        var engine = TrackpadMacGestureEngine<Int>()

        // Tiny accidental scale jitter while undecided does not trigger false pinch.
        #expect(engine.processContinuousTwoFingerPinch(scale: 1.02, pinchEnabled: true) == nil)
        #expect(engine.twoFingerMode == .undecided)

        // Crossing 1.05 engages pinching, locks out scrolling, and emits continuous deltas.
        let firstOpt = engine.processContinuousTwoFingerPinch(scale: 1.06, pinchEnabled: true)
        let first = try #require(firstOpt)
        #expect(first.didJustEngage)
        #expect(abs(first.magnificationDelta - 0.06) < 0.0001)
        let scrollBlockedDuringPinch = engine.processTwoFingerScroll(deltaX: 0, deltaY: 30, pinchEnabled: true)
        #expect(!scrollBlockedDuringPinch)

        // Subsequent small smooth deltas stream continuously without re-emitting didJustEngage.
        let nextOpt = engine.processContinuousTwoFingerPinch(scale: 1.015, pinchEnabled: true)
        let next = try #require(nextOpt)
        #expect(!next.didJustEngage)
        #expect(abs(next.magnificationDelta - 0.015) < 0.0001)

        // Once locked into scrolling, pinch is cleanly suppressed until interaction ends.
        engine.endTwoFingerInteraction()
        let scrollEngaged = engine.processTwoFingerScroll(deltaX: 0, deltaY: 20, pinchEnabled: true)
        #expect(scrollEngaged)
        let pinchDuringScroll = engine.processContinuousTwoFingerPinch(scale: 1.25, pinchEnabled: true)
        #expect(pinchDuringScroll == nil)
    }
}
