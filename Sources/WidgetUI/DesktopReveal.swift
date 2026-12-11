import AppKit

/// Slides the windows of other apps to the edges of the screen while widgets are being edited, and
/// back afterwards, as macOS does when editing its own widgets. It is the system's "Show Desktop".
///
/// There is no public API for it: it asks the Dock through `CoreDockSendNotification`, which needs no
/// permission. If a version of macOS no longer has it, the windows simply stay where they are.
@MainActor
final class DesktopReveal {
    /// The windows that were pushed aside.
    private var moved: Set<CGWindowID> = []
    private var restoring: Task<Void, Never>?

    func show() {
        restoring?.cancel()
        restoring = nil
        // Opened again before the windows were brought back: they are still aside.
        if !moved.isEmpty, windows().contains(where: { moved.contains($0.id) && $0.isAside }) { return }
        // With nothing in the way (or Show Desktop already on) there is nothing to do, and since it is
        // a switch, flipping it would bring windows back.
        let inTheWay = Set(windows().filter { !$0.isAside }.map(\.id))
        guard !inTheWay.isEmpty, toggleShowDesktop() else { return }
        moved = inTheWay
    }

    /// - Parameter afterSystem: Wait a moment first, because what the user just did (clicking the
    ///   desktop, switching app) may make macOS bring the windows back by itself.
    func restore(afterSystem: Bool = false) {
        guard afterSystem else { return bringBack() }
        restoring = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { self?.bringBack() }
        }
    }

    private func bringBack() {
        // The user may have brought the windows back already, with the keyboard or a hot corner.
        // Flipping the switch then would push them away again.
        let still = windows().filter { moved.contains($0.id) }
        moved = []
        if !still.isEmpty, still.allSatisfy(\.isAside) { _ = toggleShowDesktop() }
    }

    private func toggleShowDesktop() -> Bool {
        typealias Send = @convention(c) (CFString, Int32) -> Int32
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let library = dlopen(path, RTLD_LAZY), let symbol = dlsym(library, "CoreDockSendNotification") else {
            return false
        }
        return unsafeBitCast(symbol, to: Send.self)("com.apple.showdesktop.awake" as CFString, 0) == 0
    }

    /// The ordinary windows of other apps that are on screen.
    private func windows() -> [(id: CGWindowID, isAside: Bool)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        // Where the displays are, in the same coordinates as the windows.
        let displays = NSScreen.screens.compactMap {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
                .map { CGDisplayBounds($0.uint32Value) }
        }
        return (list as? [[String: Any]] ?? []).compactMap { window in
            guard window[kCGWindowLayer as String] as? Int == 0,
                  window[kCGWindowOwnerPID as String] as? pid_t != getpid(),
                  let id = window[kCGWindowNumber as String] as? CGWindowID,
                  let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.width > 50, bounds.height > 50 else { return nil }
            let seen = displays.map { $0.intersection(bounds) }.reduce(0) { $0 + ($1.isNull ? 0 : $1.width * $1.height) }
            // Show Desktop leaves only a sliver of each at the edge.
            return (id, seen < 0.1 * bounds.width * bounds.height)
        }
    }
}
