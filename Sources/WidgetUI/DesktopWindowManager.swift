import AppKit
import SwiftUI
import WidgetCore

/// Owns the desktop panels and keeps them positioned as displays change.
@MainActor
public final class DesktopWindowManager {
    private struct Entry {
        let panel: DesktopPanel
        let anchor: WidgetAnchor
        let offset: CGPoint
    }

    private var entries: [String: Entry] = [:]
    private var observer: NSObjectProtocol?

    public init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.repositionAll() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Shows (or replaces) a widget panel with the given id.
    public func show<Content: View>(id: String, anchor: WidgetAnchor, offset: CGPoint = .zero,
                                    clickThrough: Bool = false, @ViewBuilder content: () -> Content) {
        hide(id: id)
        let host = NSHostingView(rootView: content())
        let panel = DesktopPanel(contentView: host, clickThrough: clickThrough)
        entries[id] = Entry(panel: panel, anchor: anchor, offset: offset)
        position(panel, anchor: anchor, offset: offset)
        panel.orderFrontRegardless()
    }

    public func hide(id: String) {
        entries.removeValue(forKey: id)?.panel.close()
    }

    public func isVisible(id: String) -> Bool { entries[id] != nil }

    private func repositionAll() {
        for entry in entries.values { position(entry.panel, anchor: entry.anchor, offset: entry.offset) }
    }

    private func position(_ panel: DesktopPanel, anchor: WidgetAnchor, offset: CGPoint) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = panel.contentView?.fittingSize ?? panel.frame.size
        panel.setFrame(Placement.frame(anchor: anchor, offset: offset, size: size, in: screen.visibleFrame),
                       display: true)
    }
}
