import AppKit
import SwiftUI
import WidgetCore

/// Lets the preview be resized by pulling any edge or corner, like widgets on the desktop.
struct PreviewResizer: View {
    @ObservedObject var model: WidgetEditorModel
    /// The size the content needs, without any fixed side.
    let contentSize: () -> CGSize

    /// Transparent room around the preview, so an edge can be grabbed from outside too.
    static let room: CGFloat = 12

    private struct Drag {
        let handle: Resizing.Handle
        /// The widget's size and fixed sides when the drag began.
        let start: CGSize
        let content: CGSize
        let width: Double?
        let height: Double?
    }

    @State private var pointer: CGPoint?
    @State private var drag: Drag?
    /// A drag that did not start on an edge is ignored to its end.
    @State private var isIgnoringDrag = false

    var body: some View {
        GeometryReader { proxy in
            let widget = widgetFrame(in: proxy.size)
            let shown = shown(widget)
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle())
                if pointer != nil || drag != nil {
                    Rectangle()
                        .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1)
                        .frame(width: widget.width, height: widget.height)
                        .offset(x: widget.minX, y: widget.minY)
                }
                ForEach(Resizing.Handle.all.indices, id: \.self) { index in
                    let handle = Resizing.Handle.all[index]
                    Rectangle()
                        .fill(.white)
                        .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1.5))
                        .frame(width: 9, height: 9)
                        .position(Resizing.position(of: handle, in: widget))
                        .opacity(shown.contains(handle) ? 1 : 0)
                        .animation(.easeOut(duration: 0.12), value: shown.contains(handle))
                }
                if drag != nil { label.position(x: widget.midX, y: widget.maxY + 22) }
            }
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    pointer = point
                    if drag == nil { cursor(for: Resizing.grab(at: point, widget: widget)) }
                case .ended:
                    pointer = nil
                    if drag == nil { NSCursor.arrow.set() }
                }
            }
            .gesture(
                // Global, because the preview stays centered, so it moves as it grows.
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let origin = proxy.frame(in: .global).origin
                        let start = CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
                        dragged(value.translation, from: start, widget: widget)
                    }
                    .onEnded { _ in
                        if drag != nil { model.endResize() }
                        drag = nil
                        isIgnoringDrag = false
                    }
            )
            .simultaneousGesture(
                SpatialTapGesture(count: 2).onEnded { tap in
                    guard let handle = Resizing.grab(at: tap.location, widget: widget) else { return }
                    // Back to fitting the content.
                    if handle.horizontal != nil { model[size: \.width] = nil }
                    if handle.vertical != nil { model[size: \.height] = nil }
                }
            )
        }
        .accessibilityHidden(true)  // The same can be done under Dimensions.
    }

    private var label: some View {
        func name(_ side: WritableKeyPath<Style, Double?>) -> String {
            model[size: side].map { "\(Int($0))" } ?? L("Auto")
        }
        return Text(verbatim: "\(name(\.width)) × \(name(\.height))")
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 6))
            .fixedSize()
    }

    private func widgetFrame(in size: CGSize) -> CGRect {
        // Without the room left for shadows.
        let shadow = model.definition.layout.shadowMargins
        return CGRect(x: Self.room + shadow.leading, y: Self.room + shadow.top,
                      width: max(0, size.width - 2 * Self.room - shadow.leading - shadow.trailing),
                      height: max(0, size.height - 2 * Self.room - shadow.top - shadow.bottom))
    }

    private func shown(_ widget: CGRect) -> [Resizing.Handle] {
        if let drag { return [drag.handle] }
        return pointer.map { Resizing.handles(near: $0, widget: widget) } ?? []
    }

    private func cursor(for handle: Resizing.Handle?) {
        (handle.map { NSCursor.resize($0) } ?? .arrow).set()
    }

    private func dragged(_ translation: CGSize, from start: CGPoint, widget: CGRect) {
        guard !isIgnoringDrag else { return }
        if drag == nil {
            guard let handle = Resizing.grab(at: start, widget: widget) else {
                isIgnoringDrag = true
                return
            }
            drag = Drag(handle: handle, start: widget.size, content: contentSize(),
                        width: model[size: \.width], height: model[size: \.height])
            model.beginResize()
        }
        guard let drag else { return }
        cursor(for: drag.handle)
        // The preview is centered, so it grows on both sides.
        let growth = Resizing.growth(drag.handle, drag: translation, centered: true)
        if drag.handle.horizontal != nil {
            let width = Resizing.side(fixed: drag.width, start: drag.start.width, growth: growth.width,
                                      content: drag.content.width, limit: 4000)
            if width != model[size: \.width] { model[size: \.width] = width }
        }
        if drag.handle.vertical != nil {
            let height = Resizing.side(fixed: drag.height, start: drag.start.height, growth: growth.height,
                                       content: drag.content.height, limit: 4000)
            if height != model[size: \.height] { model[size: \.height] = height }
        }
    }
}
