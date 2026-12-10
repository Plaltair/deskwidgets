import AppKit
import SwiftUI

/// The bar at the bottom of the screen while widgets are being arranged: it says what can be done
/// and has the button to finish.
@MainActor
final class ArrangeBar {
    private let panel: BarPanel

    init(onDone: @escaping () -> Void) {
        let host = FirstClickHostingView(rootView: ArrangeBarView(onDone: onDone))
        panel = BarPanel(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // It can be dragged out of the way of a widget.
        panel.isMovableByWindowBackground = true
        // Above the widgets and the alignment lines.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = host
        panel.onDone = onDone
    }

    /// Shows it on the main display and gives it the keyboard, so Esc works right away.
    func show() {
        if let screen = NSScreen.screens.first?.visibleFrame {
            panel.setFrameOrigin(CGPoint(x: (screen.midX - panel.frame.width / 2).rounded(), y: screen.minY + 24))
        }
        panel.orderFrontRegardless()
        panel.makeKey()
    }

    func close() { panel.close() }

    /// Esc, Return or Enter.
    static func isDoneKey(_ event: NSEvent) -> Bool {
        event.type == .keyDown && [53, 36, 76].contains(event.keyCode)
    }
}

private final class BarPanel: NSPanel {
    var onDone: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if ArrangeBar.isDoneKey(event) { onDone?() } else { super.sendEvent(event) }
    }
}

/// The app is usually not the active one, so the first click must press the button.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct ArrangeBarView: View {
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text("Drag to move · Pull the squares to resize")
                .font(.system(size: 13))
            Button(action: onDone) {
                Text("Done")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color.accentColor, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Finish (Esc)")
        }
        .foregroundStyle(.white)
        .padding(.leading, 18)
        .padding([.vertical, .trailing], 7)
        .background(Color.black.opacity(0.82), in: Capsule())
        .fixedSize()
    }
}
