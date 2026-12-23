import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Absolute Mouse Report & Air Mouse Engine")
struct AirMouseTests {
    @Test("Radar distinguishes single and staggered two-finger taps")
    func radarTapGestures() {
        var gesture = RadarTouchGestureState()
        let origin = CGPoint(x: 0, y: 0)
        gesture.begin(id: 1, at: origin, timestamp: 1)
        #expect(gesture.end(id: 1, at: CGPoint(x: 3, y: 4), timestamp: 1.1) == .leftClick)

        gesture.begin(id: 1, at: origin, timestamp: 2)
        gesture.begin(id: 2, at: CGPoint(x: 50, y: 0), timestamp: 2.04)
        #expect(gesture.end(id: 1, at: origin, timestamp: 2.1) == nil)
        #expect(gesture.end(id: 2, at: CGPoint(x: 50, y: 0), timestamp: 2.15) == .rightClick)

        gesture.begin(id: 1, at: origin, timestamp: 3)
        gesture.begin(id: 2, at: origin, timestamp: 3.01)
        gesture.begin(id: 3, at: origin, timestamp: 3.02)
        #expect(gesture.end(id: 1, at: origin, timestamp: 3.1) == nil)
        #expect(gesture.end(id: 2, at: origin, timestamp: 3.1) == nil)
        #expect(gesture.end(id: 3, at: origin, timestamp: 3.1) == nil)
    }

    @Test("Radar swipes and invalid taps never produce mouse clicks")
    func radarSwipeAndCancellation() {
        let origin = CGPoint(x: 0, y: 0)
        for (point, direction) in [
            (CGPoint(x: 34, y: 10), RadarSwipeDirection.right),
            (CGPoint(x: -34, y: 10), .left),
            (CGPoint(x: 10, y: -34), .up),
            (CGPoint(x: 10, y: 34), .down)
        ] {
            var gesture = RadarTouchGestureState()
            gesture.begin(id: 1, at: origin, timestamp: 0)
            #expect(gesture.move(id: 1, to: point) == .swipe(direction))
            #expect(gesture.move(id: 1, to: point) == nil)
            #expect(gesture.end(id: 1, at: point, timestamp: 0.1) == nil)
        }

        var gesture = RadarTouchGestureState()
        gesture.begin(id: 1, at: origin, timestamp: 1)
        #expect(gesture.move(id: 1, to: CGPoint(x: 20, y: 0)) == nil)
        #expect(gesture.end(id: 1, at: origin, timestamp: 1.1) == nil)

        gesture.begin(id: 1, at: origin, timestamp: 2)
        #expect(gesture.end(id: 1, at: origin, timestamp: 2.36) == nil)

        gesture.begin(id: 1, at: origin, timestamp: 3)
        gesture.begin(id: 2, at: origin, timestamp: 3.01)
        #expect(gesture.move(id: 1, to: CGPoint(x: 40, y: 0)) == nil)
        #expect(gesture.end(id: 1, at: CGPoint(x: 40, y: 0), timestamp: 3.1) == nil)
        #expect(gesture.end(id: 2, at: origin, timestamp: 3.1) == nil)

        gesture.begin(id: 1, at: origin, timestamp: 4)
        gesture.begin(id: 2, at: origin, timestamp: 4.01)
        gesture.cancel()
        #expect(gesture.end(id: 1, at: origin, timestamp: 4.1) == nil)
        #expect(gesture.move(id: 2, to: CGPoint(x: 40, y: 0)) == nil)
        #expect(gesture.end(id: 2, at: origin, timestamp: 4.1) == nil)
        gesture.begin(id: 3, at: origin, timestamp: 5)
        #expect(gesture.end(id: 3, at: origin, timestamp: 5.1) == .leftClick)
    }

