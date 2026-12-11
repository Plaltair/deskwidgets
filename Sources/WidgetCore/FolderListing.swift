import Foundation

/// How the entries of a `folder` component are laid out.
public enum FolderView: String, CaseIterable, Sendable {
    /// One row per item, with its name and a detail.
    case list
    /// Icons with their names, in columns.
    case grid
}

/// The order of a `folder`'s entries.
public enum FolderSort: String, CaseIterable, Sendable {
    /// Folders first, then A to Z.
    case name
    /// Newest first.
    case modified
    /// Largest first.
    case size
    /// By file extension, then by name.
    case kind
}

/// What a list row shows after the name.
public enum FolderDetail: String, CaseIterable, Sendable {
    case none, date, size
}

/// What happens to files dropped on a `folder`.
public enum FolderDrop: String, CaseIterable, Sendable {
    /// Nothing: the widget only reads.
    case none
    /// The files are copied in. The originals stay where they are and nothing is overwritten.
    case copy
}

/// A view of one folder. It lists, opens and shows items in the Finder. It never changes what is in the
/// folder, except by copying in what the user drops on it, and only when `drop` says so.
public struct FolderSpec: Equatable, Sendable {
    /// A folder. `~` means the home folder. No templates: where it looks is written in the widget.
    public var path: String
    public var view: FolderView
    public var sort: FolderSort
    /// How many items are shown at most.
    public var limit: Int
    public var showHidden: Bool
    /// Columns of the `grid`.
    public var columns: Int
    public var detail: FolderDetail
    public var drop: FolderDrop

    public init(path: String, view: FolderView = .list, sort: FolderSort = .modified, limit: Int = 8,
                showHidden: Bool = false, columns: Int = 4, detail: FolderDetail = .date, drop: FolderDrop = .none) {
        self.path = path; self.view = view; self.sort = sort; self.limit = limit
        self.showHidden = showHidden; self.columns = columns; self.detail = detail; self.drop = drop
    }

    /// The folder's address on disk, with `~` expanded.
    public var url: URL { URL(fileURLWithPath: ActionPolicy.expandHome(path), isDirectory: true) }
}

/// One item of a folder.
public struct FolderEntry: Equatable, Identifiable, Sendable {
    public var url: URL
    public var isFolder: Bool
    public var modified: Date
    public var size: Int64
    public var id: URL { url }
    public var name: String { url.lastPathComponent }
    /// The lowercase extension: how files are grouped by kind.
    public var kind: String { url.pathExtension.lowercased() }
}

/// What a folder holds, ready to show.
public struct FolderContents: Equatable, Sendable {
    public var entries: [FolderEntry]
    /// Items that did not fit within the limit.
    public var more: Int
}

public enum FolderListing {
    /// Reads `spec`'s folder. Throws when it is missing or macOS does not let the app read it.
    public static func read(_ spec: FolderSpec) throws -> FolderContents {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey]
        let urls = try FileManager.default.contentsOfDirectory(
            at: spec.url, includingPropertiesForKeys: keys,
            options: spec.showHidden ? [] : [.skipsHiddenFiles])
        let all = urls.map { url -> FolderEntry in
            let values = try? url.resourceValues(forKeys: Set(keys))
            // An app or a document package is one item, not a folder to go into.
            let folder = values?.isDirectory == true && values?.isPackage != true
            return FolderEntry(url: url, isFolder: folder,
                               modified: values?.contentModificationDate ?? .distantPast,
                               size: Int64(values?.fileSize ?? 0))
        }
        let sorted = sort(all, by: spec.sort)
        return FolderContents(entries: Array(sorted.prefix(spec.limit)), more: max(0, sorted.count - spec.limit))
    }

    /// The entries in the order of `sort`. Ties are broken by name so the order is stable.
    public static func sort(_ entries: [FolderEntry], by sort: FolderSort) -> [FolderEntry] {
        func byName(_ a: FolderEntry, _ b: FolderEntry) -> Bool {
            a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return entries.sorted { a, b in
            switch sort {
            case .name:
                if a.isFolder != b.isFolder { return a.isFolder }
                return byName(a, b)
            case .modified:
                return a.modified != b.modified ? a.modified > b.modified : byName(a, b)
            case .size:
                return a.size != b.size ? a.size > b.size : byName(a, b)
            case .kind:
                return a.kind != b.kind ? a.kind < b.kind : byName(a, b)
            }
        }
    }

    // MARK: Dropping

    /// A name that is free in `folder`: `a.png` becomes `a 2.png`, `a 3.png`… when it is taken.
    public static func freeName(for name: String, in folder: URL, fileManager: FileManager = .default) -> String {
        func taken(_ candidate: String) -> Bool {
            // Also true for a dangling link, which `fileExists` would not see.
            (try? folder.appendingPathComponent(candidate).checkResourceIsReachable()) == true
                || (try? fileManager.destinationOfSymbolicLink(atPath: folder.appendingPathComponent(candidate).path)) != nil
        }
        guard taken(name) else { return name }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var n = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            if !taken(candidate) { return candidate }
            n += 1
        }
    }

    /// Copies `files` into the folder and returns the new files. Never overwrites, never moves or removes the
    /// originals, and skips a folder into itself and a file already in the folder. Files that fail are left out of the result.
    @discardableResult
    public static func copy(_ files: [URL], into folder: URL, fileManager: FileManager = .default) -> [URL] {
        var copies: [URL] = []
        let target = folder.standardizedFileURL.resolvingSymlinksInPath().path
        for file in files where file.isFileURL {
            let source = file.standardizedFileURL.resolvingSymlinksInPath().path
            if target == source || target.hasPrefix(source + "/") { continue }
            // Dropping a file back on the folder it came from would only make a copy next to it.
            if (source as NSString).deletingLastPathComponent == target { continue }
            let destination = folder.appendingPathComponent(freeName(for: file.lastPathComponent, in: folder, fileManager: fileManager))
            if (try? fileManager.copyItem(at: file, to: destination)) != nil { copies.append(destination) }
        }
        return copies
    }
}
