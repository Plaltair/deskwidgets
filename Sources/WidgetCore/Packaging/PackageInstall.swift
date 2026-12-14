import Foundation
import Yams

/// What installing a package would write, decided before anything is written.
public struct PackageInstallPlan: Equatable, Sendable {
    /// The widget's name once installed: the package's, or a numbered one when that is taken.
    public let name: String
    /// The widget file: the package's text, with only the names that had to change.
    public let widgetText: String
    /// New files, by their path in the widgets folder.
    public let files: [String: Data]
    /// Files saved under another name, because a different one has theirs.
    public let renamed: [String: String]
    /// Files of the user's left as they are: nothing names them, so theirs cannot be renamed around.
    public let kept: [String]
}

extension WidgetPackage {
    /// What the widgets already in a folder occupy: their names, and the scripts they name.
    public static func inUse(in widgetsDirectory: URL) -> (names: Set<String>, scripts: Set<String>) {
        var names = Set<String>()
        var scripts = Set<String>()
        let files = (try? FileManager.default.contentsOfDirectory(at: widgetsDirectory, includingPropertiesForKeys: nil)) ?? []
        for file in files where ["yaml", "yml"].contains(file.pathExtension.lowercased()) {
            guard let definition = try? WidgetParser.parse(file: file) else { continue }
            names.insert(definition.name)
            scripts.formUnion(definition.scriptPaths.map(withoutDot))
        }
        return (names, scripts)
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

    /// Plans where everything goes. Nothing in the folder is ever overwritten.
    /// - Parameters:
    ///   - taken: Names of the widgets already loaded, which need not match their file names.
    ///   - reserved: Paths (`scripts/x.sh`) that widgets already there name, even if the file is missing:
    ///     a package must not be the one to supply it.
    public func installPlan(in widgetsDirectory: URL, taken: Set<String>,
                            reserved: Set<String> = []) throws -> PackageInstallPlan {
        let fm = FileManager.default
        func exists(_ path: String) -> Bool {
            fm.fileExists(atPath: widgetsDirectory.appendingPathComponent(path).path)
        }
        var name = definition.name
        var number = 2
        while taken.contains(name) || exists("\(name).yaml") || exists("\(name).yml") {
            name = "\(definition.name)-\(number)"
            number += 1
        }

        let reserved = Set(reserved.map { $0.lowercased() })
        /// The file at `path` is, or can become, exactly `data`.
        func isFree(_ path: String, for data: Data) -> Bool {
            guard exists(path) else { return !reserved.contains(path.lowercased()) }
            return (try? Data(contentsOf: widgetsDirectory.appendingPathComponent(path))) == data
        }

        // The paths the widget names, as written, by the file of the package they mean.
        var written: [String: Set<String>] = [:]
        for path in definition.scriptPaths.union(definition.imagePaths.filter { !$0.contains("{{") }) {
            written[Self.withoutDot(path), default: []].insert(path)
        }

        var new: [String: Data] = [:]
        var renamed: [String: String] = [:]
        var kept: [String] = []
        var replacements: [String: String] = [:]
        for (path, data) in files.sorted(by: { $0.key < $1.key }) {
            var target = path
            if !isFree(path, for: data) {
                guard let names = written[path] else { kept.append(path); continue }
                let base = (path as NSString).deletingPathExtension
                let suffix = (path as NSString).pathExtension.isEmpty ? "" : ".\((path as NSString).pathExtension)"
                var n = 2
                repeat {
                    target = "\(base)-\(n)\(suffix)"
                    n += 1
                } while files[target] != nil || !isFree(target, for: data)
                renamed[path] = target
                for old in names { replacements[old] = "./\(target)" }
            }
            if !exists(target) { new[target] = data }
        }

        let text = try rewritten(name: name, paths: replacements)
        return PackageInstallPlan(name: name, widgetText: text, files: new, renamed: renamed, kept: kept)
    }

    /// Writes what `plan` says. Scripts are made executable; the widget file comes last, so the widget
    /// appears when everything it needs is there. If something fails, what was written is removed.
    /// - Returns: The new widget file.
    @discardableResult
    public static func install(_ plan: PackageInstallPlan, in widgetsDirectory: URL) throws -> URL {
        let fm = FileManager.default
        let widget = widgetsDirectory.appendingPathComponent("\(plan.name).yaml")
        var written: [URL] = []
        do {
            try fm.createDirectory(at: widgetsDirectory, withIntermediateDirectories: true)
            for (path, data) in plan.files.sorted(by: { $0.key < $1.key }) {
                let url = widgetsDirectory.appendingPathComponent(path)
                try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .withoutOverwriting)
                written.append(url)
                if path.hasPrefix("scripts/") {
                    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
                }
            }
            try Data(plan.widgetText.utf8).write(to: widget, options: .withoutOverwriting)
        } catch {
            for url in written { try? fm.removeItem(at: url) }
            throw error
        }
        return widget
    }

    static func withoutDot(_ path: String) -> String {
        var path = path
        while path.hasPrefix("./") { path.removeFirst(2) }
        return path
    }

    /// The widget file with another name and other paths, everything else left as written.
    private func rewritten(name: String, paths: [String: String]) throws -> String {
        guard name != definition.name || !paths.isEmpty else { return widgetText }
        var wanted = definition.replacingScriptPaths(paths)
        wanted.name = name
        wanted.layout = wanted.layout.transformed { node in
            guard case .image(var spec) = node.kind, let new = paths[spec.path] else { return }
            spec.path = new
            node.kind = .image(spec)
        }

        // Where each value to change starts.
        var changes: [(line: Int, column: Int, old: String, new: String)] = []
        func visit(_ node: Node, key: String?, isRoot: Bool) {
            if let mapping = node.mapping {
                for (childKey, value) in mapping {
                    let childName = childKey.scalar?.string
                    if isRoot, childName == "name", name != definition.name, let mark = value.mark {
                        changes.append((mark.line, mark.column, definition.name, name))
                    }
                    visit(value, key: childName, isRoot: false)
                }
            } else if let sequence = node.sequence {
                sequence.forEach { visit($0, key: nil, isRoot: false) }
            } else if let value = node.scalar?.string, let new = paths[value], let mark = node.mark,
                      ["script", "run_script", "path"].contains(key) {
                changes.append((mark.line, mark.column, value, new))
            }
        }
        if let root = try Yams.compose(yaml: widgetText) { visit(root, key: nil, isRoot: true) }

        var lines = widgetText.components(separatedBy: "\n")
        // From the end, so the columns before stay right. An alias can list one place twice.
        var done = Set<String>()
        for change in changes.sorted(by: { ($0.line, $0.column) > ($1.line, $1.column) })
        where done.insert("\(change.line):\(change.column)").inserted && change.line <= lines.count {
            let line = lines[change.line - 1]
            let scalars = line.unicodeScalars
            let start = scalars.index(scalars.startIndex, offsetBy: change.column - 1, limitedBy: scalars.endIndex)
                ?? scalars.endIndex
            guard let range = line.range(of: change.old, range: start..<line.endIndex) else { continue }
            lines[change.line - 1] = line.replacingCharacters(in: range, with: change.new)
        }
        let result = lines.joined(separator: "\n")
        guard (try? WidgetParser.parse(yaml: result)) == wanted else {
            throw WidgetPackageError.cannotRename
        }
        return result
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
