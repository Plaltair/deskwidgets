import Foundation
import Yams

public enum WidgetPackageError: Error, LocalizedError, Equatable {
    case damaged
    case tooBig
    case unsafePath(String)
    case unexpectedFile(String)
    case missingFile(String)
    case notInFolder(String)
    case badManifest
    case newerFormat
    case badWidget(String)
    case cannotRename

    public var errorDescription: String? {
        switch self {
        case .damaged: return L("This is not a widget package, or it is damaged.")
        case .tooBig: return L("The package is too big.")
        case .unsafePath(let path): return L("The package has a file that could end up outside its folder: %@", path)
        case .unexpectedFile(let path): return L("The package has a file that does not belong in it: %@", path)
        case .missingFile(let path): return L("The widget needs a file that is not there: %@", path)
        case .notInFolder(let path):
            return L("Only scripts in “scripts” and pictures in “images” can be packaged: %@", path)
        case .badManifest: return L("The description of the package cannot be read.")
        case .newerFormat: return L("The package was made with a newer version of DeskWidgets.")
        case .badWidget(let reason): return L("The widget in the package has an error: %@", reason)
        case .cannotRename:
            return L("A widget or a file with the same name is already there, and this widget cannot be renamed automatically.")
        }
    }
}

/// What a package says about itself, besides the widget.
public struct PackageManifest: Equatable, Sendable {
    /// The format this version writes, and the newest it reads.
    public static let currentFormat = 1

    public var description: String?
    public var author: String?
    /// The oldest version of DeskWidgets the widget works with.
    public var requires: String?

    public init(description: String? = nil, author: String? = nil, requires: String? = nil) {
        self.description = description
        self.author = author
        self.requires = requires
    }

    init(yaml: String) throws {
        guard let map = (try? Yams.load(yaml: yaml)) as? [String: Any], let format = map["format"] as? Int, format > 0 else {
            throw WidgetPackageError.badManifest
        }
        guard format <= Self.currentFormat else { throw WidgetPackageError.newerFormat }
        func text(_ key: String) throws -> String? {
            guard let value = map[key] else { return nil }
            guard let text = value as? String else { throw WidgetPackageError.badManifest }
            return text
        }
        self.init(description: try text("description"), author: try text("author"), requires: try text("requires"))
    }

    func yaml() throws -> String {
        var pairs: [(Node, Node)] = [(Node("format"), Node("\(Self.currentFormat)", Tag(.int)))]
        for (key, value) in [("description", description), ("author", author), ("requires", requires)] {
            if let value { pairs.append((Node(key), Node(value, Tag(.str), .doubleQuoted))) }
        }
        return try Yams.serialize(node: Node(pairs), allowUnicode: true)
    }
}

/// A `.deskwidget` file: one widget with the scripts and pictures it needs, in a ZIP archive.
///
///     package.yaml   format, description, author, requires
///     widget.yaml    the widget, as written
///     scripts/…
///     images/…
///
/// A package is checked whole when it is made or read. Reading one runs nothing and writes nothing.
public struct WidgetPackage: Equatable, Sendable {
    public static let fileExtension = "deskwidget"
    private static let manifestName = "package.yaml"
    private static let widgetName = "widget.yaml"

    public var manifest: PackageManifest
    /// The widget file, byte for byte, comments included.
    public let widgetText: String
    public let definition: WidgetDefinition
    /// The scripts and pictures, by their path (`scripts/clock.sh`).
    public let files: [String: Data]

    private init(manifest: PackageManifest, widgetText: String, files: [String: Data]) throws {
        let definition: WidgetDefinition
        do {
            definition = try WidgetParser.parse(yaml: widgetText, file: Self.widgetName)
        } catch {
            throw WidgetPackageError.badWidget("\(error)")
        }
        // The name becomes the name of the file it is installed as.
        guard Scaffold.isValidName(definition.name) else {
            throw WidgetPackageError.badWidget(ScaffoldError.invalidName(definition.name).localizedDescription)
        }
        for path in definition.scriptPaths.sorted() {
            guard let inside = Self.inside(path, "scripts") else { throw WidgetPackageError.notInFolder(path) }
            guard files[inside] != nil else { throw WidgetPackageError.missingFile(path) }
        }
        for path in definition.imagePaths where !path.contains("{{") {
            guard let inside = Self.inside(path, "images") else { throw WidgetPackageError.notInFolder(path) }
            guard files[inside] != nil else { throw WidgetPackageError.missingFile(path) }
        }
        self.manifest = manifest
        self.widgetText = widgetText
        self.definition = definition
        self.files = files
    }

    // MARK: Reading

    public init(archive: Data) throws {
        var entries = try ZipArchive.read(archive)
        // Compressing a folder in the Finder puts everything inside a folder of the same name.
        if entries[Self.manifestName] == nil, entries[Self.widgetName] == nil, let first = entries.keys.first?.split(separator: "/").first {
            let prefix = "\(first)/"
            if entries.keys.allSatisfy({ $0.hasPrefix(prefix) }) {
                entries = Dictionary(uniqueKeysWithValues: entries.map { (String($0.key.dropFirst(prefix.count)), $0.value) })
            }
        }
        // A compressed widget folder has no description, and needs none.
        let manifest = entries.removeValue(forKey: Self.manifestName) ?? Data("format: 1".utf8)
        guard let widget = entries.removeValue(forKey: Self.widgetName) else { throw WidgetPackageError.damaged }
        for path in entries.keys.sorted() where !path.hasPrefix("scripts/") && !path.hasPrefix("images/") {
            throw WidgetPackageError.unexpectedFile(path)
        }
        guard let manifestText = String(data: manifest, encoding: .utf8) else { throw WidgetPackageError.badManifest }
        guard let widgetText = String(data: widget, encoding: .utf8) else { throw WidgetPackageError.damaged }
        try self.init(manifest: PackageManifest(yaml: manifestText), widgetText: widgetText, files: entries)
    }

