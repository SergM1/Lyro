import SwiftUI

@main
struct LyroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("Lyro", systemImage: "music.note") {
            Button("Toggle Overlay") {
                appDelegate.toggleOverlay()
            }

            Divider()

            Button("Settings...") {
                appDelegate.openSettings()
            }
            .keyboardShortcut(",", modifiers: [.command])

            Divider()

            Button("Quit Lyro") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
