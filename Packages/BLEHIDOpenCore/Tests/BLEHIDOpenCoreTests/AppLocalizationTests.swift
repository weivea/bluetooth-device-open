import Foundation
import Testing
@testable import BLEHIDOpenCore

@Suite("Open Edition Bilingual Localization", .serialized)
struct AppLocalizationTests {
    @Test("System language resolution maps zh* to zhHans and all non-zh locales to english")
    func systemLanguageResolution() {
        #expect(AppLocalization.resolveEffectiveLanguage(preference: .system, systemLanguages: ["zh-Hans-CN"]) == .zhHans)
        #expect(AppLocalization.resolveEffectiveLanguage(preference: .system, systemLanguages: ["en-US"]) == .english)
        #expect(AppLocalization.resolveEffectiveLanguage(preference: .system, systemLanguages: ["ko-KR"]) == .english)
        #expect(AppLocalization.resolveEffectiveLanguage(preference: .english, systemLanguages: ["zh-Hans-CN"]) == .english)
    }

    @Test("Core UI labels, built-in presets, dial modes, and OS badges switch cleanly to English")
    func bilingualCoreStrings() {
        let comboPreset = ModularPanelPreset.defaultComboPreset(for: .macOS)
        var macOnlyPreset = comboPreset
        macOnlyPreset.isBuiltIn = false
        macOnlyPreset.compatibleDeviceTypes = [HostDeviceType.macOS]

        AppLocalization.withOverride(.zhHans) {
            #expect(ComboBarCategory.customModules.title == "功能模块")
            #expect(TapticDialMode.scroll.title == "页面滚动")
            #expect(comboPreset.localizedName == "键鼠一体")
            #expect(macOnlyPreset.compatibilityBadgeTitle == "Mac 专用")
        }

        AppLocalization.withOverride(.english) {
            #expect(ComboBarCategory.customModules.title == "Modules")
            #expect(TapticDialMode.scroll.title == "Page Scroll")
            #expect(comboPreset.localizedName == "Trackpad Deck")
            #expect(macOnlyPreset.compatibilityBadgeTitle == "Mac Only")
        }
    }
}
