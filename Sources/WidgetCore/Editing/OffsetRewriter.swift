import Foundation

/// Changes only the `offset` (and, when it moves to another part of the screen, the `position`) of a
/// widget file, keeping its comments and layout, for when a widget is dragged to a new place.
public enum OffsetRewriter {
    /// - Returns: `yaml` with the new offset.
    /// - Throws: ``WidgetError`` if the file is not valid, or is written in a way where changing the
    ///   offset alone is not possible.
    public static func rewrite(_ yaml: String, position: WidgetAnchor? = nil, offset: Offset,
                               file: String? = nil) throws -> String {
        var wanted = try WidgetParser.parse(yaml: yaml, file: file)
        wanted.offset = offset
        if let position { wanted.position = position }

        func number(_ n: Double) -> String { n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n) }
        let new = "offset: {x: \(number(offset.x)), y: \(number(offset.y))}"
        var lines = yaml.components(separatedBy: "\n")

        func index(of key: String) -> Int? {
            lines.firstIndex { line in
                line.hasPrefix(key) && line.dropFirst(key.count).drop(while: { $0 == " " }).first == ":"
            }
        }
        if let position {
            if let at = index(of: "position") {
                // Keeps a comment after the value.
                let comment = lines[at].range(of: " #").map { " " + String(lines[at][$0.lowerBound...]) } ?? ""
                lines[at] = "position: \(position.rawValue)" + comment
            } else if position != .topLeft {
                lines.insert("position: \(position.rawValue)", at: index(of: "name").map { $0 + 1 } ?? 0)
            }
        }
        if let start = index(of: "offset") {
            // An offset can continue on indented lines.
            var end = start + 1
            while end < lines.count, let first = lines[end].first, first == " " || first == "\t" { end += 1 }
            let comment = lines[start].range(of: " #").map { " " + String(lines[start][$0.lowerBound...]) } ?? ""
            lines.replaceSubrange(start..<end, with: offset == .zero ? [] : [new + comment])
        } else if offset != .zero {
            let after = index(of: "position") ?? index(of: "name")
            lines.insert(new, at: after.map { $0 + 1 } ?? 0)
        }

        let result = lines.joined(separator: "\n")
        guard (try? WidgetParser.parse(yaml: result)) == wanted else {
            throw WidgetError(file: file, message: "cannot change the offset in this file automatically; edit it by hand")
        }
        return result
    }
}
