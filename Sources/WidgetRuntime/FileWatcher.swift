import CoreServices
import Foundation

/// Reports file changes below some directories, using FSEvents (no polling).
///
/// Events are coalesced over `latency` seconds and delivered on the main queue.
/// Atomic saves (write to a temp file, then rename) are reported like any other change.
public final class FileWatcher {
    private var stream: FSEventStreamRef?
    private let directories: [String]
    private let latency: TimeInterval
    fileprivate let handler: ([URL]) -> Void

    public init(directories: [URL], latency: TimeInterval = 0.25, handler: @escaping ([URL]) -> Void) {
        self.directories = directories.map(\.path)
        self.latency = latency
        self.handler = handler
    }

    deinit { stop() }

    /// Starts watching. Returns `false` when the stream could not be created.
    @discardableResult
    public func start() -> Bool {
        guard stream == nil, !directories.isEmpty else { return stream != nil }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, eventPaths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
            watcher.handler(paths.prefix(count).map { URL(fileURLWithPath: $0) })
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents
                                             | kFSEventStreamCreateFlagUseCFTypes
                                             | kFSEventStreamCreateFlagNoDefer)
        guard let created = FSEventStreamCreate(kCFAllocatorDefault, callback, &context, directories as CFArray,
                                                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags) else {
            return false
        }
        FSEventStreamSetDispatchQueue(created, DispatchQueue.main)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            return false
        }
        stream = created
        return true
    }

    public func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
