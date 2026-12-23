import UIKit

@MainActor
enum HapticFeedback {
    static func light() {
        guard UserDefaults.standard.bool(forKey: AppSettingsKey.hapticsEnabled) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        guard UserDefaults.standard.bool(forKey: AppSettingsKey.hapticsEnabled) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func selection() {
        guard UserDefaults.standard.bool(forKey: AppSettingsKey.hapticsEnabled) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
