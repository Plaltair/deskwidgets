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
    /// Called while an edge or corner is dragged, with how far the mouse went (`y` down).
    var onResize: ((_ handle: Resizing.Handle, _ drag: CGSize) -> Void)?
    var onResizeEnd: (() -> Void)?
    /// Called when an edge or corner is double-clicked, to give its sides back to the content.
    var onResetSize: ((_ handle: Resizing.Handle) -> Void)?
    var onEdit: (() -> Void)?
    var onRemove: (() -> Void)?
    private(set) var isResizing = false
    /// Drawn above this view by ``WidgetContainerView``: a hosting view cannot have subviews of its own.
    let controls = ArrangeControls()
    private var resizeStart: (mouse: NSPoint, handle: Resizing.Handle)?
    private var resizeCursor = NSCursor.arrow
    private var pressedButton: ArrangeControls.Control?
    /// While arranging, the mouse moves the widget instead of pressing its buttons.
    var isArranging = false {
        didSet {
            wantsLayer = true
            // The tint also makes see-through parts of the widget catch the mouse.
            layer?.backgroundColor = isArranging ? NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor : nil
            layer?.cornerRadius = isArranging ? 8 : 0
            controls.isHidden = !isArranging
            if !isArranging {
                controls.pointer = nil
                controls.dragged = nil
            }
        }
    }
    private var dragStart: (mouse: NSPoint, window: NSPoint)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isArranging else { return super.hitTest(point) }
        return frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard isArranging, let window else { return super.mouseDown(with: event) }
        let point = controls.convert(event.locationInWindow, from: nil)
        switch controls.control(at: point) {
        case .edit, .remove:
            pressedButton = controls.control(at: point)
            return
        case .resize(let handle):
            if event.clickCount == 2 {
                onResetSize?(handle)
            } else {
                resizeStart = (NSEvent.mouseLocation, handle)
                resizeCursor = controls.cursor(at: point)
                controls.dragged = handle
            }
            return
        case nil:
            break
        }
        dragStart = (NSEvent.mouseLocation, window.frame.origin)
    }

    override func mouseDragged(with event: NSEvent) {
        if isArranging, let start = resizeStart {
            let mouse = NSEvent.mouseLocation
            isResizing = true
            resizeCursor.set()
            onResize?(start.handle, CGSize(width: mouse.x - start.mouse.x, height: start.mouse.y - mouse.y))
            return
        }
        guard isArranging, let start = dragStart else { return super.mouseDragged(with: event) }
        let mouse = NSEvent.mouseLocation
        isDragging = true
        NSCursor.closedHand.set()
        controls.pointer = nil
        onDrag?(NSPoint(x: start.window.x + mouse.x - start.mouse.x, y: start.window.y + mouse.y - start.mouse.y),
                !event.modifierFlags.contains(.command))
    }

    override func mouseUp(with event: NSEvent) {
        guard isArranging else { return super.mouseUp(with: event) }
        controls.dragged = nil
        controls.pointer = controls.convert(event.locationInWindow, from: nil)
        if let button = pressedButton {
            pressedButton = nil
            // Moving away before letting go changes one's mind.
            guard controls.control(at: controls.convert(event.locationInWindow, from: nil)) == button else { return }
            if button == .edit { onEdit?() } else { onRemove?() }
            return
        }
        resizeStart = nil
        if isResizing {
            isResizing = false
            onResizeEnd?()
            return
        }
        dragStart = nil
        guard isDragging else { return }
        isDragging = false
        NSCursor.openHand.set()
        onDragEnd?()
    }

    /// The panel never becomes the key window, so the first click must act on the button directly.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onSizeChange?()
    }

    private var lastFitting = CGSize.zero

    /// SwiftUI does not always invalidate the intrinsic size when the content grows (for instance when new
    /// data adds a line), which left the window the old size, with its blur cut and its corners wrong.
    /// Layout always runs, so the size is compared there too.
    override func layout() {
        super.layout()
        let fitting = fittingSize
        if fitting != lastFitting {
            lastFitting = fitting
            onSizeChange?()
        }
    }
}

