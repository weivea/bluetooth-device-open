import Testing
@testable import BLEHIDOpenCore

@Suite("Taptic Dial Detent Accumulator & Modular Catalog")
struct DialDetentAccumulatorTests {

    @Test("DialDetentAccumulator handles ±pi wrap-around and exact detent steps")
    func dialDetentWrapAround() {
        var dial = DialDetentAccumulator(stepDegrees: 15.0)
        // +175° -> -165° is +20° clockwise across ±180°
        dial.begin(atAngleRadians: 175.0 * .pi / 180.0)
        let first = dial.update(angleRadians: -165.0 * .pi / 180.0)
        #expect(first.steps == 1)
        #expect(first.fractionalDelta > 1.0)

        // +15° more clockwise -> remainder 5° + 15° = 20° -> 1 step (5° left)
        let second = dial.update(angleRadians: -150.0 * .pi / 180.0)
        #expect(second.steps == 1)

        // -35° counter-clockwise -> 5° - 35° = -30° -> exact -2 steps
        let third = dial.update(angleRadians: -185.0 * .pi / 180.0)
        #expect(third.steps == -2)
    }

    @Test("TapticDial widget enforces 2x2 minimum span and is exposed in ModularComponentCatalog")
    func tapticDialCatalogConstraints() {
        #expect(ModularInteractiveWidget.tapticDial.minColSpan == 2)
        #expect(ModularInteractiveWidget.tapticDial.minRowSpan == 2)
        #expect(ModularComponentCatalog.items(in: .interactive).contains(.interactive(.tapticDial)))
        #expect(TapticDialMode.scroll.nextMode() == .volume)
        #expect(TapticDialMode.brightness.nextMode() == .scroll)
    }
}
