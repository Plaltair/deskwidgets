import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// A hosting view that tells its owner when its content changes size.
final class FittingHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?

    /// The panel never becomes the key window, so the first click must act on the button directly.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onSizeChange?()
    }
}

/// Owns the desktop panels. Keeps each one anchored on the right display when the widget's size
/// changes and when displays are connected, disconnected or rearranged.
@MainActor
public final class DesktopWindowManager {
    private struct Entry {
        let panel: DesktopPanel
        let view: NSView
        let anchor: WidgetAnchor
        let offset: CGPoint
        let display: DisplaySelector
        /// Transparent room around the content, for shadows. `offset` is measured from the content, not from this.
        let margins: Insets
    }

    private var entries: [String: Entry] = [:]
    private var pendingRepositions = Set<String>()
    private var observer: NSObjectProtocol?
    /// Called with a message when any part of a widget is off its display, and with `nil` when it is back.
    public var onPlacementWarning: ((_ id: String, _ message: String?) -> Void)?
    private var lastWarnings: [String: String] = [:]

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

    /// Shows (or replaces) a panel with any SwiftUI content.
    public func show<Content: View>(id: String, anchor: WidgetAnchor, offset: CGPoint = .zero,
                                    display: DisplaySelector = .main, clickThrough: Bool = false,
                                    appearance: NSAppearance? = nil, margins: Insets = .zero, @ViewBuilder content: () -> Content) {
        hide(id: id)
        let host = FittingHostingView(rootView: content())
        let panel = DesktopPanel(contentView: host, clickThrough: clickThrough, appearance: appearance)
        entries[id] = Entry(panel: panel, view: host, anchor: anchor, offset: offset, display: display, margins: margins)
        host.onSizeChange = { [weak self] in self?.sizeChanged(id) }
        position(id)
        panel.orderFrontRegardless()
    }

    /// Shows a parsed widget at the position and display it asks for.
    public func show(id: String, definition: WidgetDefinition, store: WidgetStateStore? = nil,
                     theme: WidgetTheme = WidgetTheme(), widgetFile: URL? = nil,
                     performAction: ((ButtonInvocation) -> Void)? = nil) {
        let store = store ?? WidgetStateStore()
        show(id: id, anchor: definition.position,
             offset: CGPoint(x: definition.offset.x, y: definition.offset.y),
             display: definition.display, clickThrough: definition.clickThrough,
             appearance: theme.appearance, margins: definition.layout.shadowMargins) {
            WidgetView(definition: definition, store: store, theme: theme, widgetFile: widgetFile,
                       performAction: performAction)
        }
    }

    public func hide(id: String) {
        pendingRepositions.remove(id)
        entries.removeValue(forKey: id)?.panel.close()
        if lastWarnings.removeValue(forKey: id) != nil { onPlacementWarning?(id, nil) }
    }

    public func isVisible(id: String) -> Bool { entries[id] != nil }

    /// The panel's frame, for tests and diagnostics.
    public func frame(of id: String) -> CGRect? { entries[id]?.panel.frame }

    // MARK: Positioning

    /// Content size changes arrive during layout; apply them on the next turn of the run loop.
    private func sizeChanged(_ id: String) {
        guard pendingRepositions.insert(id).inserted else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.pendingRepositions.remove(id) != nil else { return }
                self.position(id)
            }
        }
    }

    private func repositionAll() {
        for id in entries.keys { position(id) }
    }

    private func position(_ id: String) {
        guard let entry = entries[id] else { return }
        let screens = NSScreen.screens  // first = the main display (menu bar)
        let infos = screens.map { DisplayInfo(name: $0.localizedName, visibleFrame: $0.visibleFrame) }
        guard let resolution = DisplayResolver.resolve(entry.display, in: infos) else { return }
        let fitting = entry.view.fittingSize
        let margins = entry.margins
        let size = CGSize(width: max(0, fitting.width - margins.leading - margins.trailing),
                          height: max(0, fitting.height - margins.top - margins.bottom))
        // The widget is placed by its visible content; the window is a little bigger, so shadows are not cut off.
        let frame = Placement.frame(anchor: entry.anchor, offset: entry.offset, size: size,
                                    in: infos[resolution.index].visibleFrame)
        let windowFrame = Placement.windowFrame(contentFrame: frame, margins: margins)
        if entry.panel.frame != windowFrame { entry.panel.setFrame(windowFrame, display: true) }

        let warning = Placement.offScreenWarning(name: id, anchor: entry.anchor, offset: entry.offset,
                                                 frame: frame, in: infos[resolution.index].visibleFrame)
        if lastWarnings[id] != warning {
            lastWarnings[id] = warning
            onPlacementWarning?(id, warning)
        }
    }
}
