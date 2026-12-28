import AppKit

/// Passes a click Lyro caught on to the app behind. macOS allows this only with Accessibility permission.
enum ClickForwarder {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    /// Repeats the click that `event` finished. Lyro's window must already be ignoring the mouse.
    static func send(_ event: NSEvent) {
        let button: CGMouseButton
        let types: (down: CGEventType, up: CGEventType)
        switch event.type {
        case .leftMouseUp: (button, types) = (.left, (.leftMouseDown, .leftMouseUp))
        case .rightMouseUp: (button, types) = (.right, (.rightMouseDown, .rightMouseUp))
        default:
            button = CGMouseButton(rawValue: UInt32(event.buttonNumber)) ?? .center
            types = (.otherMouseDown, .otherMouseUp)
        }

        guard let original = event.cgEvent else { return }
        for type in [types.down, types.up] {
            let copy = CGEvent(
                mouseEventSource: CGEventSource(stateID: .hidSystemState),
                mouseType: type,
                mouseCursorPosition: original.location,
                mouseButton: button
            )
            copy?.flags = original.flags
            copy?.setIntegerValueField(.mouseEventClickState, value: Int64(max(1, event.clickCount)))
            copy?.post(tap: .cghidEventTap)
        }
    }
}
