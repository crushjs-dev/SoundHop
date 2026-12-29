import AppKit
import SwiftUI

/// Brief on-screen confirmation that never takes focus.
@MainActor
final class HUD {
    private let panel: NSPanel
    private var hideTask: Task<Void, Never>?
    private var switcher: SwitcherModel?
    var onHover: ((Int) -> Void)?
    var onPick: ((Int) -> Void)?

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
        switcher = nil
        panel.ignoresMouseEvents = true
        present(NSHostingView(rootView: HUDView(symbol: symbol, text: text)))
        announce(text)
        hideTask = Task { [panel] in
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    /// Stays up until `hide()` or `show()`.
    func showSwitcher(_ devices: [OutputDevice], index: Int) {
        if let switcher, switcher.devices == devices {
            switcher.index = index
        } else {
            let model = SwitcherModel(devices: devices, index: index)
            switcher = model
            let view = SwitcherHostingView(rootView: SwitcherView(model: model))
            view.tileAt = { point in model.frames.first { $0.value.contains(point) }?.key }
            view.onHover = { [weak self] in self?.onHover?($0) }
            view.onPick = { [weak self] in self?.onPick?($0) }
            panel.ignoresMouseEvents = false
            present(view, centered: true)
        }
        announce(devices[index].name)
    }

    func hide() {
        hideTask?.cancel()
        switcher = nil
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
    }

    private func present(_ view: NSView, centered: Bool = false) {
        hideTask?.cancel()
        let size = view.fittingSize
        panel.contentView = view
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrame(NSRect(x: area.midX - size.width / 2, y: centered ? area.midY - size.height / 2 : area.minY + 80, width: size.width, height: size.height),
                           display: true)
        }
        panel.orderFrontRegardless()
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

@MainActor
private final class SwitcherModel: ObservableObject {
    let devices: [OutputDevice]
    @Published var index: Int
    var frames: [Int: CGRect] = [:]

    init(devices: [OutputDevice], index: Int) {
        self.devices = devices
        self.index = index
    }
}

/// Handles the mouse in AppKit: the panel is never key, and a click with ⌃ held arrives as a right-click,
/// neither of which SwiftUI buttons cope with.
private final class SwitcherHostingView: NSHostingView<SwitcherView> {
    var tileAt: ((CGPoint) -> Int?)?
    var onHover: ((Int) -> Void)?
    var onPick: ((Int) -> Void)?
    private var tracking: NSTrackingArea?
    // A pointer that just happens to be where the switcher opens must not change the choice.
    private let openedAt = NSEvent.mouseLocation

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        if NSEvent.mouseLocation != openedAt, let index = tile(event) { onHover?(index) }
    }

    override func mouseDown(with event: NSEvent) { pick(event) }
    override func rightMouseDown(with event: NSEvent) { pick(event) }

    private func pick(_ event: NSEvent) {
        if let index = tile(event) { onPick?(index) }
    }

    private func tile(_ event: NSEvent) -> Int? { tileAt?(convert(event.locationInWindow, from: nil)) }
}

/// Tiles in the style of ⌘Tab.
private struct SwitcherView: View {
    @ObservedObject var model: SwitcherModel

    var body: some View {
        let devices = model.devices
        let columns = Array(repeating: GridItem(.fixed(132), spacing: 8), count: min(devices.count, 5))
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(devices.enumerated()), id: \.element.id) { offset, device in
                let selected = offset == model.index
                VStack(spacing: 10) {
                    DeviceIcon(symbol: device.symbol, active: selected, size: 60)
                    Text(device.name)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .multilineTextAlignment(.center)
                        .lineLimit(2, reservesSpace: true)
                }
                .padding(12)
                .frame(width: 132)
                .background(.primary.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { model.frames[offset] = $0 }
            }
        }
        .fixedSize()
        .padding(14)
        .glassPanel(cornerRadius: 30)
        .padding(20)
    }
}

private struct HUDView: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            DeviceIcon(symbol: symbol, active: true, size: 34)
            Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 420)
        }
        .fixedSize()
        .padding(.leading, 10)
        .padding(.trailing, 20)
        .padding(.vertical, 10)
        .glassPanel(cornerRadius: 27)
        .padding(20)
    }
}
