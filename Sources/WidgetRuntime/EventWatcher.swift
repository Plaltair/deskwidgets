import AppKit
import IOKit.ps
import Network
import WidgetCore

/// Listens for the events of one widget's `source.on`, without polling.
///
/// Create it, keep it while the events matter and let it go to stop: it cleans up after itself.
/// Events arrive on the main queue.
final class EventWatcher {
    private let handler: @MainActor () -> Void
    private var fileWatchers: [FileWatcher] = []
    private var powerSource: CFRunLoopSource?
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var pathMonitor: NWPathMonitor?
    private var lastPath: String?
    private var appearanceObserver: NSKeyValueObservation?
    private var lastAppearance: NSAppearance.Name?
    private var musicObserver: MusicObserver?
    private var soundObserver: SoundObserver?

    /// - Parameter folder: Where relative file paths start from (the widget's folder).
    init(events: [SourceEvent], folder: URL, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        for event in Self.unique(events) {
            switch event {
            case .file(let path): watch(path, from: folder)
            case .power: watchPower()
            case .day: observe(.NSCalendarDayChanged)
            case .network: watchNetwork()
            case .volumes:
                observe(NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                        NSWorkspace.didRenameVolumeNotification, in: NSWorkspace.shared.notificationCenter)
            case .apps:
                observe(NSWorkspace.didLaunchApplicationNotification,
                        NSWorkspace.didTerminateApplicationNotification,
                        NSWorkspace.didActivateApplicationNotification, in: NSWorkspace.shared.notificationCenter)
            case .displays: observe(NSApplication.didChangeScreenParametersNotification)
            case .appearance: watchAppearance()
            case .music: musicObserver = MusicObserver { [weak self] in self?.fire() }
            case .sound: soundObserver = SoundObserver { [weak self] in self?.fire() }
            }
        }
    }

    deinit {
        fileWatchers.forEach { $0.stop() }
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        observers.forEach { $0.center.removeObserver($0.token) }
        pathMonitor?.cancel()
        appearanceObserver?.invalidate()
        musicObserver?.stop()
        soundObserver?.stop()
    }

    private func fire() {
        MainActor.assumeIsolated { handler() }
    }

    private static func unique(_ events: [SourceEvent]) -> [SourceEvent] {
        events.enumerated().filter { events.firstIndex(of: $0.element) == $0.offset }.map(\.element)
    }

    private func observe(_ names: Notification.Name..., in center: NotificationCenter = .default) {
        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.fire()
            }
            observers.append((center, token))
        }
    }

    private func watch(_ path: String, from folder: URL) {
        let expanded = ActionPolicy.expandHome(path)
        let url = expanded.hasPrefix("/") ? URL(fileURLWithPath: expanded) : folder.appendingPathComponent(expanded)
        let target = Self.realPath(url.standardizedFileURL.path)
        // FSEvents watches folders: the folder itself, or else the nearest one that holds the file.
        var directory = URL(fileURLWithPath: target)
        var isDirectory: ObjCBool = false
        while !(FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory) && isDirectory.boolValue),
              directory.path != "/" {
            directory.deleteLastPathComponent()
        }
        // The default file system ignores case, so the comparison does too.
        let wanted = target.lowercased()
        let watcher = FileWatcher(directories: [directory], latency: 0.3) { [weak self] changed in
            let concerned = changed.contains {
                let other = $0.path.lowercased()
                return other == wanted || other.hasPrefix(wanted + "/")
            }
            if concerned { self?.fire() }
        }
        watcher.start()
        fileWatchers.append(watcher)
    }

    /// The path as FSEvents reports it: symbolic links resolved, also when the last parts do not exist yet.
    private static func realPath(_ path: String) -> String {
        var existing = URL(fileURLWithPath: path)
        var missing: [String] = []
        while existing.path != "/" {
            if let resolved = realpath(existing.path, nil) {
                defer { free(resolved) }
                return missing.reduce(String(cString: resolved)) { ($0 as NSString).appendingPathComponent($1) }
            }
            missing.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        return path
    }

    private func watchPower() {
        guard powerSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<EventWatcher>.fromOpaque(context).takeUnretainedValue().fire()
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        powerSource = source
    }

    /// Listens to the system's view of the connection; nothing is sent over it.
    private func watchNetwork() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let state = "\(path.status) \(path.availableInterfaces.map(\.name)) \(path.gateways)"
            MainActor.assumeIsolated {
                // The first report is how things are now, not a change.
                guard let self else { return }
                let changed = self.lastPath != nil && self.lastPath != state
                self.lastPath = state
                if changed { self.fire() }
            }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }

    private func watchAppearance() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            lastAppearance = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
            appearanceObserver = app.observe(\.effectiveAppearance) { [weak self] app, _ in
                MainActor.assumeIsolated {
                    let now = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
                    guard let self, now != self.lastAppearance else { return }
                    self.lastAppearance = now
                    self.fire()
                }
            }
        }
    }
}

/// Hears Music and Spotify say that the player changed. An app that is never in front, as this one,
/// gets distributed notifications late unless it asks for them at once, which needs a selector.
private final class MusicObserver: NSObject {
    private static let names = ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"]
    private let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
        super.init()
        for name in Self.names {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(changed), name: Notification.Name(name), object: nil,
                suspensionBehavior: .deliverImmediately)
        }
    }

    func stop() { DistributedNotificationCenter.default().removeObserver(self) }

    @objc private func changed() { handler() }
}
