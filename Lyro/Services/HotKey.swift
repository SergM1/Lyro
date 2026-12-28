import Carbon.HIToolbox
import os

/// Listens for one keyboard shortcut in every app. Uses Carbon because it needs no permission.
final class HotKey {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "HotKey")
    private let action: () -> Void
    private var shortcut: KeyShortcut?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(action: @escaping () -> Void) {
        self.action = action
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue().action()
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func listen(for newShortcut: KeyShortcut?) {
        guard newShortcut != shortcut else { return }
        stop()
        shortcut = newShortcut
        guard let newShortcut else { return }

        let id = EventHotKeyID(signature: OSType(0x4C59_524F), id: 1) // "LYRO"
        let status = RegisterEventHotKey(
            UInt32(newShortcut.keyCode), UInt32(newShortcut.carbonModifiers), id,
            GetApplicationEventTarget(), 0, &hotKey
        )
        if status != noErr {
            logger.error("Couldn't register the shortcut: \(status)")
        }
    }

    func stop() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        shortcut = nil
    }
}
