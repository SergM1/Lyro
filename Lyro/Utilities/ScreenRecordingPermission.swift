import AppKit

/// Adaptive text color looks at the screen behind the lyrics, which needs Screen Recording permission.
enum ScreenRecordingPermission {
    static let title = "Screen Recording Permission Required"
    static let explanation = "Adaptive Text Color needs Screen Recording permission to see what's behind the lyrics overlay. Please enable it for Lyro in System Settings > Privacy & Security > Screen Recording, then try again."

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows macOS's question, the first time only.
    static func request() { CGRequestScreenCaptureAccess() }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    static func explain() {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = explanation
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { openSystemSettings() }
    }
}
