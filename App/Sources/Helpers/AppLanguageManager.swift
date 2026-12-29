import BLEHIDOpenCore
import Foundation
import SwiftUI

/// Centralized live language manager for `BT 外设` (Open Edition iOS / iPadOS).
///
/// Defaults to `.system` (Simplified Chinese on Chinese OS, English on all other locales) and
/// switches SwiftUI views, `BLEHIDOpenCore` labels, and dynamic UIKit/alert strings live without restart.
@MainActor
final class AppLanguageManager: ObservableObject {
    @Published var selectedLanguage: AppLanguage {
        didSet {
            guard selectedLanguage != oldValue else { return }
            applySelection(selectedLanguage, persist: true)
        }
    }

    @Published private(set) var revision: Int = 0

    private let isPreviewOverride: Bool

    init() {
        #if DEBUG
        if let idx = ProcessInfo.processInfo.arguments.firstIndex(of: "-previewLanguage"),
           idx + 1 < ProcessInfo.processInfo.arguments.count,
           let parsed = AppLanguage(rawValue: ProcessInfo.processInfo.arguments[idx + 1]) {
            self.selectedLanguage = parsed
            self.isPreviewOverride = true
            AppLocalization.preferredLanguage = parsed
            return
        }
        #endif
        self.selectedLanguage = AppLocalization.preferredLanguage
        self.isPreviewOverride = false
    }

    var effectiveLanguage: AppLanguage {
        AppLocalization.resolveEffectiveLanguage(preference: selectedLanguage)
    }

    var effectiveLocale: Locale {
        Locale(identifier: effectiveLanguage.rawValue)
    }

    var isEnglish: Bool {
        effectiveLanguage == .english
    }

    var currentDisplayLabel: String {
        switch selectedLanguage {
        case .system:
            return isEnglish ? "Follow System (English)" : "跟随系统（简体中文）"
        case .zhHans:
            return "简体中文"
        case .english:
            return "English"
        }
    }

    private func applySelection(_ language: AppLanguage, persist: Bool) {
        if persist && !isPreviewOverride {
            AppLocalization.preferredLanguage = language
            switch language {
            case .system:
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            case .zhHans:
                UserDefaults.standard.set(["zh-Hans"], forKey: "AppleLanguages")
            case .english:
                UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
            }
        }
        revision &+= 1
    }
}

/// App-bundle dynamic string translator matching SwiftUI's active `AppLanguageManager` locale.
enum AppL10n {
    static func tr(_ key: String) -> String {
        AppLocalization.string(forKey: key, in: .main)
    }

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        AppLocalization.format(key, in: .main, args)
    }
}
