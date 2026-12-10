import Foundation

/// Changes only the `width` and `height` of a widget's outermost element, keeping the file's comments
/// and layout, for when a widget is resized on the desktop.
public enum SizeRewriter {
    /// - Parameters:
    ///   - width: The new fixed width, or `nil` to fit the content.
    ///   - height: The new fixed height, or `nil` to fit the content.
    /// - Returns: `yaml` with the new size.
    /// - Throws: ``WidgetError`` if the file is not valid, or is written in a way where changing the
    ///   size alone is not possible.
    public static func rewrite(_ yaml: String, width: Double?, height: Double?, file: String? = nil) throws -> String {
        var wanted = try WidgetParser.parse(yaml: yaml, file: file)
        wanted.layout.style.width = width
        wanted.layout.style.height = height

        func number(_ n: Double) -> String { n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n) }
        let sizes: [(key: String, value: String?)] = [("width", width.map(number)), ("height", height.map(number))]
        var lines = yaml.components(separatedBy: "\n")
        let failure = WidgetError(file: file, message: "cannot change the size in this file automatically; edit it by hand")

        guard let start = lines.firstIndex(where: { $0.hasPrefix("layout:") }) else { throw failure }
        let rest = lines[start].dropFirst("layout:".count).trimmingCharacters(in: .whitespaces)
        if rest.hasPrefix("{") {
            let head = lines[..<start].joined(separator: "\n")
            let tail = lines[start...].joined(separator: "\n")
            guard let changed = rewriteBraces(tail, sizes: sizes) else { throw failure }
            lines = (start == 0 ? changed : head + "\n" + changed).components(separatedBy: "\n")
        } else {
            guard rest.isEmpty || rest.hasPrefix("#") else { throw failure }
            rewriteBlock(&lines, after: start, sizes: sizes)
        }

        let result = lines.joined(separator: "\n")
        guard (try? WidgetParser.parse(yaml: result)) == wanted else { throw failure }
        return result
    }

    /// `layout:` followed by indented lines.
    private static func rewriteBlock(_ lines: inout [String], after start: Int, sizes: [(key: String, value: String?)]) {
        func indent(_ line: String) -> Int { line.prefix { $0 == " " }.count }
        func isContent(_ line: String) -> Bool {
            let text = line.trimmingCharacters(in: .whitespaces)
            return !text.isEmpty && !text.hasPrefix("#")
        }
        guard let first = lines.indices.dropFirst(start + 1).first(where: { isContent(lines[$0]) }) else { return }
        let depth = indent(lines[first])
        let end = lines.indices.dropFirst(start + 1).first { isContent(lines[$0]) && indent(lines[$0]) < depth } ?? lines.count
        /// The line of one of the outermost element's own keys.
        func index(of key: String, before end: Int) -> Int? {
            lines.indices[(start + 1)..<end].first {
                indent(lines[$0]) == depth && lines[$0].dropFirst(depth).hasPrefix("\(key):")
            }
        }
        var length = end
        var missing: [String] = []
        for (key, value) in sizes {
            if let line = index(of: key, before: length) {
                if let value {
                    let comment = lines[line].range(of: " #").map { " " + String(lines[line][$0.lowerBound...]) } ?? ""
                    lines[line] = String(repeating: " ", count: depth) + "\(key): \(value)" + comment
                } else {
                    lines.remove(at: line)
                    length -= 1
                }
            } else if let value {
                missing.append(String(repeating: " ", count: depth) + "\(key): \(value)")
            }
        }
        let type = index(of: "type", before: length)
        lines.insert(contentsOf: missing, at: type.map { $0 + 1 } ?? start + 1)
    }

    /// `layout: { … }`, on one line or several.
    private static func rewriteBraces(_ text: String, sizes: [(key: String, value: String?)]) -> String? {
        guard let open = text.firstIndex(of: "{") else { return nil }
        // Split what is between the outermost braces at its own commas.
        var entries: [String] = []
        var current = ""
        var depth = 0
        var quote: Character?
        var close: String.Index?
        var index = text.index(after: open)
        while index < text.endIndex {
            let c = text[index]
            if let open = quote {
                if c == open { quote = nil }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "{" || c == "[" {
                depth += 1
            } else if c == "}" || c == "]" {
                if depth == 0 { close = index; break }
                depth -= 1
            } else if c == ",", depth == 0 {
                entries.append(current)
                current = ""
                index = text.index(after: index)
                continue
            }
            current.append(c)
            index = text.index(after: index)
        }
        guard let close else { return nil }
        entries.append(current)

        for (key, value) in sizes {
            let at = entries.firstIndex { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("\(key):") }
            switch (at, value) {
            case (let at?, let value?):
                let leading = String(entries[at].prefix { $0.isWhitespace })
                let trailing = String(entries[at].reversed().prefix { $0.isWhitespace }.reversed())
                entries[at] = leading + "\(key): \(value)" + trailing
            case (let at?, nil):
                let removed = entries.remove(at: at)
                // The space before the closing brace went with the last entry.
                if at == entries.count, removed.hasSuffix(" "), !entries.isEmpty { entries[at - 1] += " " }
            case (nil, let value?):
                // After the type, which is usually first.
                entries.insert(" \(key): \(value)", at: min(1, entries.count))
            case (nil, nil):
                break
            }
        }
        return String(text[...open]) + entries.joined(separator: ",") + String(text[close...])
    }
}
