import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: Store
    @ObservedObject var updater: Updater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Switch output") { ShortcutField(store: store, action: Store.cycleAction) }
            } footer: {
                footnote(store.message ?? "Hold the modifier and tap the key to move through outputs, then let go to switch. Add ⇧ to go back, or press Esc to cancel.",
                         isError: store.message != nil)
            }

            Section("Outputs") {
                ForEach(store.devices) { device in
                    LabeledContent {
                        ShortcutField(store: store, action: device.uid)
                    } label: {
                        Label(device.name, systemImage: device.symbol)
                        Toggle("Show in switcher", isOn: Binding(
                            get: { !store.prefs.skipped.contains(device.uid) },
                            set: { store.setCycled(device, $0) }
                        ))
                        .toggleStyle(.checkbox)
                    }
                }
                ForEach(store.disconnected, id: \.uid) { device in
                    LabeledContent {
                        ShortcutField(store: store, action: device.uid)
                    } label: {
                        Text(device.name)
                        Text("Not connected")
                    }
                }
            }

            Section {
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
            } footer: {
                if let loginError { footnote(loginError, isError: true) }
            }

            Section("Updates") {
                if updater.repository != nil {
                    Toggle("Check for updates automatically", isOn: $updater.automatic)
                }
                LabeledContent {
                    if case .available = updater.state {
                        Button("Download…") { updater.openDownloadPage() }
                    } else {
                        Button("Check for Updates") { Task { await updater.check() } }
                            .disabled(updater.repository == nil || updater.state == .checking)
                    }
                } label: {
                    Text("Version \(updater.version)")
                    Text(updateStatus)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 580)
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

    private func footnote(_ text: String, isError: Bool) -> some View {
        Text(text)
            .font(.callout)
            .multilineTextAlignment(.leading)
            .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity, alignment: .leading)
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
        HStack(spacing: 6) {
            Button {
                isRecording ? store.stopRecording() : store.startRecording(action)
            } label: {
                Text(isRecording ? "Press keys…" : shortcut?.label ?? "Set shortcut").frame(minWidth: 90)
            }
            Button { store.clearShortcut(action) } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove shortcut")
                .accessibilityLabel("Remove shortcut")
                .opacity(shortcut == nil ? 0 : 1)
                .disabled(shortcut == nil)
        }
    }
}
