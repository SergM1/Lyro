import SwiftUI

/// Shows the shortcut. Click it, then press new keys. Esc cancels, Delete removes the shortcut.
struct ShortcutRecorderView: View {
    @Binding var shortcut: KeyShortcut?
    @State private var monitor: Any?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        Button {
            isRecording ? stop() : start()
        } label: {
            if isRecording {
                Text("Press new keys").foregroundStyle(.secondary)
            } else if let shortcut {
                KeyCapsView(keys: shortcut.keys)
            } else {
                Text("None")
            }
        }
        .help("Click, then press new keys. Delete removes the shortcut.")
        .accessibilityLabel("Shortcut: \(shortcut?.keys.joined(separator: " ") ?? "none")")
        .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let escape = 53, delete = 51
            if let recorded = KeyShortcut(event: event) {
                shortcut = recorded
                stop()
            } else if event.keyCode == delete {
                shortcut = nil
                stop()
            } else if event.keyCode == escape {
                stop()
            } else {
                NSSound.beep()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
