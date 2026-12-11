import Foundation

/// A JSON-like value that templates read from.
public enum TemplateValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([TemplateValue])
    case object([String: TemplateValue])

    /// Builds a value from the output of `JSONSerialization`.
    public init(json any: Any) {
        switch any {
        case is NSNull:
            self = .null
        case let n as NSNumber:
            self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : .number(n.doubleValue)
        case let s as String:
            self = .string(s)
        case let a as [Any]:
            self = .array(a.map { TemplateValue(json: $0) })
        case let d as [String: Any]:
            self = .object(d.mapValues { TemplateValue(json: $0) })
        default:
            self = .null
        }
    }

    /// Whether the value counts as true in `&&`, `||` and `?:`.
    public var isTruthy: Bool {
        switch self {
        case .null: return false
        case .bool(let b): return b
        case .number(let n): return n != 0
        case .string(let s): return !s.isEmpty
        case .array(let a): return !a.isEmpty
        case .object(let o): return !o.isEmpty
        }
    }

    /// Numeric value, also for strings such as `"37"` (shell scripts often print numbers as text).
    public var asNumber: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s):
            guard let n = Double(s.trimmingCharacters(in: .whitespaces)), n.isFinite else { return nil }
            return n
        default: return nil
        }
    }

    /// Text shown when the value is interpolated into a string.
    public var displayString: String {
        switch self {
        case .null: return ""
        case .bool(let b): return b ? "true" : "false"
        case .number(let n): return Self.format(n)
        case .string(let s): return s
        case .array(let a): return a.map(\.displayString).joined(separator: ", ")
        case .object: return "[object]"
        }
    }

    static func format(_ n: Double) -> String {
        guard n.isFinite else { return "" }
        if n == n.rounded(), abs(n) < 1e15 { return String(Int64(n)) }
        var s = String(format: "%.6f", n)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// This object with extra names added (an entry of a `list` sees `item`, `index` and `number`).
    /// Anything that is not an object has no names to keep.
    public func adding(_ extra: [String: TemplateValue]) -> TemplateValue {
        var merged: [String: TemplateValue] = [:]
        if case .object(let o) = self { merged = o }
        for (key, value) in extra { merged[key] = value }
        return .object(merged)
    }

    /// What a `list` shows: the first `limit` entries when this is a list, nothing otherwise.
    public func listEntries(limit: Int) -> [TemplateValue] {
        guard case .array(let all) = self else { return [] }
        return Array(all.prefix(limit))
    }

    /// The numbers in a list, skipping anything that is not a number (what a `sparkline` draws).
    public var numbers: [Double] {
        guard case .array(let all) = self else { return [] }
        return all.compactMap(\.asNumber)
    }

    enum PathComponent: Equatable, Sendable {
        case key(String)
        case index(Int)
    }

    func lookup(_ path: [PathComponent]) -> TemplateValue {
        var current = self
        for component in path {
            switch (component, current) {
            case (.key(let k), .object(let o)):
                guard let next = o[k] else { return .null }
                current = next
            case (.index(let i), .array(let a)):
                guard a.indices.contains(i) else { return .null }
                current = a[i]
            default:
                return .null
            }
        }
        return current
    }
}

/// Why a script's output could not be turned into data.
public enum OutputParseError: Error, Equatable, LocalizedError {
    case empty
    case invalidJSON(String)
    case noKeys

    public var errorDescription: String? {
        switch self {
        case .empty: return "the script printed nothing (expected JSON or name=value lines)"
        case .invalidJSON(let detail): return "the script did not print valid JSON: \(detail)"
        case .noKeys: return "the script printed no name=value line"
        }
    }
}

/// Turns script output into the data templates see.
///
/// - `auto`: `json` when the output starts with `{` or `[` or is a lone JSON value, otherwise `keys`.
/// - `json`: the JSON object itself (a non-object root is wrapped as `{ "value": … }`).
/// - `keys`: one `name=value` per line. `a.b=1` puts `b` inside `a`; other lines are ignored.
/// - `text`: `{ "text": "<output>" }`.
/// - `lines`: `{ "lines": [...], "text": "<output>" }`.
public enum OutputParser {
    public static func parse(_ data: Data, format: SourceFormat) throws -> TemplateValue {
        switch format {
        case .auto:
            return try parse(data, format: resolve(data))
        case .json:
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw OutputParseError.empty }
            do {
                let any = try JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])
                let value = TemplateValue(json: any)
                if case .object = value { return value }
                return .object(["value": value])
            } catch {
                let detail = (error as NSError).userInfo["NSDebugDescription"] as? String ?? error.localizedDescription
                throw OutputParseError.invalidJSON(detail)
            }
        case .keys:
            let pairs = String(decoding: data, as: UTF8.self).components(separatedBy: .newlines).compactMap(pair)
            guard !pairs.isEmpty else { throw OutputParseError.noKeys }
            return pairs.reduce(.object([:])) { set($1.value, at: $1.path[...], in: $0) }
        case .text:
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return .object(["text": .string(text)])
        case .lines:
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let lines = text.isEmpty ? [] : text.components(separatedBy: .newlines)
            return .object(["lines": .array(lines.map { .string($0) }), "text": .string(text)])
        }
    }

    /// What `auto` reads the output as. It depends only on the output, so a script that prints
    /// `name=value` lines does not turn into something else on a day it prints one odd line.
    private static func resolve(_ data: Data) -> SourceFormat {
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first else { return .json }
        // Broken JSON is still meant as JSON, so that its error is shown.
        if first == "{" || first == "[" { return .json }
        if text.components(separatedBy: .newlines).contains(where: { pair($0) != nil }) { return .keys }
        let isJSONValue = (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) != nil
        return isJSONValue ? .json : .keys
    }

    /// A `name=value` line, split at the first `=`. `nil` for any other line.
    private static func pair(_ line: String) -> (path: [String], value: TemplateValue)? {
        guard let equals = line.firstIndex(of: "=") else { return nil }
        let name = line[..<equals].trimmingCharacters(in: .whitespaces)
        guard name.range(of: "^[A-Za-z_][A-Za-z0-9_]*(\\.[A-Za-z_][A-Za-z0-9_]*)*$", options: .regularExpression) != nil
        else { return nil }
        let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        // Text would count as true even when it says "false". Numbers work as text.
        let typed: TemplateValue = value == "true" ? .bool(true) : value == "false" ? .bool(false) : .string(value)
        return (name.components(separatedBy: "."), typed)
    }

    private static func set(_ value: TemplateValue, at path: ArraySlice<String>, in target: TemplateValue) -> TemplateValue {
        guard let key = path.first else { return value }
        var object: [String: TemplateValue] = [:]
        if case .object(let existing) = target { object = existing }
        object[key] = set(value, at: path.dropFirst(), in: object[key] ?? .null)
        return .object(object)
    }
}
