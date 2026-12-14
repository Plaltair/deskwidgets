import Foundation
import Yams

/// What installing a package would write, decided before anything is written.
public struct PackageInstallPlan: Equatable, Sendable {
    /// The widget's name once installed: the package's, or a numbered one when that is taken.
    public let name: String
    /// The widget file: the package's text, with another name when it had to change.
    public let widgetText: String
    /// Its scripts and pictures, by their path in the widget's folder.
    public let files: [String: Data]
}

extension WidgetPackage {
    /// The names of the widgets already in a folder.
    public static func namesInUse(in widgetsDirectory: URL) -> Set<String> {
        Set(WidgetLayout.files(in: widgetsDirectory).compactMap { try? WidgetParser.parse(file: $0).name })
    }

    /// `text` with what a screen would obey instead of showing (escape sequences, characters that
    /// reorder a line) written out, so a script cannot look like something else to whoever reads it.
    public static func visible(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let category = scalar.properties.generalCategory
            if scalar == "\n" || scalar == "\t" || (category != .control && category != .format) {
                result.append(scalar)
            } else {
                result.append(contentsOf: "\\u{\(String(scalar.value, radix: 16))}".unicodeScalars)
            }
        }
        return String(result)
    }

    /// Plans the new widget folder.
    /// - Parameter taken: Names of the widgets already loaded, which need not match their folders.
    public func installPlan(in widgetsDirectory: URL, taken: Set<String>) throws -> PackageInstallPlan {
        var name = definition.name
        var number = 2
        while taken.contains(name) || WidgetLayout.isTaken(name, in: widgetsDirectory) {
            name = "\(definition.name)-\(number)"
            number += 1
        }
        return PackageInstallPlan(name: name, widgetText: try rewritten(name: name), files: files)
    }

    /// Writes the widget's folder. It is built out of sight and moved into place whole, so the widget
    /// appears with everything it needs, and a failure leaves nothing behind.
    /// - Returns: The new widget file.
    @discardableResult
    public static func install(_ plan: PackageInstallPlan, in widgetsDirectory: URL) throws -> URL {
        let fm = FileManager.default
        let file = WidgetLayout.file(for: plan.name, in: widgetsDirectory)
        let folder = widgetsDirectory.appendingPathComponent(".installing-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }
        for (path, data) in plan.files.sorted(by: { $0.key < $1.key }) {
            let url = folder.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .withoutOverwriting)
            if path.hasPrefix("scripts/") { try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
        }
        try Data(plan.widgetText.utf8).write(to: folder.appendingPathComponent(WidgetLayout.fileName))
        // Fails, and overwrites nothing, if something took the name meanwhile.
        try fm.moveItem(at: folder, to: file.deletingLastPathComponent())
        return file
    }

    static func withoutDot(_ path: String) -> String {
        var path = path
        while path.hasPrefix("./") { path.removeFirst(2) }
        return path
    }

    /// The widget file with another name, everything else left as written.
    private func rewritten(name: String) throws -> String {
        guard name != definition.name else { return widgetText }
        var wanted = definition
        wanted.name = name
        var mark: Mark?
        if let root = try Yams.compose(yaml: widgetText)?.mapping {
            mark = root.first { $0.key.scalar?.string == "name" }?.value.mark
        }
        return try Self.replacing(in: widgetText, [(mark, definition.name, name)], expecting: wanted)
    }

    /// `text` with each value changed where it starts, if it then reads as `wanted`.
    static func replacing(in text: String, _ changes: [(mark: Mark?, old: String, new: String)],
                          expecting wanted: WidgetDefinition) throws -> String {
        var lines = text.components(separatedBy: "\n")
        // From the end, so the columns before stay right. An alias can list one place twice.
        var done = Set<String>()
        for change in changes.compactMap({ change in change.mark.map { ($0, change.old, change.new) } })
            .sorted(by: { ($0.0.line, $0.0.column) > ($1.0.line, $1.0.column) })
        where done.insert("\(change.0.line):\(change.0.column)").inserted && change.0.line <= lines.count {
            let line = lines[change.0.line - 1]
            let scalars = line.unicodeScalars
            let start = scalars.index(scalars.startIndex, offsetBy: change.0.column - 1, limitedBy: scalars.endIndex)
                ?? scalars.endIndex
            guard let range = line.range(of: change.1, range: start..<line.endIndex) else { continue }
            lines[change.0.line - 1] = line.replacingCharacters(in: range, with: change.2)
        }
        let result = lines.joined(separator: "\n")
        guard (try? WidgetParser.parse(yaml: result)) == wanted else { throw WidgetPackageError.cannotRename }
        return result
    }

    /// The text of a single widget file as it must read in a folder of its own, as a package keeps it.
    static func movedIntoOwnFolder(_ text: String, _ definition: WidgetDefinition) throws -> String {
        let wanted = definition.movedIntoOwnFolder()
        guard wanted != definition else { return text }
        var changes: [(Mark?, String, String)] = []
        func visit(_ node: Node, key: String?) {
            if let mapping = node.mapping {
                for (childKey, value) in mapping { visit(value, key: childKey.scalar?.string) }
            } else if let sequence = node.sequence {
                sequence.forEach { visit($0, key: nil) }
            } else if key == "file", let value = node.scalar?.string, value.hasPrefix("../") {
                changes.append((node.mark, value, "../" + value))
            }
        }
        if let root = try Yams.compose(yaml: text) { visit(root, key: nil) }
        return try replacing(in: text, changes, expecting: wanted)
    }
}

