import Foundation

enum PauseBehavior: String, CaseIterable {
    case freeze
    case hideOverlay

    var displayName: String {
        switch self {
        case .freeze: return "Freeze on last line"
        case .hideOverlay: return "Hide overlay"
        }
    }
}

enum SettingsKey {
    static let overlayX = "overlayX"
    static let overlayY = "overlayY"
    static let overlayWidth = "overlayWidth"
    static let overlayHeight = "overlayHeight"
    static let visibleLineCount = "visibleLineCount"
    static let pauseBehavior = "pauseBehavior"
    static let currentLineBrightness = "currentLineBrightness"
    static let fadedLineBrightness = "fadedLineBrightness"
    static let textColorHex = "textColorHex"
    static let adaptiveTextColor = "adaptiveTextColor"
    static let onboardingPlayer = "onboardingPlayer"
    static let onboardingCompleted = "onboardingCompleted"
    static let shortcutKeyCode = "shortcutKeyCode"
    static let shortcutModifiers = "shortcutModifiers"
    static let showsButtonHints = "showsButtonHints"
    static let autoScroll = "autoScroll"
    static let clickNoticeShown = "clickNoticeShown"
}
