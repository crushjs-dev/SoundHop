import SwiftUI

/// Shown when the menu bar icon is clicked.
struct MenuPanel: View {
    @ObservedObject var store: Store
    @ObservedObject var updater: Updater
    let openSettings: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Sound output").font(.headline)
                Spacer()
                if let shortcut = store.prefs.shortcuts[Store.cycleAction] { Keycaps(shortcut: shortcut) }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)

            ForEach(store.devices) { device in
                let active = device.objectID == store.currentID
                Button { store.select(device); close() } label: {
                    HStack(spacing: 10) {
                        DeviceIcon(symbol: device.symbol, active: active)
                        Text(device.name).fontWeight(active ? .semibold : .regular).lineLimit(1)
                        Spacer(minLength: 8)
                        if let shortcut = store.prefs.shortcuts[device.uid] { Keycaps(shortcut: shortcut) }
                    }
                    .padding(6)
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityAddTraits(active ? .isSelected : [])
            }

            Divider().padding(.vertical, 6)

            if case .available(let version, _) = updater.state {
                action("Download version \(version)", "arrow.down.circle") { updater.openDownloadPage(); close() }
            }
            action("Settings…", "gearshape") { close(); openSettings() }
            action("Quit SoundHop", "power") { NSApp.terminate(nil) }
        }
        .padding(12)
        .frame(width: 300)
    }

    private func action(_ title: String, _ symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label { Text(title) } icon: { Image(systemName: symbol).frame(width: 20) }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
        }
        .buttonStyle(RowButtonStyle())
    }
}
