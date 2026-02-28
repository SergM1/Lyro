import Foundation

enum BackgroundStyle: String, CaseIterable {
    case none
    case vibrancyBlur
    case darkTint

    var displayName: String {
        switch self {
        case .none: return "None"
        case .vibrancyBlur: return "Vibrancy Blur"
        case .darkTint: return "Dark Tint"
        }
    }
}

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
    static let backgroundStyle = "backgroundStyle"
    static let overlayX = "overlayX"
    static let overlayY = "overlayY"
    static let overlayWidth = "overlayWidth"
    static let overlayHeight = "overlayHeight"
    static let visibleLineCount = "visibleLineCount"
    static let pauseBehavior = "pauseBehavior"
    static let currentLineBrightness = "currentLineBrightness"
    static let fadedLineBrightness = "fadedLineBrightness"
    static let textColorHex = "textColorHex"
    static let blurOpacity = "blurOpacity"
    static let tintOpacity = "tintOpacity"
}
