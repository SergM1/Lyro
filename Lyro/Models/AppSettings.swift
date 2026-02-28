import Foundation

enum BackgroundStyle: String {
    case none
    case vibrancyBlur
    case darkTint
}

enum SettingsKey {
    static let backgroundStyle = "backgroundStyle"
    static let overlayX = "overlayX"
    static let overlayY = "overlayY"
    static let overlayWidth = "overlayWidth"
    static let overlayHeight = "overlayHeight"
}
