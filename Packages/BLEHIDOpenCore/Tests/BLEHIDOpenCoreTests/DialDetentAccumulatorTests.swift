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

    @Test("v3 built-in creativeDial and updated presets expose Taptic Dial with valid geometry")
    func v3BuiltInDialPresetsGeometry() {
        for sc in ModularScreenClass.allCases {
            let presets = [
                ModularPanelPreset.defaultCreativeDialPreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultAirMousePreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultAirMouseLandscapePreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultComboLandscapePreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultMediaPresenterPreset(for: .macOS, screenClass: sc),
                ModularPanelPreset.defaultIPadPreset(screenClass: sc),
                ModularPanelPreset.defaultAndroidTabletPreset(screenClass: sc)
            ]
            for preset in presets {
                #expect(preset.widgets.contains { $0.item == .interactive(.tapticDial) })
                #expect(preset.widget(atRow: preset.customizeRow, col: preset.customizeCol) == nil)
                for i in 0..<preset.widgets.count {
                    let w = preset.widgets[i]
                    #expect(preset.isValidRect(row: w.row, col: w.col, colSpan: w.colSpan, rowSpan: w.rowSpan))
                    for j in (i + 1)..<preset.widgets.count {
                        #expect(!w.overlaps(preset.widgets[j]))
                    }
                }
            }
        }
    }
}