    public init(contentsOf url: URL) throws {
        let size = (try FileManager.default.attributesOfItem(atPath: url.path))[.size] as? Int
        guard (size ?? 0) <= ZipArchive.maximumSize else { throw WidgetPackageError.tooBig }
        try self.init(archive: Data(contentsOf: url))
    }

    // MARK: Making

    /// Gathers a widget of the user's with what it needs: the scripts it runs and the pictures it names.
    ///
    /// Which pictures a templated path will ask for is not known, so then the folders
    /// `images/<widget name>` and `images/<script name>` are taken whole.
    /// - Parameter extraFiles: More files or folders under `scripts` or `images`, such as a helper a
    ///   script reads, which the widget file does not name.
    public init(widgetFile: URL, manifest: PackageManifest = PackageManifest(), extraFiles: [String] = []) throws {
        let folder = widgetFile.deletingLastPathComponent()
        let widgetText = try String(contentsOf: widgetFile, encoding: .utf8)
        let definition: WidgetDefinition
        do {
            definition = try WidgetParser.parse(yaml: widgetText, file: widgetFile.lastPathComponent)
        } catch {
            throw WidgetPackageError.badWidget("\(error)")
        }

        var wanted: [String] = []
        for path in definition.scriptPaths.sorted() {
            guard let inside = Self.inside(path, "scripts") else { throw WidgetPackageError.notInFolder(path) }
            wanted.append(inside)
        }
        // A widget with a folder of its own goes with all its scripts and pictures.
        let ownFolder = WidgetLayout.hasOwnFolder(widgetFile)
        if ownFolder {
            wanted += ["scripts", "images"].filter {
                FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
            }
        }
        var templated = false
        for path in definition.imagePaths {
            if path.contains("{{") { templated = true; continue }
            guard let inside = Self.inside(path, "images") else { throw WidgetPackageError.notInFolder(path) }
            wanted.append(inside)
        }
        if templated, !ownFolder {
            let names = [definition.name] + definition.scriptPaths.map {
                (($0 as NSString).lastPathComponent as NSString).deletingPathExtension
            }
            wanted += Set(names).sorted().map { "images/\($0)" }.filter {
                FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path)
            }
        }
        for path in extraFiles {
            guard let inside = Self.inside(path, "scripts") ?? Self.inside(path, "images") else {
                throw WidgetPackageError.notInFolder(path)
            }
            wanted.append(inside)
        }

        var files: [String: Data] = [:]
        var total = 0
        for path in wanted { try Self.collect(path, in: folder, into: &files, total: &total) }
        let packaged = ownFolder ? widgetText : try Self.movedIntoOwnFolder(widgetText, definition)
        try self.init(manifest: manifest, widgetText: packaged, files: files)
    }

    /// The contents of the `.deskwidget` file.
    public func archive() throws -> Data {
        var entries = files
        entries[Self.manifestName] = Data(try manifest.yaml().utf8)
        entries[Self.widgetName] = Data(widgetText.utf8)
        let data = ZipArchive.write(entries, executable: Set(files.keys.filter { $0.hasPrefix("scripts/") }))
        guard entries.count <= ZipArchive.maximumEntries, data.count <= ZipArchive.maximumSize else {
            throw WidgetPackageError.tooBig
        }
        return data
    }

    /// `path` without its leading `./`, if it is a file under `folder`.
    private static func inside(_ path: String, _ folder: String) -> String? {
        var path = path
        while path.hasPrefix("./") { path.removeFirst(2) }
        return path.hasPrefix("\(folder)/") && ZipArchive.isSafe(path) ? path : nil
    }

    /// Adds the file at `path`, or every file in that folder.
    private static func collect(_ path: String, in folder: URL, into files: inout [String: Data],
                                total: inout Int) throws {
        let url = folder.appendingPathComponent(path)
        // A link may only lead to somewhere else in the same folder: never a file from elsewhere.
        let root = folder.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let target = url.resolvingSymlinksInPath().standardizedFileURL
        guard target.path.hasPrefix(root) else { throw WidgetPackageError.unsafePath(path) }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory) else {
            throw WidgetPackageError.missingFile(path)
        }
        if isDirectory.boolValue {
            for name in try FileManager.default.contentsOfDirectory(atPath: target.path).sorted() where !name.hasPrefix(".") {
                try collect("\(path)/\(name)", in: folder, into: &files, total: &total)
            }
        } else if files[path] == nil {
            let size = (try FileManager.default.attributesOfItem(atPath: target.path))[.size] as? Int
            total += size ?? 0
            guard total <= ZipArchive.maximumSize, files.count < ZipArchive.maximumEntries else {
                throw WidgetPackageError.tooBig
            }
            files[path] = try Data(contentsOf: target)
        }
    }
}

extension WidgetDefinition {
    /// The `path` of every image in the layout, templates and all.
    var imagePaths: [String] {
        var paths: [String] = []
        _ = layout.transformed { node in
            if case .image(let spec) = node.kind { paths.append(spec.path) }
        }
        return paths
    }
}