/// A widget's view with the arranging controls above it.
final class WidgetContainerView: NSView {
    private let content: NSView
    private let controls: ArrangeControls
    /// Transparent room the content has around the widget, for shadows.
    private let margins: Insets
    /// While arranging, the window is bigger so the controls can stick out of the widget.
    var isArranging = false {
        didSet {
            controls.isHidden = !isArranging
            needsLayout = true
        }
    }

    init(content: NSView, controls: ArrangeControls, margins: Insets) {
        self.content = content
        self.controls = controls
        self.margins = margins
        super.init(frame: CGRect(origin: .zero, size: content.fittingSize))
        controls.isHidden = true
        addSubview(content)
        addSubview(controls)
        trackPointer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var fittingSize: NSSize { content.fittingSize }

    override func layout() {
        super.layout()
        let room = isArranging ? ArrangeControls.room : .zero
        // The window can briefly be smaller than the room (`insetBy` would then give an infinite rectangle).
        let inner = CGSize(width: max(0, bounds.width - 2 * room.width), height: max(0, bounds.height - 2 * room.height))
        content.frame = CGRect(origin: CGPoint(x: room.width, y: room.height), size: inner)
        controls.frame = bounds
        controls.widget = CGRect(x: room.width + margins.leading, y: room.height + margins.top,
                                 width: max(0, inner.width - margins.leading - margins.trailing),
                                 height: max(0, inner.height - margins.top - margins.bottom))
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    // MARK: Pointer

    private func trackPointer() {
        // `activeAlways`: a widget's window is hardly ever the active one. `inVisibleRect` follows the size.
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { updatePointer(event) }
    override func mouseMoved(with event: NSEvent) { updatePointer(event) }

    override func mouseExited(with event: NSEvent) {
        // While a button is down the pointer keeps showing what is being dragged.
        guard isArranging, NSEvent.pressedMouseButtons == 0 else { return }
        controls.pointer = nil
        NSCursor.arrow.set()
    }

    private func updatePointer(_ event: NSEvent) {
        guard isArranging, NSEvent.pressedMouseButtons == 0 else { return }
        // macOS only lets the key window change the pointer.
        if window?.isKeyWindow == false { window?.makeKey() }
        let point = controls.convert(event.locationInWindow, from: nil)
        controls.pointer = point
        controls.cursor(at: point).set()
    }

    /// The parts of the controls outside the widget belong to it too.
    override func hitTest(_ point: NSPoint) -> NSView? {
        if isArranging, controls.control(at: controls.convert(point, from: superview)) != nil { return content }
        return super.hitTest(point)
    }
}

/// Owns the desktop panels. Keeps each one anchored on the right display when the widget's size
/// changes and when displays are connected, disconnected or rearranged.
@MainActor
public final class DesktopWindowManager {
    /// What it takes to change a widget's size while it is on screen.
    private struct Resizer {
        /// The sides as the file has them; `nil` fits the content.
        var width: Double?
        var height: Double?
        /// Draws the widget with other sides.
        let redraw: (Double?, Double?) -> Void
        /// The size the content needs.
        let contentSize: () -> CGSize
    }

    private struct Entry {
        var resizer: Resizer?
        let panel: DesktopPanel
        let view: NSView
        var anchor: WidgetAnchor
        var offset: CGPoint
        let display: DisplaySelector
        /// Transparent room around the content, for shadows. `offset` is measured from the content, not from this.
        let margins: Insets
        let clickThrough: Bool
        /// Puts the view in or out of arranging mode.
        let setArranging: (Bool) -> Void
        let isDragging: () -> Bool
        let setButtonsOnLeft: (Bool) -> Void
    }

    private var entries: [String: Entry] = [:]
    /// The widget being resized.
    private var resizing: Resize?

    private struct Resize {
        let id: String
        /// Where it was when the drag began, and the size its content needs.
        let start: CGRect
        let content: CGSize
        /// What it is now.
        var width: Double?
        var height: Double?
        var offset: CGPoint
    }
    private var pendingRepositions = Set<String>()
    private var observer: NSObjectProtocol?
    /// Called with a message when any part of a widget is off its display, and with `nil` when it is back.
    public var onPlacementWarning: ((_ id: String, _ message: String?) -> Void)?
    private var lastWarnings: [String: String] = [:]
    /// The alignment lines shown while a widget is dragged.
    private var guides: GuideOverlay?
    /// Called when the user drags a widget, with its new offset. Return `false` if it could not be kept,
    /// and the widget goes back where it was.
    public var onMove: ((_ id: String, _ anchor: WidgetAnchor, _ offset: CGPoint) -> Bool)?
    /// Called when the user resizes a widget, with its new sides (`nil` fits the content) and the offset
    /// that keeps the opposite edge where it was. Return `false` if it could not be kept, and the widget
    /// goes back to how it was.
    public var onResize: ((_ id: String, _ width: Double?, _ height: Double?, _ offset: CGPoint) -> Bool)?
    /// Called when the user presses a widget's edit button. Arranging is over by then.
    public var onEdit: ((_ id: String) -> Void)?
    /// Called when the user takes a widget off the desktop: its ✕, or dragging it into the shelf.
    public var onRemove: ((_ id: String) -> Void)?
    /// Called when the user asks to delete a widget for good, from the shelf.
    public var onDelete: ((_ id: String) -> Void)?
    /// Called when the user asks to share a widget, from the shelf. Arranging is over by then.
    public var onExport: ((_ id: String) -> Void)?
    /// Called when the user asks for a new widget, from the shelf. Arranging is over by then.
    public var onNew: (() -> Void)?
    /// Called when the user puts a widget on the desktop. It must show it before returning.
    var onAdd: ((_ id: String) -> Void)?
    /// Called to add a ready-made widget. It must show it before returning its name, or return `nil`.
    var onAddTemplate: ((_ template: WidgetTemplate) -> String?)?
    /// Called when a ready-made widget just added is dragged back into the shelf: it was not wanted.
    var onDiscard: ((_ id: String) -> Void)?
    var onArrangingChange: ((Bool) -> Void)?
    /// The widgets listed in the shelf.
    let shelfModel = ShelfModel()
    /// A widget being dragged out of the shelf.
    /// `id` is the widget's name, or the card's id while a ready-made one is still to be added.
    private var shelfDrag: (id: String, template: WidgetTemplate?, isNew: Bool, hasLeft: Bool, monitor: Any?)?
    /// What follows the pointer until the dragged widget is out of the shelf.
    private var ghost: DragGhost?
    /// Called when the user asks to stop arranging, from the bar or the keyboard. Without it,
    /// ``isArranging`` is simply set to `false`.
    public var onDoneArranging: (() -> Void)?
    private var shelf: WidgetShelf?
    private let reveal = DesktopReveal()
    private var outside: OutsideWatcher?
    /// Arranging is ending because the user turned to something else.
    private var isLeaving = false
    /// While `true`, widgets can be dragged around, and they float above other windows so they can be reached.
    /// The windows of other apps move aside meanwhile. Clicking the desktop or another app ends it,
    /// as ``onDoneArranging`` does.
    public var isArranging = false {
        didSet {
            if isArranging != oldValue {
                outside?.stop()
                outside = nil
                if isArranging {
                    reveal.show()
                    outside = OutsideWatcher { [weak self] in self?.leave() }
                } else {
                    reveal.restore(afterSystem: isLeaving)
                }
            }
            hideGuides()
            cancelShelfDrag()
            for (id, entry) in entries {
                applyArranging(to: entry)
                // The window grows or shrinks around the widget.
                position(id)
            }
            placeButtons()
            shelf?.close()
            shelf = nil
            if isArranging {
                shelfModel.search = ""
                shelfModel.isDropTarget = false
                let new = WidgetShelf(model: shelfModel)
                shelf = new
                new.show()
            }
            onArrangingChange?(isArranging)
        }
    }

    public init() {
        shelfModel.onDone = { [weak self] in self?.finishArranging() }
        shelfModel.onDrag = { [weak self] in self?.beginShelfDrag($0) }
        shelfModel.onToggle = { [weak self] item in
            if let template = item.template {
                _ = self?.onAddTemplate?(template)
            } else if item.isOnDesktop {
                self?.onRemove?(item.name)
            } else {
                self?.onAdd?(item.name)
            }
        }
        shelfModel.onEdit = { [weak self] id in self?.finishArranging { self?.onEdit?(id) } }
        shelfModel.onExport = { [weak self] id in self?.finishArranging { self?.onExport?(id) } }
        shelfModel.onNew = { [weak self] in self?.finishArranging { self?.onNew?() } }
        // After the menu is closed.
        shelfModel.onDelete = { [weak self] id in DispatchQueue.main.async { self?.onDelete?(id) } }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.repositionAll()
            }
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
        // The window's size is decided here, not by the hosting view.
        host.sizingOptions = [.intrinsicContentSize]
        let container = WidgetContainerView(content: host, controls: host.controls, margins: margins)
        let panel = DesktopPanel(contentView: container, clickThrough: clickThrough, appearance: appearance)
        let entry = Entry(resizer: nil, panel: panel, view: host, anchor: anchor, offset: offset, display: display,
                          margins: margins, clickThrough: clickThrough,
                          setArranging: { [weak host, weak container] in
                              host?.isArranging = $0
                              container?.isArranging = $0
                          },
                          isDragging: { [weak host] in host.map { $0.isDragging || $0.isResizing } ?? false },
                          setButtonsOnLeft: { [weak host] in host?.controls.buttonsOnLeft = $0 })
        entries[id] = entry
        host.onSizeChange = { [weak self] in self?.sizeChanged(id) }
        host.onDragEnd = { [weak self] in self?.dragEnded(id) }
        host.onDrag = { [weak self] in self?.dragged(id, to: $0, snapping: $1) }
        host.onResize = { [weak self] in self?.resized(id, $0, by: $1) }
        host.onResizeEnd = { [weak self] in self?.resizeEnded(id) }
        host.onResetSize = { [weak self] in self?.resetSize(id, $0) }
        // After the click is over: the answer may close this view.
        host.onRemove = { [weak self] in DispatchQueue.main.async { self?.onRemove?(id) } }
        host.controls.canRemove = true
        if isArranging { applyArranging(to: entry) }
        position(id)
        panel.orderFrontRegardless()
    }

    /// Shows a parsed widget at the position and display it asks for.
    public func show(id: String, definition: WidgetDefinition, store: WidgetStateStore? = nil,
                     theme: WidgetTheme = WidgetTheme(), widgetFile: URL? = nil,
                     performAction: ((ButtonInvocation) -> Void)? = nil) {
        let store = store ?? WidgetStateStore()
        func view(_ definition: WidgetDefinition) -> WidgetView {
            WidgetView(definition: definition, store: store, theme: theme, widgetFile: widgetFile,
                       performAction: performAction)
        }
        func sized(_ width: Double?, _ height: Double?) -> WidgetDefinition {
            var changed = definition
            changed.layout.style.width = width
            changed.layout.style.height = height
            return changed
        }
        show(id: id, anchor: definition.position,
             offset: CGPoint(x: definition.offset.x, y: definition.offset.y),
             display: definition.display, clickThrough: definition.clickThrough,
             appearance: theme.appearance, margins: definition.layout.shadowMargins) {
            view(definition)
        }
        guard let entry = entries[id], let host = entry.view as? FittingHostingView<WidgetView> else { return }
        // Typing needs the keyboard, which a desktop panel otherwise never takes.
        entry.panel.wantsKeyboard = !definition.layout.fields.isEmpty || !definition.layout.consoles.isEmpty
        let margins = entry.margins
        entries[id]?.resizer = Resizer(
            width: definition.layout.style.width, height: definition.layout.style.height,
            redraw: { [weak host] in host?.rootView = view(sized($0, $1)) },
            contentSize: {
                let size = NSHostingView(rootView: view(sized(nil, nil))).fittingSize
                return CGSize(width: size.width - margins.leading - margins.trailing,
                              height: size.height - margins.top - margins.bottom)
            })
        host.controls.canResize = true
        host.controls.canEdit = true
        // Arranging ends first, so the other windows are back when the editor opens.
        host.onEdit = { [weak self] in self?.finishArranging { self?.onEdit?(id) } }
    }

    public func hide(id: String) {
        pendingRepositions.remove(id)
        if entries[id]?.isDragging() == true { hideGuides() }
        if resizing?.id == id { resizing = nil }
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
        entry.panel.allowsKey = isArranging
        entry.panel.onDoneKey = isArranging ? { [weak self] in self?.finishArranging() } : nil
        if !isArranging, entry.panel.isKeyWindow {
            // Gives the keyboard back.
            entry.panel.orderOut(nil)
            entry.panel.orderFrontRegardless()
            NSCursor.arrow.set()
        }
    }

    private func leave() {
        guard isArranging else { return }
        isLeaving = true
        if let done = onDoneArranging { done() } else { isArranging = false }
        isLeaving = false
    }

    private func finishArranging(then: (@MainActor () -> Void)? = nil) {
        // After the click or key press is over: finishing closes the window it happened in.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isArranging else { return }
            if let done = self.onDoneArranging { done() } else { self.isArranging = false }
            then?()
        }
    }

    // MARK: Shelf

    /// A widget being dragged is above the shelf, so it can be seen going in.
    private static let draggedLevel = NSWindow.Level(rawValue: WidgetShelf.level.rawValue + 1)

    private func isOverShelf(_ point: CGPoint) -> Bool { shelf?.frame.contains(point) == true }

    /// Follows the mouse from the moment a card is dragged until it is let go.
    private func beginShelfDrag(_ item: ShelfItem) {
        guard shelfDrag == nil else { return }
        // Watching the events, because the card can disappear from the list while it is dragged.
        let monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated {
                if event.type == .leftMouseUp {
                    self?.endShelfDrag(at: NSEvent.mouseLocation)
                } else {
                    self?.moveShelfDrag(to: NSEvent.mouseLocation, snapping: !event.modifierFlags.contains(.command))
                }
            }
            return event
        }
        shelfDrag = (item.id, item.template, false, false, monitor)
        ghost = DragGhost(item: item, level: Self.draggedLevel)
        ghost?.move(to: NSEvent.mouseLocation)
    }

