import AppKit
import SwiftUI

/// Brief on-screen confirmation that never takes focus.
@MainActor
final class HUD {
    private let panel: NSPanel
    private var hideTask: Task<Void, Never>?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    func show(symbol: String, text: String) {
        present(HUDView(symbol: symbol, text: text), announcing: text)
        hideTask = Task { [panel] in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    /// Stays up until `hide()` or `show()`.
    func showSwitcher(_ devices: [OutputDevice], index: Int) {
        present(SwitcherView(devices: devices, index: index), announcing: devices[index].name, centered: true)
    }

    func hide() {
        hideTask?.cancel()
        panel.orderOut(nil)
    }

    private func present(_ content: some View, announcing text: String, centered: Bool = false) {
        hideTask?.cancel()
        let view = NSHostingView(rootView: content)
        let size = view.fittingSize
        panel.contentView = view
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrame(NSRect(x: area.midX - size.width / 2, y: centered ? area.midY - size.height / 2 : area.minY + 80, width: size.width, height: size.height),
                           display: true)
        }
        panel.orderFrontRegardless()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

private struct SwitcherView: View {
    let devices: [OutputDevice]
    let index: Int

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(devices.enumerated()), id: \.element.id) { offset, device in
                let selected = offset == index
                HStack(spacing: 12) {
                    Image(systemName: device.symbol).font(.system(size: 20)).frame(width: 30)
                    Text(device.name).font(.system(size: 15, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(width: 340, height: 44)
                .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.separator))
    }
}

private struct HUDView: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 22)).frame(width: 30)
            Text(text).font(.system(size: 16, weight: .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 420)
        }
        .fixedSize()
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
    }
}
