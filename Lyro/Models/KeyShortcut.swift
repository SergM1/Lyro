import AppKit
import Carbon.HIToolbox

/// A keyboard shortcut that works in any app. Shows and hides the lyrics.
struct KeyShortcut: Equatable {
    let keyCode: Int
    let modifiers: NSEvent.ModifierFlags

    static let standard = KeyShortcut(keyCode: kVK_ANSI_L, modifiers: [.control, .command])

    /// Saved in place of a key when the user removes the shortcut.
    private static let noKey = -1

    /// The chosen shortcut, or nil if the user removed it.
    static var saved: KeyShortcut? {
        get {
            let defaults = UserDefaults.standard
            guard let keyCode = defaults.object(forKey: SettingsKey.shortcutKeyCode) as? Int else {
                return .standard
            }
            guard keyCode != noKey else { return nil }
            let modifiers = defaults.integer(forKey: SettingsKey.shortcutModifiers)
            return KeyShortcut(keyCode: keyCode, modifiers: NSEvent.ModifierFlags(rawValue: UInt(modifiers)))
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(Int(newValue?.modifiers.rawValue ?? 0), forKey: SettingsKey.shortcutModifiers)
            defaults.set(newValue?.keyCode ?? noKey, forKey: SettingsKey.shortcutKeyCode)
        }
    }

    init(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection([.control, .option, .shift, .command])
    }

    /// Nil if it would get in the way of typing.
    init?(event: NSEvent) {
        self.init(keyCode: Int(event.keyCode), modifiers: event.modifierFlags)
        guard !modifiers.isDisjoint(with: [.control, .option, .command]) else { return nil }
    }

    var carbonModifiers: Int {
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return flags
    }

    /// The keys as drawn on a Mac keyboard, such as ⌃ ⌘ L.
    var keys: [String] {
        var keys: [String] = []
        if modifiers.contains(.control) { keys.append("⌃") }
        if modifiers.contains(.option) { keys.append("⌥") }
        if modifiers.contains(.shift) { keys.append("⇧") }
        if modifiers.contains(.command) { keys.append("⌘") }
        return keys + [keyName]
    }

    private var keyName: String {
        switch keyCode {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default: return character ?? "Key \(keyCode)"
        }
    }

    /// The Latin letter on the key, even while a Russian layout is active.
    private var character: String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data

        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress,
                UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).uppercased()
        return text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty ? nil : text
    }
}
