import Testing
@testable import BLEHIDOpenCore

@Suite("Three-Finger Drag State Machine")
struct ThreeFingerDragStateMachineTests {
    @Test("Multi-stroke ratchet drag keeps button held across grace window and releases after final lift")
    func multiStrokeRatchetDrag() {
        var sm = ThreeFingerDragStateMachine<Int>()

        #expect(sm.updateActiveTouches([1, 2, 3]) == [])
        #expect(sm.shouldSuppressLowerFingers)
        #expect(sm.beginDrag() == [.pressButton])
        #expect(sm.isButtonHeld)
        #expect(sm.isActivelyDragging)

        // Stroke 1 ends and fingers lift staggered (3 -> 2 -> 1 -> 0)
        #expect(sm.endDrag() == [.scheduleReleaseTimer])
        #expect(sm.updateActiveTouches([1, 2]) == [])
        #expect(sm.shouldSuppressLowerFingers)
        #expect(sm.updateActiveTouches([1]) == [])
        #expect(sm.shouldSuppressLowerFingers)
        #expect(sm.updateActiveTouches([]) == [])
        #expect(!sm.shouldSuppressLowerFingers)
        #expect(sm.isButtonHeld)
        #expect(sm.isReleaseTimerArmed)

        // Stroke 2 lands within 260ms grace window and resumes dragging without releasing left button
        #expect(sm.updateActiveTouches([4, 5, 6]) == [.cancelReleaseTimer])
        #expect(!sm.isReleaseTimerArmed)
        #expect(sm.beginDrag() == [])
        #expect(sm.isButtonHeld)
        #expect(sm.isActivelyDragging)

        // Final lift and timer expiration releases the button
        #expect(sm.endDrag() == [.scheduleReleaseTimer])
        #expect(sm.updateActiveTouches([]) == [])
        #expect(sm.releaseTimerFired() == [.releaseButton])
        #expect(!sm.isButtonHeld)
        #expect(!sm.isActivelyDragging)
        #expect(!sm.shouldSuppressLowerFingers)
    }

    @Test("Re-touching 3 fingers during grace window without starting a new pan re-arms release on lift")
    func ratchetTouchWithoutNewPanDoesNotLatch() {
        var sm = ThreeFingerDragStateMachine<Int>()

        sm.updateActiveTouches([1, 2, 3])
        #expect(sm.beginDrag() == [.pressButton])
        #expect(sm.endDrag() == [.scheduleReleaseTimer])
        sm.updateActiveTouches([])

        // 3 fingers land within 260ms (cancelling release timer), then lift without triggering beginDrag()
        #expect(sm.updateActiveTouches([4, 5, 6]) == [.cancelReleaseTimer])
        #expect(!sm.isReleaseTimerArmed)

        #expect(sm.updateActiveTouches([4, 5]) == [.scheduleReleaseTimer])
        #expect(sm.isReleaseTimerArmed)
        #expect(sm.updateActiveTouches([]) == [])
        #expect(!sm.shouldSuppressLowerFingers)

        #expect(sm.releaseTimerFired() == [.releaseButton])
        #expect(!sm.isButtonHeld)
    }

    @Test("Lifting one finger and re-touching while two remain down still releases when fingers lift")
    func partialLiftAndRetouchDoesNotLatch() {
        var sm = ThreeFingerDragStateMachine<Int>()

        sm.updateActiveTouches([1, 2, 3])
        sm.beginDrag()
        #expect(sm.endDrag() == [.scheduleReleaseTimer])

        // Only finger 3 lifted; fingers 1 & 2 stayed down and finger 4 replaces finger 3
        sm.updateActiveTouches([1, 2])
        #expect(sm.updateActiveTouches([1, 2, 4]) == [.cancelReleaseTimer])
        // UIPanGestureRecognizer will not emit a new .began for old touches 1 & 2; user lifts all fingers
        #expect(sm.updateActiveTouches([]) == [.scheduleReleaseTimer])
        #expect(!sm.shouldSuppressLowerFingers)
        #expect(sm.releaseTimerFired() == [.releaseButton])
        #expect(!sm.isButtonHeld)
    }

    @Test("Fourth finger during grace window does not cancel release timer or latch drag")
    func fourthFingerDoesNotLatch() {
        var sm = ThreeFingerDragStateMachine<Int>()

        sm.updateActiveTouches([1, 2, 3])
        sm.beginDrag()
        #expect(sm.endDrag() == [.scheduleReleaseTimer])

        #expect(sm.updateActiveTouches([1, 2, 3, 4]) == [])
        #expect(sm.isReleaseTimerArmed)
        #expect(sm.shouldSuppressLowerFingers)

        sm.updateActiveTouches([])
        #expect(!sm.shouldSuppressLowerFingers)
        #expect(sm.releaseTimerFired() == [.releaseButton])
        #expect(!sm.isButtonHeld)
    }

    @Test("Fresh single-finger touch recovers immediately even if previous 3-finger touches never received touchesEnded")
    func freshSingleFingerRecoversAfterDroppedThreeFingerEnd() {
        var sm = ThreeFingerDragStateMachine<Int>()

        // Simulate 3-finger drag where touchesEnded/endDrag were completely dropped by UIKit
        sm.updateActiveTouches([1, 2, 3])
        #expect(sm.beginDrag() == [.pressButton])
        #expect(sm.isActivelyDragging)
        #expect(sm.isButtonHeld)
        #expect(sm.shouldSuppressLowerFingers)

        // Next event reconciles event.allTouches and sees only a brand-new single finger [99]
        let actions = sm.updateActiveTouches([99])
        #expect(actions == [.scheduleReleaseTimer])
        #expect(!sm.isActivelyDragging)
        #expect(!sm.shouldSuppressLowerFingers)

        // Single-finger move .began can now immediately release the held drag button
        #expect(sm.endDragImmediately() == [.cancelReleaseTimer, .releaseButton])
        #expect(!sm.isButtonHeld)
        #expect(!sm.isReleaseTimerArmed)
    }

    @Test("Repeated touch updates with unchanged 3-finger set after recognizer cancel do not cancel release timer")
    func unchangedTouchSetAfterCancelKeepsReleaseTimerArmed() {
        var sm = ThreeFingerDragStateMachine<Int>()

        sm.updateActiveTouches([1, 2, 3])
        sm.beginDrag()
        #expect(sm.endDrag() == [.scheduleReleaseTimer])

        // touchesMoved arrives with the exact same 3 touch IDs still on screen
        #expect(sm.updateActiveTouches([1, 2, 3]) == [])
        #expect(sm.isReleaseTimerArmed)
        #expect(sm.releaseTimerFired() == [.releaseButton])
        #expect(!sm.isButtonHeld)
    }

    @Test("Reset and disabling clear button hold, suppression, and pending timers")
    func resetAndDisableCleanUpAllState() {
        var sm = ThreeFingerDragStateMachine<Int>()

        sm.updateActiveTouches([1, 2, 3])
        sm.beginDrag()
        sm.endDrag()

        #expect(sm.reset() == [.cancelReleaseTimer, .releaseButton])
        #expect(!sm.isButtonHeld)
        #expect(!sm.isActivelyDragging)
        #expect(!sm.shouldSuppressLowerFingers)
        #expect(!sm.isReleaseTimerArmed)
        #expect(sm.activeTouchCount == 0)

        sm.updateActiveTouches([10, 11, 12])
        sm.beginDrag()
        #expect(sm.setEnabled(false) == [.releaseButton])
        #expect(!sm.isButtonHeld)
        #expect(!sm.shouldSuppressLowerFingers)
    }
}
