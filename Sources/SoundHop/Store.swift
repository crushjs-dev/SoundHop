import AppKit
import Carbon.HIToolbox
import CoreAudio

struct Preferences: Codable {
    var shortcuts: [String: Shortcut] = [Store.cycleAction: .defaultCycle] // action -> shortcut
    var skipped: Set<String> = []                                          // UIDs left out of the switcher
    var names: [String: String] = [:]                                      // last known name per UID
    var recent: [String] = []                                              // UIDs, most recently used first
}

enum SwitchResult {
    case switched(OutputDevice)
    case failed(String)
}

@MainActor
final class Store: ObservableObject {
    /// Every other action is a device UID.
    nonisolated static let cycleAction = "cycle"
    private static let reverseAction = "switcher.reverse"
    private static let cancelAction = "switcher.cancel"
    private static let defaultsKey = "preferences"

    @Published private(set) var devices: [OutputDevice] = []
    @Published private(set) var currentID: AudioObjectID?
    @Published private(set) var prefs = Preferences()
    @Published private(set) var recording: String?
    @Published private(set) var message: String?

    var onResult: ((SwitchResult) -> Void)?
    /// Called with the outputs and highlighted index while the switcher is open, and nil when it closes.
    var onSwitcher: (((devices: [OutputDevice], index: Int)?) -> Void)?
    private var switcher: (devices: [OutputDevice], index: Int)?
    private var releaseTimer: Timer?
    private let hotKeys = HotKeyCenter()
    private var keyMonitor: Any?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data) {
            prefs = saved
        }
        refresh()
    }

    func start() {
        AudioOutput.observe { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        hotKeys.onPress = { [weak self] action in MainActor.assumeIsolated { self?.perform(action) } }
        registerHotKeys()
    }

    var current: OutputDevice? { devices.first { $0.objectID == currentID } }

    /// Unplugged devices that still own a shortcut, so it can be seen and removed.
    var disconnected: [(uid: String, name: String)] {
        prefs.shortcuts.keys
            .filter { uid in uid != Self.cycleAction && !devices.contains { $0.uid == uid } }
            .map { (uid: $0, name: prefs.names[$0] ?? "Unknown device") }
            .sorted { $0.name < $1.name }
    }

    func refresh() {
        devices = AudioOutput.devices()
        currentID = AudioOutput.currentID()
        if let uid = current?.uid, prefs.recent.first != uid {
            prefs.recent.removeAll { $0 == uid }
            prefs.recent.insert(uid, at: 0)
            save()
        }
    }

    // MARK: Switching

    func perform(_ action: String) {
        if action == Self.reverseAction { return advanceSwitcher(by: -1) }
        if action == Self.cancelAction { return closeSwitcher(commit: false) }
        if action == Self.cycleAction, switcher != nil { return advanceSwitcher(by: 1) }
        closeSwitcher(commit: false)
        refresh()
        if action == Self.cycleAction {
            openSwitcher()
        } else if let device = devices.first(where: { $0.uid == action }) {
            select(device)
        } else {
            onResult?(.failed("\(prefs.names[action] ?? "That output") isn’t connected"))
        }
    }

    func select(_ device: OutputDevice) {
        let ok = AudioOutput.setCurrent(device)
        refresh()
        onResult?(ok ? .switched(device) : .failed("Couldn’t switch to \(device.name)"))
    }

    /// Steps to the next output by name, with no switcher.
    func cycle() {
        guard let candidates = candidates() else { return }
        let index = candidates.firstIndex { $0.objectID == currentID }
        select(candidates[index.map { ($0 + 1) % candidates.count } ?? 0])
    }

    private func candidates() -> [OutputDevice]? {
        let included = devices.filter { !prefs.skipped.contains($0.uid) }
        if included.contains(where: { $0.objectID != currentID }) { return included }
        onResult?(.failed("No other output to switch to"))
        return nil
    }

    // MARK: Switcher (works like ⌘Tab: hold, tap to move, release to choose)

    private func openSwitcher() {
        // A bare function key has no modifier to hold, so it just steps.
        guard let shortcut = prefs.shortcuts[Self.cycleAction],
              shortcut.modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else { return cycle() }
        guard let candidates = candidates() else { return }
        let rank = Dictionary(uniqueKeysWithValues: prefs.recent.enumerated().map { ($1, $0) })
        let ordered = candidates.enumerated().sorted {
            (rank[$0.element.uid] ?? .max, $0.offset) < (rank[$1.element.uid] ?? .max, $1.offset)
        }.map(\.element)
        switcher = (ordered, ordered[0].objectID == currentID ? 1 : 0)

        let shift = UInt32(shiftKey)
        if shortcut.modifiers & shift == 0 {
            hotKeys.add(Self.reverseAction, Shortcut(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers | shift, key: ""))
        }
        hotKeys.add(Self.cancelAction, Shortcut(keyCode: UInt32(kVK_Escape), modifiers: shortcut.modifiers, key: ""))

        // Watching for release with a global event monitor would need Accessibility permission; polling doesn't.
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if !shortcut.isHeld { self?.closeSwitcher(commit: true) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        releaseTimer = timer
        onSwitcher?(switcher)
    }

    private func advanceSwitcher(by step: Int) {
        guard var open = switcher else { return }
        open.index = (open.index + step + open.devices.count) % open.devices.count
        switcher = open
        onSwitcher?(open)
    }

    func highlight(_ index: Int) {
        guard let open = switcher, open.index != index, open.devices.indices.contains(index) else { return }
        advanceSwitcher(by: index - open.index)
    }

    func choose(_ index: Int) {
        highlight(index)
        closeSwitcher(commit: true)
    }

    private func closeSwitcher(commit: Bool) {
        guard let open = switcher else { return }
        switcher = nil
        releaseTimer?.invalidate()
        releaseTimer = nil
        hotKeys.remove(Self.reverseAction)
        hotKeys.remove(Self.cancelAction)
        onSwitcher?(nil)
        // Look the choice up again by UID in case it was unplugged meanwhile.
        if commit { perform(open.devices[open.index].uid) }
    }

    // MARK: Preferences

    func setCycled(_ device: OutputDevice, _ on: Bool) {
        if on { prefs.skipped.remove(device.uid) } else { prefs.skipped.insert(device.uid) }
        save()
    }

    func clearShortcut(_ action: String) {
        stopRecording()
        prefs.shortcuts[action] = nil
        message = nil
        save()
        registerHotKeys()
    }

    func startRecording(_ action: String) {
        stopRecording()
        message = nil
        recording = action
        hotKeys.unregisterAll() // so combinations already in use reach the recorder
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.record(event) }
            return nil
        }
    }

    func stopRecording() {
        guard recording != nil else { return }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        recording = nil
        registerHotKeys()
    }

    private func record(_ event: NSEvent) {
        guard let action = recording else { return }
        if Int(event.keyCode) == kVK_Escape { return stopRecording() }
        guard let shortcut = Shortcut(event: event) else {
            message = "Include ⌘, ⌃ or ⌥, or use a function key."
            return
        }
        if let other = prefs.shortcuts.first(where: { $0.key != action && $0.value.sameKeys(as: shortcut) }) {
            message = "\(shortcut.label) is already used for “\(title(of: other.key))”."
            return
        }
        let previous = prefs.shortcuts[action]
        prefs.shortcuts[action] = shortcut
        message = nil
        stopRecording() // registers the new set
        if message != nil, hotKeys.register(prefs.shortcuts).contains(action) {
            prefs.shortcuts[action] = previous
            _ = hotKeys.register(prefs.shortcuts)
            message = "macOS wouldn’t accept \(shortcut.label). Try another combination."
        }
        if let device = devices.first(where: { $0.uid == action }) { prefs.names[action] = device.name }
        save()
    }

    private func title(of action: String) -> String {
        action == Self.cycleAction ? "Switch output" : prefs.names[action] ?? "another device"
    }

    private func registerHotKeys() {
        let failed = hotKeys.register(prefs.shortcuts)
        if !failed.isEmpty {
            message = "Shortcut unavailable for: \(failed.map(title).sorted().joined(separator: ", "))."
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(prefs) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
