import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: Store
    @ObservedObject var updater: Updater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            quickSwitch
            outputs
            general
        }
        .padding(.horizontal, 24)
        .padding(.top, 40) // clears the window buttons; the title bar inset already pads the bottom
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("SoundHop").font(.title.bold())
                Text(store.current.map { "Playing on \($0.name)" } ?? "No output selected").foregroundStyle(.secondary)
            }
        }
    }

    private var quickSwitch: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Quick switch").font(.headline)
                Spacer()
                ShortcutField(store: store, action: Store.cycleAction)
            }
            Text(store.message ?? hint)
                .font(.callout)
                .foregroundStyle(store.message == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .card()
    }

    private var hint: String {
        "Hold the modifier, tap the key to move through outputs, then let go. You can also click one. Add ⇧ to go back, or press Esc to cancel."
    }

    private var outputs: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Outputs").font(.headline)
            if store.devices.count + store.disconnected.count > 6 {
                ScrollView { outputRows }.frame(height: 336).card()
            } else {
                outputRows.card()
            }
        }
    }

    private var outputRows: some View {
        VStack(spacing: 0) {
            ForEach(store.devices) { device in
                if device != store.devices.first { Divider().padding(.leading, 60) }
                deviceRow(device)
            }
            ForEach(store.disconnected, id: \.uid) { device in
                Divider().padding(.leading, 60)
                HStack(spacing: 12) {
                    DeviceIcon(symbol: "speaker.slash")
                    rowText(device.name, "Not connected")
                    ShortcutField(store: store, action: device.uid)
                }
                .padding(12)
            }
        }
    }

    private func deviceRow(_ device: OutputDevice) -> some View {
        let active = device.objectID == store.currentID
        let shown = !store.prefs.skipped.contains(device.uid)
        return HStack(spacing: 12) {
            DeviceIcon(symbol: device.symbol, active: active)
            rowText(device.name, active ? "Playing now" : shown ? "Ready" : "Hidden from the switcher")
            ShortcutField(store: store, action: device.uid)
            Button { store.setCycled(device, !shown) } label: {
                Image(systemName: shown ? "eye" : "eye.slash").frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(shown ? "Hide from the switcher" : "Show in the switcher")
            .accessibilityLabel(shown ? "Hide \(device.name) from the switcher" : "Show \(device.name) in the switcher")
        }
        .padding(12)
    }

    private func rowText(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).fontWeight(.medium).lineLimit(1)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("General").font(.headline)
            VStack(spacing: 0) {
                switchRow("Open at login", loginError, Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                if updater.repository != nil {
                    Divider().padding(.leading, 16)
                    switchRow("Check for updates automatically", nil, $updater.automatic)
                }
                Divider().padding(.leading, 16)
                HStack {
                    rowText("Version \(updater.version)", updateStatus)
                    if let repository = updater.repository, let url = URL(string: "https://github.com/\(repository)") {
                        Link("GitHub", destination: url).padding(.trailing, 6)
                    }
                    if case .available = updater.state {
                        Button("Download…") { updater.openDownloadPage() }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Check for updates") { Task { await updater.check() } }
                            .disabled(updater.repository == nil || updater.state == .checking)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .card()
        }
    }

    private func switchRow(_ title: String, _ error: String?, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let error { Text(error).font(.callout).foregroundStyle(.red) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var updateStatus: String {
        guard updater.repository != nil else { return "This build has no update source" }
        switch updater.state {
        case .idle: return "Not checked yet"
        case .checking: return "Checking…"
        case .upToDate: return "Up to date"
        case .available(let version, _): return "Version \(version) is available"
        case .failed(let reason): return reason
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if on, status == .requiresApproval {
            loginError = "Allow SoundHop in System Settings › General › Login Items."
        }
    }
}

private struct ShortcutField: View {
    @ObservedObject var store: Store
    let action: String

    var body: some View {
        let shortcut = store.prefs.shortcuts[action]
        let isRecording = store.recording == action
        HStack(spacing: 4) {
            Button {
                isRecording ? store.stopRecording() : store.startRecording(action)
            } label: {
                Group {
                    if isRecording {
                        Text("Press keys…").foregroundStyle(Color.accentColor)
                    } else if let shortcut {
                        Keycaps(shortcut: shortcut)
                    } else {
                        Text("Add shortcut").foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 6)
                .frame(minHeight: 30)
                .background(isRecording ? Color.accentColor.opacity(0.15) : .clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(shortcut == nil ? "Add a shortcut" : "Change shortcut")
            if shortcut != nil {
                Button { store.clearShortcut(action) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Remove shortcut")
                    .accessibilityLabel("Remove shortcut")
            }
        }
    }
}