    @Test("AbsoluteMouseReport encodes 5 bytes LE in [0, 32767] with clamping and non-overlapping Button 8 pad")
    func absoluteMouseEncoding() {
        let centered = AbsoluteMouseReport.centered
        #expect(Array(centered.encoded) == [0x00, 0x00, 0x40, 0x00, 0x40])

        let corner = AbsoluteMouseReport(x: 32_767, y: 0)
        #expect(Array(corner.encoded) == [0x00, 0xFF, 0x7F, 0x00, 0x00])

        let clamped = AbsoluteMouseReport(x: 50_000, y: 40_000)
        #expect(clamped.x == 32_767)
        #expect(clamped.y == 32_767)

        #expect(AbsoluteMouseReport.encodeNormalized(0.0) == 0)
        #expect(AbsoluteMouseReport.encodeNormalized(1.0) == 32_767)
        #expect(AbsoluteMouseReport.encodeNormalized(.nan) == 16_384)
        #expect(AbsoluteMouseReport.encodeNormalized(-0.5) == 0)
        #expect(AbsoluteMouseReport.encodeNormalized(1.5) == 32_767)
    }

    @Test("Queue replaces adjacent pure-motion absolute mouse reports and preserves discrete relative clicks")
    func absoluteMouseQueueSemantics() {
        var queue = ReportNotificationQueue()
        let move1 = AbsoluteMouseReport(x: 1000, y: 2000)
        let move2 = AbsoluteMouseReport(x: 12000, y: 15000)
        let recenter = AbsoluteMouseReport.centered
        let clickDown = MouseReport(buttons: .left)

        queue.enqueue(.absoluteMouse(report: move1, coalesceable: true))
        queue.enqueue(.absoluteMouse(report: move2, coalesceable: true))
        queue.enqueue(.absoluteMouse(report: recenter, coalesceable: false))
        queue.enqueue(.mouse(report: clickDown, coalesceable: false))

        #expect(queue.count == 3)
        #expect(queue.popFirst() == .absoluteMouse(report: move2, coalesceable: true))
        #expect(queue.popFirst() == .absoluteMouse(report: recenter, coalesceable: false))
        #expect(queue.popFirst() == .mouse(report: clickDown, coalesceable: false))
    }

    @Test("Absolute raycast maps right/left/up/down angles symmetrically across tilted grips and chair headings")
    func absoluteRaycastTiltedGripAndChairHeading() {
        var config = AirMouseConfiguration(
            mode: .absoluteRaycast,
            horizontalFOVDegrees: 44.0,
            aspectRatio: 16.0 / 9.0,
            smoothingStrength: 0.0 // raw math check
        )
        config.shakeToRecenterEnabled = false
        var processor = AirMouseProcessor(configuration: config)

        // User sits facing 90° left in room and holds iPhone tilted 35° nose-up toward their face.
        let chairHeading = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: .pi * 0.5)
        let comfortableTilt = MotionQuaternion.fromAxisAngle(axis: .unitX, angleRadians: 35.0 * .pi / 180.0)
        let neutralAttitude = chairHeading * comfortableTilt