/// What a package would do once on, for the user to read before installing it.
public struct PackageReview: Equatable, Sendable {
    public struct Script: Equatable, Sendable, Identifiable {
        public var id: String { path }
        public let path: String
        /// `nil` for a file that is not text, which cannot be read before running it.
        public let text: String?
    }

    public let scripts: [Script]
    public let pictures: [String]
    /// Addresses, apps and files its buttons and fields open.
    public let opens: [String]
    /// Folders it lists, and those it copies dropped files into.
    public let folders: [String]
    public let dropFolders: [String]
    /// Files and folders whose changes run its script.
    public let watches: [String]
    public let hasConsole: Bool
    /// Risky patterns found. A heuristic: finding none proves nothing.
    public let warnings: [WidgetError]
}

extension WidgetPackage {
    /// Lines the maker should look at before sharing: values set at the top of the scripts, such as a
    /// city or a key, and paths into a home folder. A heuristic, so nothing listed proves nothing.
    public var personalLines: [String] {
        var texts = files.keys.filter { $0.hasPrefix("scripts/") }.sorted().compactMap { path in
            files[path].flatMap { String(data: $0, encoding: .utf8) }.map { (path, $0) }
        }
        texts.append(("widget.yaml", widgetText))
        var found: [String] = []
        for (path, text) in texts {
            for line in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                // `NAME=value` written out; a value computed by the shell says nothing about its maker.
                let isSetting = path != "widget.yaml"
                    && line.range(of: #"^(export )?[A-Z][A-Z0-9_]*=(?!["']?\$)(?!["']{2}$)."#, options: .regularExpression) != nil
                if isSetting || line.contains("/Users/") { found.append("\(path): \(line)") }
            }
        }
        return found
    }

    public var review: PackageReview {
        var opens: [String] = []
        for button in definition.layout.buttons {
            switch button.action {
            case .openURL(let value), .openApp(let value), .openPath(let value): opens.append(value)
            case .runScript, .refresh: break
            }
        }
        opens += definition.layout.fields.compactMap(\.url)

        let scripts = files.keys.filter { $0.hasPrefix("scripts/") }.sorted().map {
            PackageReview.Script(path: $0, text: files[$0].flatMap { String(data: $0, encoding: .utf8) })
        }
        var warnings = SuspiciousPatternScanner.scan(widgetText, file: "widget.yaml")
        for script in scripts {
            warnings += SuspiciousPatternScanner.scan(script.text ?? "", file: script.path)
        }
        return PackageReview(
            scripts: scripts,
            pictures: files.keys.filter { $0.hasPrefix("images/") }.sorted(),
            opens: opens,
            folders: definition.layout.folders.map(\.path),
            dropFolders: definition.layout.folders.filter { $0.drop == .copy }.map(\.path),
            watches: (definition.source?.on ?? []).compactMap { if case .file(let path) = $0 { path } else { nil } },
            hasConsole: !definition.layout.consoles.isEmpty,
            warnings: warnings)
    }
}
