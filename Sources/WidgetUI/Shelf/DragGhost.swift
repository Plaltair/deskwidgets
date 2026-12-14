import AppKit
import SwiftUI

/// A picture of a widget under the pointer while its card is dragged over the shelf, before the widget
/// itself is on the desktop.
@MainActor
final class DragGhost {
    private let panel: NSPanel

    init(item: ShelfItem, level: NSWindow.Level) {
        let content = item.lacksData
            ? AnyView(Text(item.title)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)))
            : AnyView(WidgetView(definition: item.definition, store: item.store, theme: item.theme, widgetFile: item.file))
        let host = NSHostingView(rootView: content)
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // The mouse belongs to the drag going on below.
        panel.ignoresMouseEvents = true
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        // As the widget will look on the desktop.
        panel.appearance = item.theme.appearance
        panel.alphaValue = 0.92
        panel.contentView = host
    }

    func move(to mouse: CGPoint) {
        panel.setFrameOrigin(CGPoint(x: mouse.x - panel.frame.width / 2, y: mouse.y - panel.frame.height / 2))
        panel.orderFrontRegardless()
    }

    func close() { panel.close() }
}