        let initial = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: neutralAttitude))
        #expect(initial.recentered == .initial)
        #expect(initial.absolutePosition == .center)

        // Swing forearm RIGHT by 22° (half horizontal FOV -> right edge x == 1.0, y == 0.5)
        let swingRight22 = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -22.0 * .pi / 180.0) * neutralAttitude
        let rightOut = processor.process(AirMouseMotionSample(timestamp: 0.01, attitude: swingRight22))
        #expect(abs((rightOut.absolutePosition?.x ?? 0) - 1.0) < 0.005)
        #expect(abs((rightOut.absolutePosition?.y ?? 0) - 0.5) < 0.005)

        // Swing forearm LEFT by 11° (half-way to left edge -> x < 0.5, symmetric)
        let swingLeft11 = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: 11.0 * .pi / 180.0) * neutralAttitude
        let leftOut = processor.process(AirMouseMotionSample(timestamp: 0.02, attitude: swingLeft11))
        #expect((leftOut.absolutePosition?.x ?? 1) < 0.30)
        #expect((leftOut.absolutePosition?.x ?? 0) > 0.20)
        #expect(abs((leftOut.absolutePosition?.y ?? 0) - 0.5) < 0.005)

        // Pitch UP by +10° around world right axis -> screen Y moves UP (toward 0.0)
        let worldRight = chairHeading.rotate(.unitX)
        let pitchUp10 = MotionQuaternion.fromAxisAngle(axis: worldRight, angleRadians: 10.0 * .pi / 180.0) * neutralAttitude
        let upOut = processor.process(AirMouseMotionSample(timestamp: 0.03, attitude: pitchUp10))
        #expect(abs((upOut.absolutePosition?.x ?? 0) - 0.5) < 0.005)
        #expect((upOut.absolutePosition?.y ?? 1) < 0.15)
    }

    @Test("Absolute raycast is invariant to wrist roll around the aiming ray")
    func rollInvariance() {
        var config = AirMouseConfiguration(mode: .absoluteRaycast, smoothingStrength: 0.0)
        config.shakeToRecenterEnabled = false
        var processor = AirMouseProcessor(configuration: config)

        let neutral = MotionQuaternion.identity
        _ = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: neutral))

        // Twist wrist 45° clockwise around phone long axis (+Y_body) while still aiming dead center
        let rolled = MotionQuaternion.fromAxisAngle(axis: .unitY, angleRadians: 45.0 * .pi / 180.0)
        let out = processor.process(AirMouseMotionSample(timestamp: 0.01, attitude: rolled))
        #expect(abs((out.absolutePosition?.x ?? 0) - 0.5) < 0.001)
        #expect(abs((out.absolutePosition?.y ?? 0) - 0.5) < 0.001)
    }

    @Test("Click stabilization freezes micro-jolt on tap and escapes immediately on intentional drag")
    func clickStabilizationAndDragEscape() {
        var config = AirMouseConfiguration(
            mode: .absoluteRaycast,
            smoothingStrength: 0.0,
            clickStabilizeDuration: 0.13,
            clickEscapeAngleDegrees: 2.4
        )
        config.shakeToRecenterEnabled = false
        var processor = AirMouseProcessor(configuration: config)

        _ = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: .identity))
        processor.notifyButtonTouchDown(at: 0.01)

        // Small 0.9° downward tap jolt during freeze window -> suppressed!
        let tinyJolt = MotionQuaternion.fromAxisAngle(axis: .unitX, angleRadians: -0.9 * .pi / 180.0)
        let frozen = processor.process(AirMouseMotionSample(timestamp: 0.05, attitude: tinyJolt))
        #expect(frozen.isStabilizingClick == true)
        #expect(frozen.absolutePosition == nil)

        // Intentional 6° rightward drag while still within 130ms -> breaks lock immediately!
        let dragRight = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -6.0 * .pi / 180.0)
        let escaped = processor.process(AirMouseMotionSample(timestamp: 0.08, attitude: dragRight))
        #expect(escaped.isStabilizingClick == false)
        #expect((escaped.absolutePosition?.x ?? 0.5) > 0.60)
    }

    @Test("Vigorous shake suppresses pre-shake cursor fling and recenters once hand settles")
    func vigorousShakeRecenterWithPreShakeSuppression() {
        var config = AirMouseConfiguration(
            mode: .absoluteRaycast,
            smoothingStrength: 0.0,
            shakeToRecenterEnabled: true,
            shakeAccelerationThresholdG: 1.15,
            shakeSuppressThresholdG: 0.90,
            shakeRequiredPeaks: 3,
            shakeWindowDuration: 0.55,
            shakeSettleDuration: 0.12
        )
        config.shakeSettleMaxWait = 0.40
        var processor = AirMouseProcessor(configuration: config)

        _ = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: .identity))

        // Simulate user drifted 30° right and starts shaking vigorously left-right-left
        let driftedHeading = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -30.0 * .pi / 180.0)

        // Peak 1 (left jolt +1.5g): cursor output immediately suppressed!
        let s1 = processor.process(AirMouseMotionSample(
            timestamp: 0.10,
            attitude: driftedHeading,
            userAcceleration: MotionVec3(x: -1.5, y: 0, z: 0)
        ))
        #expect(s1.isSuppressedForShake == true)
        #expect(s1.absolutePosition == nil)

        // Peak 2 (right jolt +1.6g, 90ms later)
        let s2 = processor.process(AirMouseMotionSample(
            timestamp: 0.19,
            attitude: driftedHeading,
            userAcceleration: MotionVec3(x: 1.6, y: 0, z: 0)
        ))
        #expect(s2.isSuppressedForShake == true)
        #expect(s2.absolutePosition == nil)

        // Peak 3 (left jolt +1.4g, 90ms later) -> triggers shake settle state!
        let s3 = processor.process(AirMouseMotionSample(
            timestamp: 0.28,
            attitude: driftedHeading,
            userAcceleration: MotionVec3(x: -1.4, y: 0, z: 0)
        ))
        #expect(s3.isSettlingShake == true)
        #expect(s3.absolutePosition == nil)

        // Hand calms down at the new driftedHeading for >= 120ms -> locks new center and snaps to (0.5, 0.5)!
        _ = processor.process(AirMouseMotionSample(timestamp: 0.32, attitude: driftedHeading))
        let settled = processor.process(AirMouseMotionSample(timestamp: 0.45, attitude: driftedHeading))
        #expect(settled.recentered == .shake)
        #expect(settled.absolutePosition == .center)
        #expect(abs(settled.yawDegrees) < 0.01)

        // Subsequent sample at driftedHeading remains dead center (new reference frame locked!)
        let after = processor.process(AirMouseMotionSample(timestamp: 0.46, attitude: driftedHeading))
        #expect(abs((after.absolutePosition?.x ?? 0) - 0.5) < 0.001)
    }

    @Test("Relative world-space angular mode remains gravity-aligned even when wrist is rolled 45 degrees")
    func relativeModeRollCompensated() {
        var config = AirMouseConfiguration(
            mode: .relativeAngular,
            relativeSensitivity: 1.0,
            smoothingStrength: 0.0
        )
        config.shakeToRecenterEnabled = false
        var processor = AirMouseProcessor(configuration: config)

        // Phone rolled 45° sideways in hand
        let rolled45 = MotionQuaternion.fromAxisAngle(axis: .unitY, angleRadians: 45.0 * .pi / 180.0)
        _ = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: rolled45))

        // Pure world-space clockwise yaw (turning arm strictly right at 1.0 rad/s around -Z_world)
        let worldOmegaRight = MotionVec3(x: 0, y: 0, z: -1.0)
        let bodyOmegaRight = rolled45.inverse.rotate(worldOmegaRight)
        let out = processor.process(AirMouseMotionSample(
            timestamp: 0.01,
            attitude: rolled45,
            rotationRate: bodyOmegaRight
        ))
        #expect((out.relativeDelta?.x ?? 0) > 5.0)
        #expect(abs(out.relativeDelta?.y ?? 99) < 0.01)
    }

    @Test("Landscape Left and Landscape Right map yaw and pitch cleanly in both absolute and relative modes")
    func landscapeOrientationAbsoluteAndRelativeMapping() throws {
        // When held in Landscape Right, portrait +X points forward (+Y_world): base attitude is +90° around +Z.
        // When held in Landscape Left, portrait -X points forward (+Y_world): base attitude is -90° around +Z.
        let cases: [(AirMouseDeviceOrientation, MotionQuaternion)] = [
            (.landscapeRight, MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: 90.0 * .pi / 180.0)),
            (.landscapeLeft, MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -90.0 * .pi / 180.0))
        ]

        for (orientation, baseFlat) in cases {
            for tiltDeg in [0.0, 40.0, 85.0] {
                // Tilting screen top edge upward around World +X (worldRight) by tiltDeg
                let tiltQ = MotionQuaternion.fromAxisAngle(axis: .unitX, angleRadians: tiltDeg * .pi / 180.0)
                let baseAttitude = tiltQ * baseFlat

                // 1. Absolute Raycast mode
                var absConfig = AirMouseConfiguration(
                    mode: .absoluteRaycast,
                    orientation: orientation,
                    horizontalFOVDegrees: 44.0,
                    smoothingStrength: 0.0
                )
                absConfig.shakeToRecenterEnabled = false
                var absProc = AirMouseProcessor(configuration: absConfig)
                _ = absProc.process(AirMouseMotionSample(timestamp: 0.0, attitude: baseAttitude))

                // Yaw RIGHT by 11° (around -Z_world) -> x > 0.5, y ≈ 0.5
                let yawRight = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -11.0 * .pi / 180.0) * baseAttitude
                let rightOut = try #require(absProc.process(AirMouseMotionSample(timestamp: 0.01, attitude: yawRight)).absolutePosition)
                #expect(rightOut.x > 0.70 && rightOut.x < 0.80)
                #expect(abs(rightOut.y - 0.5) < 0.02)

                // Pitch UP by 6° (around +X_world = worldRight) -> y < 0.5, x ≈ 0.5
                let pitchUp = MotionQuaternion.fromAxisAngle(axis: .unitX, angleRadians: 6.0 * .pi / 180.0) * baseAttitude
                let upOut = try #require(absProc.process(AirMouseMotionSample(timestamp: 0.02, attitude: pitchUp)).absolutePosition)
                #expect(abs(upOut.x - 0.5) < 0.02)
                #expect(upOut.y < 0.35)

                // 2. Relative Angular mode
                var relConfig = AirMouseConfiguration(
                    mode: .relativeAngular,
                    orientation: orientation,
                    relativeSensitivity: 1.0,
                    smoothingStrength: 0.0
                )
                relConfig.shakeToRecenterEnabled = false
                var relProc = AirMouseProcessor(configuration: relConfig)
                _ = relProc.process(AirMouseMotionSample(timestamp: 0.0, attitude: baseAttitude))

                // Pure pitch UP (+1.0 rad/s around +X_world = worldRight) -> dy < 0 (upward), dx ≈ 0
                let bodyPitchUp = baseAttitude.inverse.rotate(MotionVec3(x: 1.0, y: 0, z: 0))
                let relUp = try #require(relProc.process(AirMouseMotionSample(
                    timestamp: 0.01,
                    attitude: baseAttitude,
                    rotationRate: bodyPitchUp
                )).relativeDelta)
                #expect(abs(relUp.x) < 0.05)
                #expect(relUp.y < -5.0)

                // Pure yaw RIGHT (-1.0 rad/s around +Z_world) -> dx > 0 (rightward), dy ≈ 0
                let bodyYawRight = baseAttitude.inverse.rotate(MotionVec3(x: 0, y: 0, z: -1.0))
                let relRight = try #require(relProc.process(AirMouseMotionSample(
                    timestamp: 0.02,
                    attitude: baseAttitude,
                    rotationRate: bodyYawRight
                )).relativeDelta)
                #expect(relRight.x > 5.0)
                #expect(abs(relRight.y) < 0.05)
            }
        }
    }

    @Test("OneEuroFilter attenuates resting tremor while tracking rapid sweeps")
    func oneEuroFilterBehavior() {
        var filter = OneEuroFilter(minCutoff: 1.8, beta: 20.0, dCutoff: 1.0)
        _ = filter.filter(0.5, dt: 0.01)

        // High-frequency tiny +/-0.004 hand tremor at 100Hz should be strongly damped
        var maxDeviation = 0.0
        for i in 1...40 {
            let jitter = (i % 2 == 0) ? 0.504 : 0.496
            let y = filter.filter(jitter, dt: 0.01)
            maxDeviation = max(maxDeviation, abs(y - 0.5))
        }
        #expect(maxDeviation < 0.002)

        // Rapid sweep from 0.5 to 0.9 over 150ms should track closely with low lag
        var last = 0.5
        for i in 1...15 {
            let target = 0.5 + 0.4 * (Double(i) / 15.0)
            last = filter.filter(target, dt: 0.01)
        }
        #expect(last > 0.85)
    }

    @Test("Absolute mode emits continuous unclamped relative deltas while dragging and resumes absolute hover on release")
    func absoluteHybridDragForMacOSCompatibility() {
        var config = AirMouseConfiguration(
            mode: .absoluteRaycast,
            horizontalFOVDegrees: 44.0,
            aspectRatio: 16.0 / 9.0,
            absoluteDragScreenWidthCounts: 1500.0,
            smoothingStrength: 0.0
        )
        config.shakeToRecenterEnabled = false
        var processor = AirMouseProcessor(configuration: config)

        _ = processor.process(AirMouseMotionSample(timestamp: 0.0, attitude: .identity))

        // Hover to +11° right (x ≈ 0.75) -> emits absolutePosition, no relativeDelta
        let right11 = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -11.0 * .pi / 180.0)
        let hover = processor.process(AirMouseMotionSample(timestamp: 0.01, attitude: right11), isDragging: false)
        #expect(hover.absolutePosition != nil)
        #expect(hover.relativeDelta == nil)

        // Start dragging and swing right from +11° to +22° (quarter screen width -> +375 counts)
        let right22 = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -22.0 * .pi / 180.0)
        let drag1 = processor.process(AirMouseMotionSample(timestamp: 0.02, attitude: right22), isDragging: true)
        #expect(drag1.absolutePosition == nil)
        #expect(abs((drag1.relativeDelta?.x ?? 0) - 375.0) < 5.0)
        #expect(abs(drag1.relativeDelta?.y ?? 99) < 1.0)

        // Continue dragging past +22° edge to +30° -> still emits positive relative delta without edge stall!
        let right30 = MotionQuaternion.fromAxisAngle(axis: .unitZ, angleRadians: -30.0 * .pi / 180.0)
        let dragPastEdge = processor.process(AirMouseMotionSample(timestamp: 0.03, attitude: right30), isDragging: true)
        #expect(dragPastEdge.absolutePosition == nil)
        #expect((dragPastEdge.relativeDelta?.x ?? 0) > 250.0)

        // Release button at +11° -> resumes absolutePosition seamlessly!
        let resumed = processor.process(AirMouseMotionSample(timestamp: 0.04, attitude: right11), isDragging: false)
        #expect(resumed.absolutePosition != nil)
        #expect(resumed.relativeDelta == nil)
        #expect((resumed.absolutePosition?.x ?? 0) > 0.70)
    }

    @Test("Report ID 8 descriptor uses non-overlapping Button 8 instead of Buttons 1..3 to prevent macOS button clobbering")
    func absoluteDescriptorAvoidsButton1To3Conflict() {
        let desc = HIDReportDescriptor.absoluteMouse
        // Verify Button Page (0x05, 0x09) is followed by Usage Minimum 8 (0x19, 0x08) and Usage Maximum 8 (0x29, 0x08)
        let buttonPageIndex = desc.indices.first { idx in
            idx + 5 < desc.count && desc[idx] == 0x05 && desc[idx + 1] == 0x09
        }
        #expect(buttonPageIndex != nil)
        if let i = buttonPageIndex {
            #expect(desc[i + 2] == 0x19 && desc[i + 3] == 0x08)
            #expect(desc[i + 4] == 0x29 && desc[i + 5] == 0x08)
        }
    }
}
