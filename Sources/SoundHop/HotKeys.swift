import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32 // Carbon modifier mask
    var key: String

    static let defaultCycle = Shortcut(keyCode: UInt32(kVK_Tab), modifiers: UInt32(optionKey), key: "⇥")

    var label: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + key
    }

    func sameKeys(as other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    /// True while any of the shortcut's modifiers is physically down.
    var isHeld: Bool {
        let flags = NSEvent.modifierFlags
        return (modifiers & UInt32(controlKey) != 0 && flags.contains(.control))
            || (modifiers & UInt32(optionKey) != 0 && flags.contains(.option))
            || (modifiers & UInt32(cmdKey) != 0 && flags.contains(.command))
    }

    /// Nil unless the event has ⌘, ⌃ or ⌥, or is a function key; a bare letter would break typing.
    init?(event: NSEvent) {
        let code = Int(event.keyCode)
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .control, .option]) || Self.functionKeys[code] != nil else { return nil }
        var mask = 0
        if flags.contains(.command) { mask |= cmdKey }
        if flags.contains(.control) { mask |= controlKey }
        if flags.contains(.option) { mask |= optionKey }
        if flags.contains(.shift) { mask |= shiftKey }
        let typed = event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        keyCode = UInt32(code)
        modifiers = UInt32(mask)
        key = Self.functionKeys[code] ?? Self.specialKeys[code] ?? (typed.isEmpty ? "Key \(code)" : typed)
    }

    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7",
        kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13",
        kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤",
    ]
}

/// System-wide hot keys via Carbon, which needs no Accessibility permission.
final class HotKeyCenter {
    var onPress: ((String) -> Void)?
    private var refs: [String: EventHotKeyRef] = [:]
    private var actions: [UInt32: String] = [:]
    private var nextID: UInt32 = 1

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard status == noErr else { return status }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
            guard let action = center.actions[hotKey.id] else { return OSStatus(eventNotHandledErr) }
            center.onPress?(action)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Replaces every registration and returns the actions macOS refused.
    func register(_ shortcuts: [String: Shortcut]) -> Set<String> {
        unregisterAll()
        return Set(shortcuts.filter { !add($0.key, $0.value) }.keys)
    }

    @discardableResult
    func add(_ action: String, _ shortcut: Shortcut) -> Bool {
        remove(action)
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x5348_4F50, id: nextID) // 'SHOP'
        guard RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr,
              let ref else { return false }
        refs[action] = ref
        actions[nextID] = action
        nextID += 1
        return true
    }

    func remove(_ action: String) {
        if let ref = refs.removeValue(forKey: action) { UnregisterEventHotKey(ref) }
        actions = actions.filter { $0.value != action }
    }

    func unregisterAll() {
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs = [:]
        actions = [:]
    }
}
