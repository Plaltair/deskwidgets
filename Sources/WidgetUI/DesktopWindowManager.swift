import AppKit
import SwiftUI
import WidgetCore
import WidgetRuntime

/// A hosting view that tells its owner when its content changes size.
final class FittingHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?
    /// Called when the user lets go of a widget they dragged to a new place.
    var onDragEnd: (() -> Void)?
    /// Called while it is dragged, with where the mouse would put the window. The owner moves it there,
    /// or nearby: `snapping` is `false` while ⌘ is held, to place it freely.
    var onDrag: ((_ origin: NSPoint, _ snapping: Bool) -> Void)?
    private(set) var isDragging = false
    /// While arranging, the mouse moves the widget instead of pressing its buttons.
    var isArranging = false {
        didSet {
            wantsLayer = true
            layer?.borderWidth = isArranging ? 2 : 0
            layer?.borderColor = NSColor.controlAccentColor.cgColor
            // The tint also makes see-through parts of the widget catch the mouse.
            layer?.backgroundColor = isArranging ? NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor : nil
            layer?.cornerRadius = isArranging ? 8 : 0
        }
    }
    private var dragStart: (mouse: NSPoint, window: NSPoint)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isArranging else { return super.hitTest(point) }
        return frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard isArranging, let window else { return super.mouseDown(with: event) }
        dragStart = (NSEvent.mouseLocation, window.frame.origin)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isArranging, let start = dragStart else { return super.mouseDragged(with: event) }
        let mouse = NSEvent.mouseLocation
        isDragging = true
        onDrag?(NSPoint(x: start.window.x + mouse.x - start.mouse.x, y: start.window.y + mouse.y - start.mouse.y),
                !event.modifierFlags.contains(.command))
    }

    override func mouseUp(with event: NSEvent) {
        guard isArranging else { return super.mouseUp(with: event) }
        dragStart = nil
        guard isDragging else { return }
        isDragging = false
        onDragEnd?()
    }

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
        var offset: CGPoint
        let display: DisplaySelector
        /// Transparent room around the content, for shadows. `offset` is measured from the content, not from this.
        let margins: Insets
        let clickThrough: Bool
        /// Puts the view in or out of arranging mode.
        let setArranging: (Bool) -> Void
        let isDragging: () -> Bool
    }

    private var entries: [String: Entry] = [:]
    private var pendingRepositions = Set<String>()
    private var observer: NSObjectProtocol?
    /// Called with a message when any part of a widget is off its display, and with `nil` when it is back.
    public var onPlacementWarning: ((_ id: String, _ message: String?) -> Void)?
    private var lastWarnings: [String: String] = [:]
    /// The alignment lines shown while a widget is dragged.
    private var guides: GuideOverlay?
    /// Called when the user drags a widget, with its new offset. Return `false` if it could not be kept,
    /// and the widget goes back where it was.
    public var onMove: ((_ id: String, _ offset: CGPoint) -> Bool)?
    /// While `true`, widgets can be dragged around, and they float above other windows so they can be reached.
    public var isArranging = false {
        didSet {
            hideGuides()
            for entry in entries.values { applyArranging(to: entry) }
        }
    }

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
        let entry = Entry(panel: panel, view: host, anchor: anchor, offset: offset, display: display,
                          margins: margins, clickThrough: clickThrough,
                          setArranging: { [weak host] in host?.isArranging = $0 },
                          isDragging: { [weak host] in host?.isDragging ?? false })
        entries[id] = entry
        host.onSizeChange = { [weak self] in self?.sizeChanged(id) }
        host.onDragEnd = { [weak self] in self?.dragEnded(id) }
        host.onDrag = { [weak self] in self?.dragged(id, to: $0, snapping: $1) }
        if isArranging { applyArranging(to: entry) }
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
        if entries[id]?.isDragging() == true { hideGuides() }
        entries.removeValue(forKey: id)?.panel.close()
        if lastWarnings.removeValue(forKey: id) != nil { onPlacementWarning?(id, nil) }
    }

    public func isVisible(id: String) -> Bool { entries[id] != nil }

    /// The panel's frame, for tests and diagnostics.
    public func frame(of id: String) -> CGRect? { entries[id]?.panel.frame }

    // MARK: Arranging

    private func applyArranging(to entry: Entry) {
        entry.setArranging(isArranging)
        entry.panel.ignoresMouseEvents = isArranging ? false : entry.clickThrough
        entry.panel.level = isArranging ? .floating : DesktopPanel.desktopLevel
    }

    private func dragged(_ id: String, to origin: NSPoint, snapping: Bool) {
        guard let entry = entries[id], let visible = visibleFrame(for: entry.display) else { return }
        var content = contentFrame(windowFrame: CGRect(origin: origin, size: entry.panel.frame.size),
                                   margins: entry.margins)
        var lines: [Snapping.Guide] = []
        if snapping {
            let others = entries
                .filter { $0.key != id && visibleFrame(for: $0.value.display) == visible }
                .map { contentFrame(windowFrame: $0.value.panel.frame, margins: $0.value.margins) }
            (content, lines) = Snapping.snap(content, in: visible, others: others)
        }
        entry.panel.setFrameOrigin(Placement.windowFrame(contentFrame: content, margins: entry.margins).origin)

        let offset = Placement.offset(of: content, anchor: entry.anchor, in: visible)
        let overlay = guides ?? GuideOverlay()
        guides = overlay
        overlay.show(lines, widget: content,
                     label: "x \(Int(offset.x))  y \(Int(offset.y))" + (snapping ? "   ⌘ to move freely" : ""),
                     on: visible)
    }

    private func hideGuides() {
        guides?.close()
        guides = nil
    }

    /// The part of a window the widget is seen in, without the room for shadows.
    private func contentFrame(windowFrame window: CGRect, margins: Insets) -> CGRect {
        CGRect(x: window.minX + margins.leading, y: window.minY + margins.bottom,
               width: window.width - margins.leading - margins.trailing,
               height: window.height - margins.top - margins.bottom)
    }

    /// Turns where the window was dropped into an offset from the widget's anchor, keeping it on its display.
    private func dragEnded(_ id: String) {
        hideGuides()
        guard let entry = entries[id], let visible = visibleFrame(for: entry.display) else { return }
        var content = contentFrame(windowFrame: entry.panel.frame, margins: entry.margins)
        content.origin.x = max(visible.minX, min(content.minX, visible.maxX - content.width))
        content.origin.y = max(visible.minY, min(content.minY, visible.maxY - content.height))
        let offset = Placement.offset(of: content, anchor: entry.anchor, in: visible)
        if offset != entry.offset, onMove?(id, offset) == true {
            entries[id]?.offset = offset
        }
        position(id)
    }

    private func visibleFrame(for display: DisplaySelector) -> CGRect? {
        let infos = NSScreen.screens  // first = the main display (menu bar)
            .map { DisplayInfo(name: $0.localizedName, visibleFrame: $0.visibleFrame) }
        return DisplayResolver.resolve(display, in: infos).map { infos[$0.index].visibleFrame }
    }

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
        // A widget being dragged is where the user holds it.
        guard let entry = entries[id], !entry.isDragging(), let visible = visibleFrame(for: entry.display) else { return }
        let fitting = entry.view.fittingSize
        let margins = entry.margins
        let size = CGSize(width: max(0, fitting.width - margins.leading - margins.trailing),
                          height: max(0, fitting.height - margins.top - margins.bottom))
        // The widget is placed by its visible content; the window is a little bigger, so shadows are not cut off.
        let frame = Placement.frame(anchor: entry.anchor, offset: entry.offset, size: size,
                                    in: visible)
        let windowFrame = Placement.windowFrame(contentFrame: frame, margins: margins)
        if entry.panel.frame != windowFrame { entry.panel.setFrame(windowFrame, display: true) }

        let warning = Placement.offScreenWarning(name: id, anchor: entry.anchor, offset: entry.offset,
                                                 frame: frame, in: visible)
        if lastWarnings[id] != warning {
            lastWarnings[id] = warning
            onPlacementWarning?(id, warning)
        }
    }
}
