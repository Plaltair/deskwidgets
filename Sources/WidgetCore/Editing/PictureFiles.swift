import Foundation

/// Pictures the user chose in the editor. The engine only shows files that sit in the widget's folder,
/// so one from elsewhere is copied into `images/` there when the widget is saved.
///
/// Until then the layout refers to it by the path it is going to have, and ``PictureFiles`` remembers
/// which file that is.
public struct PictureFiles: Equatable, Sendable {
    public static let maximumBytes = 20_000_000

    /// Files waiting to be copied, by the path the layout uses for them.
    public private(set) var waiting: [String: URL] = [:]

    public init() {}

    /// Takes a picture to be used by a widget in `folder`.
    /// - Returns: The `path` for the `image` element.
    public mutating func add(_ file: URL, folder: URL) throws -> String {
        let source = file.resolvingSymlinksInPath().standardizedFileURL
        let size = (try? FileManager.default.attributesOfItem(atPath: source.path))?[.size] as? Int
        guard let size else { throw PictureError.unreadable(file.lastPathComponent) }
        guard size <= Self.maximumBytes else { throw PictureError.tooBig(file.lastPathComponent) }

        // One that is already in the folder is used where it is.
        let root = folder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        if source.path.hasPrefix(root) { return "./" + source.path.dropFirst(root.count) }

        for name in Self.names(like: file.lastPathComponent) {
            let path = "./images/\(name)"
            if let other = waiting[path], other != source { continue }
            let target = folder.appendingPathComponent("images/\(name)")
            if FileManager.default.fileExists(atPath: target.path),
               !FileManager.default.contentsEqual(atPath: target.path, andPath: source.path) { continue }
            waiting[path] = source
            return path
        }
        throw PictureError.unreadable(file.lastPathComponent)  // not reached: the names never run out
    }

    /// Copies the pictures the widget uses into `folder`. Existing files are never overwritten.
    /// - Returns: The widget, with the paths the copies ended up with.
    public func copy(for definition: WidgetDefinition, to folder: URL) throws -> WidgetDefinition {
        let used = Set(definition.layout.outline.compactMap { entry -> String? in
            if case .image(let spec) = entry.node.kind { return spec.path }
            return nil
        })
        var replacements: [String: String] = [:]
        let fm = FileManager.default
        for (path, source) in waiting where used.contains(path) {
            let images = folder.appendingPathComponent("images", isDirectory: true)
            try fm.createDirectory(at: images, withIntermediateDirectories: true)
            for name in Self.names(like: (path as NSString).lastPathComponent) {
                let target = images.appendingPathComponent(name)
                if !fm.fileExists(atPath: target.path) {
                    try fm.copyItem(at: source, to: target)
                } else if !fm.contentsEqual(atPath: target.path, andPath: source.path) {
                    continue
                }
                replacements[path] = "./images/\(name)"
                break
            }
        }
        var result = definition
        result.layout = result.layout.transformed { node in
            guard case .image(var spec) = node.kind, let new = replacements[spec.path] else { return }
            spec.path = new
            node.kind = .image(spec)
        }
        return result
    }

    /// `photo.jpg`, `photo-2.jpg`, `photo-3.jpg`… Braces would be read as a template, so they are dropped.
    private static func names(like name: String) -> LazyMapSequence<UnfoldSequence<Int, (Int?, Bool)>, String> {
        let clean = name.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        let base = (clean as NSString).deletingPathExtension
        let suffix = (clean as NSString).pathExtension.isEmpty ? "" : ".\((clean as NSString).pathExtension)"
        return sequence(first: 1) { $0 + 1 }.lazy.map { $0 == 1 ? clean : "\(base)-\($0)\(suffix)" }
    }
}

/// Why a picture cannot be used.
public enum PictureError: Error, Equatable, LocalizedError {
    case unreadable(String)
    case tooBig(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): return L("%@ cannot be read", name)
        case .tooBig(let name): return L("%@ is too big for a widget (20 MB at most)", name)
        }
    }
}
