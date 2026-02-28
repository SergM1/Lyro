import SwiftUI
import ServiceManagement

@main
struct LyroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("Lyro", systemImage: "music.note") {
            Button("Toggle Overlay") {
                appDelegate.toggleOverlay()
            }

            Button("Reset Position & Size") {
                appDelegate.resetOverlayPosition()
            }

            Divider()

            Button("Settings...") {
                appDelegate.openSettings()
            }
            .keyboardShortcut(",", modifiers: [.command])

            Button("Check for Updates...") {
                appDelegate.checkForUpdates()
            }

            Divider()

            LaunchAtLoginToggle()

            Divider()

            Button("Quit Lyro") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}

private struct LaunchAtLoginToggle: View {
    @State private var isEnabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Launch at Login", isOn: $isEnabled)
            .onChange(of: isEnabled) { _, enabled in
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    isEnabled = SMAppService.mainApp.status == .enabled
                }
            }
    }
}
