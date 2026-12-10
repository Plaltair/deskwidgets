import AppKit
import SwiftUI
import WidgetCore

/// Lets the preview be resized by pulling its right edge, its bottom edge or the corner between them,
/// like widgets on the desktop.
struct PreviewResizer: View {
    @ObservedObject var model: WidgetEditorModel
    /// The size the content needs, without any fixed side.
    let contentSize: () -> CGSize

    /// Transparent room around the preview, so an edge can be grabbed from outside too.
    static let room: CGFloat = 12

    private static let corner = Resizing.Corner(isLeading: false, isTop: false)

    private struct Drag {
        let sides: Resizing.Sides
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
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle())
                if pointer != nil || drag != nil {
                    Rectangle()
                        .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1)
                        .frame(width: widget.width, height: widget.height)
                        .offset(x: widget.minX, y: widget.minY)
                }
                ForEach(Array(shown(widget).enumerated()), id: \.offset) { _, sides in
                    Rectangle()
                        .fill(.white)
                        .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1.5))
                        .frame(width: 9, height: 9)
                        .position(Resizing.position(of: sides, widget: widget, corner: Self.corner))
                        .transition(.opacity)
                }
                if drag != nil { label.position(x: widget.midX, y: widget.maxY + 22) }
            }
            .animation(.easeOut(duration: 0.12), value: shown(widget))
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    pointer = point
                    if drag == nil { cursor(for: grab(point, widget)) }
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
                    guard let sides = grab(tap.location, widget) else { return }
                    // Back to fitting the content.
                    if sides.width { model[size: \.width] = nil }
                    if sides.height { model[size: \.height] = nil }
                }
            )
        }
        .accessibilityHidden(true)  // The same can be done under Dimensions.
    }

    private var label: some View {
        func name(_ side: WritableKeyPath<Style, Double?>) -> String {
            model[size: side].map { "\(Int($0))" } ?? "Auto"
        }
        return Text("\(name(\.width)) × \(name(\.height))")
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

    private func grab(_ point: CGPoint, _ widget: CGRect) -> Resizing.Sides? {
        Resizing.grab(at: point, widget: widget, corner: Self.corner)
    }

    private func shown(_ widget: CGRect) -> [Resizing.Sides] {
        if let drag { return [drag.sides] }
        return pointer.map { Resizing.handles(near: $0, widget: widget, corner: Self.corner) } ?? []
    }

    private func cursor(for sides: Resizing.Sides?) {
        (sides.map { NSCursor.resize($0, corner: Self.corner) } ?? .arrow).set()
    }

    private func dragged(_ translation: CGSize, from start: CGPoint, widget: CGRect) {
        guard !isIgnoringDrag else { return }
        if drag == nil {
            guard let sides = grab(start, widget) else {
                isIgnoringDrag = true
                return
            }
            drag = Drag(sides: sides, start: widget.size, content: contentSize(),
                        width: model[size: \.width], height: model[size: \.height])
            model.beginResize()
        }
        guard let drag else { return }
        cursor(for: drag.sides)
        // The preview is centered, so it grows on both sides.
        let growth = Resizing.growth(anchor: .center,
                                     drag: CGSize(width: drag.sides.width ? translation.width : 0,
                                                  height: drag.sides.height ? translation.height : 0))
        if drag.sides.width {
            let width = Resizing.side(fixed: drag.width, start: drag.start.width, growth: growth.width,
                                      content: drag.content.width, limit: 4000)
            if width != model[size: \.width] { model[size: \.width] = width }
        }
        if drag.sides.height {
            let height = Resizing.side(fixed: drag.height, start: drag.start.height, growth: growth.height,
                                       content: drag.content.height, limit: 4000)
            if height != model[size: \.height] { model[size: \.height] = height }
        }
    }
}
