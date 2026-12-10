import AppKit

/// Darkens every screen behind the widgets while they are being arranged, so they stand out.
/// Menu bar and Dock stay as they are.
@MainActor
final class DimOverlay {
    private var panels: [NSPanel] = []

    func show() {
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            // Light enough to still judge how the widgets look on the wallpaper.
            panel.backgroundColor = NSColor.black.withAlphaComponent(0.35)
            panel.hasShadow = false
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            // What is dimmed looks switched off, so clicks do not reach it.
            panel.ignoresMouseEvents = false
            // Above other windows, below the widgets, which float while they are being arranged.
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            panel.setFrame(screen.frame, display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            return panel
        }
        fade(panels, to: 1)
    }

    func close() {
        let closing = panels
        panels = []
        // Clicks go through again at once, not after the fade.
        for panel in closing { panel.ignoresMouseEvents = true }
        fade(closing, to: 0) { closing.forEach { $0.close() } }
    }

    private func fade(_ panels: [NSPanel], to alpha: CGFloat, then: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
            for panel in panels { panel.animator().alphaValue = alpha }
        } completionHandler: {
            MainActor.assumeIsolated { then?() }
        }
    }
}