    private func moveShelfDrag(to mouse: CGPoint, snapping: Bool) {
        guard var drag = shelfDrag else { return }
        // Once out of the shelf, the widget itself follows the mouse.
        if !isOverShelf(mouse) {
            drag.hasLeft = true
            if let template = drag.template, !drag.isNew {
                // It could not be added: the drag ends here, so it is not tried again at every move.
                guard let name = onAddTemplate?(template) else { return cancelShelfDrag() }
                drag.id = name
                drag.isNew = true
            }
            shelfDrag = drag
            if entries[drag.id] == nil { onAdd?(drag.id) }
        }
        guard drag.hasLeft, let entry = entries[drag.id] else {
            ghost?.move(to: mouse)
            return
        }
        closeGhost()
        let size = entry.panel.frame.size
        dragged(drag.id, to: NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2),
                snapping: snapping, mouse: mouse)
    }

    private func endShelfDrag(at mouse: CGPoint) {
        guard let drag = shelfDrag else { return }
        cancelShelfDrag()
        guard drag.hasLeft, entries[drag.id] != nil else { return }
        if drag.isNew, isOverShelf(mouse) {
            hideGuides()
            shelfModel.isDropTarget = false
            onDiscard?(drag.id)
        } else {
            dragEnded(drag.id, mouse: mouse)
        }
    }

    private func closeGhost() {
        ghost?.close()
        ghost = nil
    }

    private func cancelShelfDrag() {
        closeGhost()
        if let monitor = shelfDrag?.monitor { NSEvent.removeMonitor(monitor) }
        shelfDrag = nil
    }

    /// The transparent room between a widget and the edges of its window.
    private func windowMargins(_ entry: Entry) -> Insets {
        let room = isArranging ? ArrangeControls.room : .zero
        let shadow = entry.margins
        return Insets(top: shadow.top + room.height, leading: shadow.leading + room.width,
                      bottom: shadow.bottom + room.height, trailing: shadow.trailing + room.width)
    }

    /// Puts each widget's buttons on the side where they can be reached.
    private func placeButtons() {
        guard isArranging else { return }
        let frames = entries.mapValues { contentFrame(windowFrame: $0.panel.frame, margins: windowMargins($0)) }
        for (id, entry) in entries {
            guard let frame = frames[id], let visible = visibleFrame(for: entry.display) else { continue }
            entry.setButtonsOnLeft(ButtonSide.isLeft(of: frame, others: frames.filter { $0.key != id }.map(\.value),
                                                     reach: ArrangeControls.buttonReach, in: visible))
        }
    }

    private func dragged(_ id: String, to origin: NSPoint, snapping: Bool, mouse: CGPoint = NSEvent.mouseLocation) {
        guard let entry = entries[id], let visible = visibleFrame(for: entry.display) else { return }
        entry.panel.level = Self.draggedLevel
        let overShelf = isOverShelf(mouse)
        shelfModel.isDropTarget = overShelf
        var content = contentFrame(windowFrame: CGRect(origin: origin, size: entry.panel.frame.size),
                                   margins: windowMargins(entry))
        var lines: [Snapping.Guide] = []
        if snapping && !overShelf {
            let others = entries
                .filter { $0.key != id && visibleFrame(for: $0.value.display) == visible }
                .map { contentFrame(windowFrame: $0.value.panel.frame, margins: windowMargins($0.value)) }
            (content, lines) = Snapping.snap(content, in: visible, others: others)
        }
        entry.panel.setFrameOrigin(Placement.windowFrame(contentFrame: content, margins: windowMargins(entry)).origin)
        placeButtons()

        guard !overShelf else { return hideGuides() }
        let offset = Placement.offset(of: content, anchor: Placement.nearestAnchor(of: content, in: visible), in: visible)
        let overlay = guides ?? GuideOverlay()
        guides = overlay
        overlay.show(lines, widget: content,
                     label: L("x %lld  y %lld", Int(offset.x), Int(offset.y)) + (snapping ? L("   ⌘ to move freely") : ""),
                     on: visible)
    }

    private func resized(_ id: String, _ handle: Resizing.Handle, by drag: CGSize) {
        guard let entry = entries[id], let resizer = entry.resizer,
              let visible = visibleFrame(for: entry.display) else { return }
        if resizing?.id != id {
            resizing = Resize(id: id, start: contentFrame(windowFrame: entry.panel.frame, margins: windowMargins(entry)),
                              content: resizer.contentSize(), width: resizer.width, height: resizer.height,
                              offset: entry.offset)
        }
        guard var current = resizing else { return }
        let growth = Resizing.growth(handle, drag: drag)
        current.width = Resizing.side(fixed: resizer.width, start: current.start.width, growth: growth.width,
                                      content: current.content.width, limit: visible.width)
        current.height = Resizing.side(fixed: resizer.height, start: current.start.height, growth: growth.height,
                                       content: current.content.height, limit: visible.height)
        resizer.redraw(current.width, current.height)

        let content = frame(of: current, handle: handle)
        current.offset = offset(of: content, resizedBy: handle, entry: entry, in: visible)
        resizing = current
        entry.panel.setFrame(Placement.windowFrame(contentFrame: content, margins: windowMargins(entry)), display: true)

        func name(_ side: Double?) -> String { side.map { "\(Int($0))" } ?? L("Auto") }
        let overlay = guides ?? GuideOverlay()
        guides = overlay
        overlay.show([], widget: content, label: "\(name(current.width)) × \(name(current.height))", on: visible)
    }

    /// Where a widget being resized goes: the side opposite the one pulled stays put.
    private func frame(of resize: Resize, handle: Resizing.Handle) -> CGRect {
        let size = CGSize(width: resize.width.map { CGFloat($0) } ?? resize.content.width,
                          height: resize.height.map { CGFloat($0) } ?? resize.content.height)
        return Resizing.frame(resize.start, resizedTo: size, by: handle)
    }

    /// The offset that puts a resized widget at `content`.
    private func offset(of content: CGRect, resizedBy handle: Resizing.Handle, entry: Entry, in visible: CGRect) -> CGPoint {
        let exact = Placement.offset(of: content, anchor: entry.anchor, in: visible)
        // A direction that was not resized keeps its offset, without rounding it by a point.
        return CGPoint(x: handle.horizontal == nil ? entry.offset.x : exact.x.rounded(),
                       y: handle.vertical == nil ? entry.offset.y : exact.y.rounded())
    }

    private func resizeEnded(_ id: String) {
        hideGuides()
        guard let current = resizing, current.id == id else { return }
        resizing = nil
        setSize(of: id, width: current.width, height: current.height, offset: current.offset)
    }

    private func resetSize(_ id: String, _ handle: Resizing.Handle) {
        guard let entry = entries[id], let resizer = entry.resizer,
              let visible = visibleFrame(for: entry.display) else { return }
        let reset = Resize(id: id, start: contentFrame(windowFrame: entry.panel.frame, margins: windowMargins(entry)),
                           content: resizer.contentSize(),
                           width: handle.horizontal == nil ? resizer.width : nil,
                           height: handle.vertical == nil ? resizer.height : nil,
                           offset: entry.offset)
        // A side left as it was keeps its length on screen.
        var shown = reset
        if handle.horizontal == nil { shown.width = Double(reset.start.width) }
        if handle.vertical == nil { shown.height = Double(reset.start.height) }
        let content = frame(of: shown, handle: handle)
        setSize(of: id, width: reset.width, height: reset.height,
                offset: offset(of: content, resizedBy: handle, entry: entry, in: visible))
    }

    private func setSize(of id: String, width: Double?, height: Double?, offset: CGPoint) {
        guard let entry = entries[id], let resizer = entry.resizer else { return }
        let changed = (width, height) != (resizer.width, resizer.height)
        if changed, onResize?(id, width, height, offset) == true {
            entries[id]?.resizer?.width = width
            entries[id]?.resizer?.height = height
            entries[id]?.offset = offset
            resizer.redraw(width, height)
        } else {
            resizer.redraw(resizer.width, resizer.height)
        }
        // Once the view has been laid out again.
        sizeChanged(id)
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
    private func dragEnded(_ id: String, mouse: CGPoint = NSEvent.mouseLocation) {
        hideGuides()
        shelfModel.isDropTarget = false
        guard let entry = entries[id], let visible = visibleFrame(for: entry.display) else { return }
        entry.panel.level = isArranging ? .floating : DesktopPanel.desktopLevel
        if isOverShelf(mouse) {
            // Taken off, and it keeps the place it had.
            position(id)
            DispatchQueue.main.async { [weak self] in self?.onRemove?(id) }
            return
        }
        var content = contentFrame(windowFrame: entry.panel.frame, margins: windowMargins(entry))
        content.origin.x = max(visible.minX, min(content.minX, visible.maxX - content.width))
        content.origin.y = max(visible.minY, min(content.minY, visible.maxY - content.height))
        // Anchored to the part of the screen it was dropped in, so it does not keep a long offset from far away.
        let anchor = Placement.nearestAnchor(of: content, in: visible)
        let offset = Placement.offset(of: content, anchor: anchor, in: visible)
        if (offset != entry.offset || anchor != entry.anchor), onMove?(id, anchor, offset) == true {
            entries[id]?.anchor = anchor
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
        guard let entry = entries[id], !entry.isDragging(), shelfDrag?.id != id || shelfDrag?.hasLeft == false,
              let visible = visibleFrame(for: entry.display) else { return }
        let fitting = entry.view.fittingSize
        let margins = entry.margins
        let size = CGSize(width: max(0, fitting.width - margins.leading - margins.trailing),
                          height: max(0, fitting.height - margins.top - margins.bottom))
        // The widget is placed by its visible content; the window is a little bigger, so shadows are not cut off
        // (and, while arranging, so the controls can stick out).
        let frame = Placement.frame(anchor: entry.anchor, offset: entry.offset, size: size,
                                    in: visible)
        let windowFrame = Placement.windowFrame(contentFrame: frame, margins: windowMargins(entry))
        if entry.panel.frame != windowFrame { entry.panel.setFrame(windowFrame, display: true) }
        placeButtons()

        let warning = Placement.offScreenWarning(name: id, anchor: entry.anchor, offset: entry.offset,
                                                 frame: frame, in: visible)
        if lastWarnings[id] != warning {
            lastWarnings[id] = warning
            onPlacementWarning?(id, warning)
        }
    }
}
