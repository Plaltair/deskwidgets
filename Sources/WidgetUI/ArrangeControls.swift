import AppKit
import WidgetCore

/// The outline, resize handles and buttons drawn around a widget while widgets are being arranged.
/// It only draws: the widget's view handles the mouse, asking this where things are.
///
/// A widget can be resized by pulling any edge or corner. Its square appears when the pointer comes near.
/// The buttons to edit it and to take it off the desktop sit beside it.
final class ArrangeControls: NSView {
    enum Control: Equatable {
        case edit
        case remove
        case resize(Resizing.Handle)
    }

    /// Transparent room needed around a widget, for the controls that stick out of it: beside it for the
    /// buttons, above and below for the handles and for buttons taller than the widget.
    static let room = CGSize(width: 40, height: 18)
    /// How far from the widget the buttons stick out.
    static let buttonReach = buttonGap + buttonDiameter

    private static let buttonDiameter: CGFloat = 22
    private static let buttonGap: CGFloat = 12
    private static let buttonSpacing: CGFloat = 8

    private let squares = Resizing.Handle.all.map { (handle: $0, view: HandleSquare()) }

    /// Where the widget is, in this view's coordinates.
    var widget = CGRect.zero { didSet { placeSquares(); needsDisplay = true } }
    var canResize = false { didSet { showSquares() } }
    var canEdit = false { didSet { needsDisplay = true } }
    var canRemove = false { didSet { needsDisplay = true } }
    var buttonsOnLeft = false { didSet { if buttonsOnLeft != oldValue { needsDisplay = true } } }
    /// Where the pointer is, in this view's coordinates; `nil` when it is elsewhere.
    var pointer: CGPoint? { didSet { showSquares() } }
    /// The handle being dragged, the only one shown meanwhile.
    var dragged: Resizing.Handle? { didSet { showSquares() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for square in squares {
            square.view.alphaValue = 0
            addSubview(square.view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    /// Clicks go through to the widget below.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The handles whose squares are showing.
    var shownHandles: [Resizing.Handle] {
        if let dragged { return [dragged] }
        guard canResize, let pointer else { return [] }
        return Resizing.handles(near: pointer, widget: widget)
    }

    private func placeSquares() {
        for square in squares {
            let center = Resizing.position(of: square.handle, in: widget)
            square.view.frame.origin = CGPoint(x: center.x - HandleSquare.side / 2, y: center.y - HandleSquare.side / 2)
        }
    }

    private func showSquares() {
        let shown = shownHandles
        for square in squares {
            let alpha: CGFloat = shown.contains(square.handle) ? 1 : 0
            guard square.view.target != alpha else { continue }
            square.view.target = alpha
            NSAnimationContext.runAnimationGroup { context in
                context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.12
                square.view.animator().alphaValue = alpha
            }
        }
    }

    /// The buttons that are there and where their middles are: beside the widget, from its top down,
    /// or centered on it when it is shorter than they are.
    private var buttons: [(control: Control, center: CGPoint)] {
        let controls = (canRemove ? [Control.remove] : []) + (canEdit ? [.edit] : [])
        let height = CGFloat(controls.count) * (Self.buttonDiameter + Self.buttonSpacing) - Self.buttonSpacing
        let top = widget.height >= height ? widget.minY : widget.midY - height / 2
        let out = Self.buttonGap + Self.buttonDiameter / 2
        let x = buttonsOnLeft ? widget.minX - out : widget.maxX + out
        return controls.enumerated().map { index, control in
            let step = CGFloat(index) * (Self.buttonDiameter + Self.buttonSpacing)
            return (control, CGPoint(x: x, y: top + Self.buttonDiameter / 2 + step))
        }
    }

    /// - Parameter point: In this view's coordinates.
    func control(at point: CGPoint) -> Control? {
        let button = buttons.first {
            hypot(point.x - $0.center.x, point.y - $0.center.y) <= Self.buttonDiameter / 2 + 1
        }
        if let button { return button.control }
        return canResize ? Resizing.grab(at: point, widget: widget).map(Control.resize) : nil
    }

    /// The pointer that says what dragging or clicking at `point` would do.
    func cursor(at point: CGPoint) -> NSCursor {
        switch control(at: point) {
        case .edit, .remove: return .pointingHand
        case .resize(let handle): return .resize(handle)
        case nil: return widget.contains(point) ? .openHand : .arrow
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: widget.insetBy(dx: 0.75, dy: 0.75), xRadius: 4, yRadius: 4)
        NSColor.controlAccentColor.setStroke()
        outline.lineWidth = 1.5
        outline.stroke()
        for button in buttons {
            if button.control == .edit {
                draw("pencil", on: .controlAccentColor, at: button.center)
            } else {
                draw("xmark", on: .systemRed, at: button.center)
            }
        }
    }

    private func draw(_ symbol: String, on color: NSColor, at center: CGPoint) {
        let frame = CGRect(x: center.x - Self.buttonDiameter / 2, y: center.y - Self.buttonDiameter / 2,
                           width: Self.buttonDiameter, height: Self.buttonDiameter)
        let circle = NSBezierPath(ovalIn: frame.insetBy(dx: 0.75, dy: 0.75))
        color.setFill()
        circle.fill()
        NSColor.white.setStroke()
        circle.lineWidth = 1.5
        circle.stroke()
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        image.draw(in: CGRect(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2,
                              width: image.size.width, height: image.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

extension NSCursor {
    /// The pointer for pulling an edge or a corner of a widget.
    static func resize(_ handle: Resizing.Handle) -> NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition
            switch (handle.horizontal, handle.vertical) {
            case (.left, .top): position = .topLeft
            case (.right, .top): position = .topRight
            case (.left, .bottom): position = .bottomLeft
            case (.right, .bottom): position = .bottomRight
            case (.left, nil): position = .left
            case (.right, nil): position = .right
            case (nil, .top): position = .top
            default: position = .bottom
            }
            return .frameResize(position: position, directions: .all)
        }
        // macOS 14 has no diagonal resize pointer.
        if handle.horizontal != nil && handle.vertical != nil { return .crosshair }
        return handle.horizontal != nil ? .resizeLeftRight : .resizeUpDown
    }
}

/// The classic white square of a resize handle.
private final class HandleSquare: NSView {
    static let side: CGFloat = 9
    /// The opacity it has or is fading to.
    var target: CGFloat = 0

    init() { super.init(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side)) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let square = NSBezierPath(rect: bounds.insetBy(dx: 0.75, dy: 0.75))
        NSColor.white.setFill()
        square.fill()
        NSColor.controlAccentColor.setStroke()
        square.lineWidth = 1.5
        square.stroke()
    }
}
