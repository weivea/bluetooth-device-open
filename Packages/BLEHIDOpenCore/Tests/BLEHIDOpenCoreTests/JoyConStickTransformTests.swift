import Testing
@testable import BLEHIDOpenCore

@Suite("Joy-Con Stick Axis Transform, Orientation & Motion Kinematics")
struct JoyConStickTransformTests {

    @Test("Switch sideways pre-rotation matches real physical Joy-Con L (90° CCW) and Joy-Con R (90° CW)")
    func switchSidewaysRotationMath() {
        let leftUp = JoyConStickAxisMode.switchSideways.transform(x: 0, y: -1, side: .left, isHorizontal: true)
        #expect(leftUp.x == 1 && leftUp.y == 0)

        let leftRight = JoyConStickAxisMode.switchSideways.transform(x: 1, y: 0, side: .left, isHorizontal: true)
        #expect(leftRight.x == 0 && leftRight.y == 1)

        let rightUp = JoyConStickAxisMode.switchSideways.transform(x: 0, y: -1, side: .right, isHorizontal: true)
        #expect(rightUp.x == -1 && rightUp.y == 0)

        let rightRight = JoyConStickAxisMode.switchSideways.transform(x: 1, y: 0, side: .right, isHorizontal: true)
        #expect(rightRight.x == 0 && rightRight.y == -1)

        let verticalLeft = JoyConStickAxisMode.switchSideways.transform(x: 0.4, y: -0.8, side: .left, isHorizontal: false)
        #expect(verticalLeft.x == 0.4 && verticalLeft.y == -0.8)
    }

    @Test("Standard, invertY, invertXY, and stick channel resolution behave accurately")
    func transformsAndChannels() {
        let invY = JoyConStickAxisMode.invertY.transform(x: 0.5, y: -0.75, side: .right, isHorizontal: true)
        #expect(invY.x == 0.5 && invY.y == 0.75)

        let invXY = JoyConStickAxisMode.invertXY.transform(x: 0.5, y: -0.75, side: .left, isHorizontal: false)
        #expect(invXY.x == -0.5 && invXY.y == 0.75)

        #expect(!JoyConStickChannel.auto.resolvedUsesRightStick(side: .right, isHorizontal: true))
        #expect(JoyConStickChannel.auto.resolvedUsesRightStick(side: .right, isHorizontal: false))
        #expect(!JoyConStickChannel.auto.resolvedUsesRightStick(side: .left, isHorizontal: false))
    }

    @Test("Joy-Con L and Joy-Con R presets allow flexible portrait and landscape rotation")
    func joyConFlexibleOrientation() {
        let left = ModularPanelPreset.defaultJoyConLeftGamepadPreset()
        let right = ModularPanelPreset.defaultJoyConRightGamepadPreset()
        #expect(left.supportsFlexibleOrientation && right.supportsFlexibleOrientation)
        #expect(left.enforcedOrientationLock == nil && right.enforcedOrientationLock == nil)
        #expect(!left.requiresLandscapeOnly && !right.requiresLandscapeOnly)
        #expect(ModularPanelPreset.defaultXboxGamepadPreset().requiresLandscapeOnly)
    }

    @Test("GamepadMotionKinematics preserves intuitive steering and gyro aim across portrait and both landscapes")
    func motionKinematicsSigns() {
        #expect(GamepadMotionKinematics.tiltSteerRawX(gravityX: 0, gravityY: -0.5, orientation: .landscapeRight) > 0)
        #expect(GamepadMotionKinematics.tiltSteerRawX(gravityX: 0, gravityY: 0.5, orientation: .landscapeLeft) > 0)
        #expect(GamepadMotionKinematics.tiltSteerRawX(gravityX: 0.5, gravityY: 0, orientation: .portrait) > 0)
        #expect(GamepadMotionKinematics.gyroAimRawAxes(rotationRateX: -1.0, rotationRateY: 0, orientation: .portrait).pitch < 0)
    }

    @Test("Joy-Con L and R map SL, SR, L/R, and ZL/ZR to 4 mutually distinct HID outputs with zero overlap")
    func joyConShoulderMappingIsCollisionFree() {
        let left = JoyConShoulderMapping.mapping(for: .left)
        let right = JoyConShoulderMapping.mapping(for: .right)
        #expect(Set(left.allOutputs).count == 4)
        #expect(Set(right.allOutputs).count == 4)
        #expect(left.outerShoulder != left.sl)
        #expect(right.outerShoulder != right.sr)
    }
}
