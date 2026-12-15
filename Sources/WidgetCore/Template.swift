import Foundation

/// A syntax problem in a `{{ }}` template.
public struct TemplateError: Error, Equatable, CustomStringConvertible, Sendable {
    public var message: String
    public var description: String { message }
    public init(_ message: String) { self.message = message }
}

/// A string with `{{ expression }}` placeholders.
///
/// The expression language is a small, closed subset: paths (`cpu.percent`, `items[0]`),
/// literals, comparisons, `&&`, `||`, `!`, `cond ? a : b` and filters (`value | round(1)`).
/// Nothing is evaluated as code: there are no assignments, calls or loops.
public struct Template: Equatable, Sendable {
    enum Segment: Equatable, Sendable {
        case literal(String)
        case expression(Expression)
    }

    let segments: [Segment]

    /// Whether the template has no placeholders.
    public var isStatic: Bool { !segments.contains { if case .expression = $0 { return true } else { return false } } }

    /// Parses a template, throwing on the first syntax error.
    public static func parse(_ source: String) throws -> Template {
        var segments: [Segment] = []
        var literal = ""
        let chars = Array(source)
        var i = 0
        while i < chars.count {
            if chars[i] == "{", i + 1 < chars.count, chars[i + 1] == "{" {
                var j = i + 2
                var quote: Character?
                var closed = false
                while j < chars.count {
                    let c = chars[j]
                    if let q = quote {
                        if c == "\\" { j += 1 } else if c == q { quote = nil }
                    } else if c == "'" || c == "\"" {
                        quote = c
                    } else if c == "}", j + 1 < chars.count, chars[j + 1] == "}" {
                        closed = true
                        break
                    }
                    j += 1
                }
                guard closed else { throw TemplateError("missing closing '}}'") }
                if !literal.isEmpty { segments.append(.literal(literal)); literal = "" }
                let body = String(chars[(i + 2)..<j])
                segments.append(.expression(try ExpressionParser.parse(body)))
                i = j + 2
            } else {
                literal.append(chars[i])
                i += 1
            }
        }
        if !literal.isEmpty { segments.append(.literal(literal)) }
        return Template(segments: segments)
    }

    /// The typed result: for a template that is a single `{{ expression }}` the value itself
    /// (`{{ !playing }}` gives a boolean), otherwise the rendered text.
    public func value(in context: TemplateValue) -> TemplateValue {
        if segments.count == 1, case .expression(let e) = segments[0] { return Evaluator.evaluate(e, context) }
        return .string(render(context))
    }

    /// Renders the template against `context`. Missing values render as empty text.
    public func render(_ context: TemplateValue) -> String {
        var out = ""
        for segment in segments {
            switch segment {
            case .literal(let s): out += s
            case .expression(let e): out += Evaluator.evaluate(e, context).displayString
            }
        }
        return out
    }
}

/// Parses and caches templates; falls back to the raw text when a template is invalid.
public final class TemplateResolver: @unchecked Sendable {
    private var cache: [String: Template?] = [:]
    private let lock = NSLock()

    public init() {}

    public func resolve(_ raw: String, context: TemplateValue) -> String {
        guard raw.contains("{{") else { return raw }
        lock.lock()
        let cached = cache[raw]
        lock.unlock()
        let template: Template?
        if let cached {
            template = cached
        } else {
            template = try? Template.parse(raw)
            lock.lock()
            cache[raw] = .some(template)
            lock.unlock()
        }
        return template?.render(context) ?? raw
    }
}

// MARK: - AST

enum BinaryOp: String, Sendable { case eq = "==", ne = "!=", lt = "<", le = "<=", gt = ">", ge = ">=", and = "&&", or = "||" }

indirect enum Expression: Equatable, Sendable {
    case literal(TemplateValue)
    case path([TemplateValue.PathComponent])
    case not(Expression)
    case binary(BinaryOp, Expression, Expression)
    case ternary(Expression, Expression, Expression)
    case filter(Expression, name: String, args: [Expression])
}

// MARK: - Lexer

private enum Token: Equatable {
    case number(Double)
    case string(String)
    case ident(String)
    case symbol(String)
    case end
}

private func lex(_ source: String) throws -> [Token] {
    let chars = Array(source)
    var tokens: [Token] = []
    var i = 0
    let twoChar = ["==", "!=", "<=", ">=", "&&", "||"]
    while i < chars.count {
        let c = chars[i]
        if c.isWhitespace { i += 1; continue }
        if c == "'" || c == "\"" {
            var value = ""
            var j = i + 1
            var closed = false
            while j < chars.count {
                if chars[j] == "\\", j + 1 < chars.count {
                    let next = chars[j + 1]
                    value.append(next == "n" ? "\n" : next)
                    j += 2
                } else if chars[j] == c {
                    closed = true
                    break
                } else {
                    value.append(chars[j])
                    j += 1
                }
            }
            guard closed else { throw TemplateError("unterminated string") }
            tokens.append(.string(value))
            i = j + 1
        } else if c.isNumber || (c == "-" && i + 1 < chars.count && chars[i + 1].isNumber) {
            var j = i + 1
            while j < chars.count, chars[j].isNumber || (chars[j] == "." && j + 1 < chars.count && chars[j + 1].isNumber) { j += 1 }
            guard let n = Double(String(chars[i..<j])) else { throw TemplateError("invalid number") }
            tokens.append(.number(n))
            i = j
        } else if c.isLetter || c == "_" {
            var j = i + 1
            while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j += 1 }
            tokens.append(.ident(String(chars[i..<j])))
            i = j
        } else if i + 1 < chars.count, twoChar.contains(String(chars[i...(i + 1)])) {
            tokens.append(.symbol(String(chars[i...(i + 1)])))
            i += 2
        } else if "<>.[](),?:!|".contains(c) {
            tokens.append(.symbol(String(c)))
            i += 1
        } else {
            throw TemplateError("unexpected character '\(c)'")
        }
    }
    tokens.append(.end)
    return tokens
}

// MARK: - Parser

enum ExpressionParser {
    /// Filter name → allowed argument counts.
    static let filters: [String: ClosedRange<Int>] = [
        "round": 0...1, "int": 0...0, "default": 1...1, "date": 1...2,
        "upper": 0...0, "lower": 0...0, "trim": 0...0, "truncate": 1...1, "times": 1...1,
    ]

    static func parse(_ source: String) throws -> Expression {
        var parser = Impl(tokens: try lex(source))
        guard parser.peek != .end else { throw TemplateError("empty expression") }
        let expression = try parser.pipeline()
        guard parser.peek == .end else { throw TemplateError("unexpected \(describe(parser.peek))") }
        return expression
    }

    fileprivate static func describe(_ t: Token) -> String {
        switch t {
        case .number(let n): return "number \(TemplateValue.format(n))"
        case .string(let s): return "string '\(s)'"
        case .ident(let s): return "'\(s)'"
        case .symbol(let s): return "'\(s)'"
        case .end: return "end of expression"
        }
    }

    private struct Impl {
        var tokens: [Token]
        var index = 0

        var peek: Token { tokens[index] }
        mutating func advance() { if index < tokens.count - 1 { index += 1 } }

        mutating func accept(_ symbol: String) -> Bool {
            if peek == .symbol(symbol) { advance(); return true }
            return false
        }

        mutating func expect(_ symbol: String) throws {
            guard accept(symbol) else { throw TemplateError("expected '\(symbol)' but found \(describe(peek))") }
        }

        mutating func pipeline() throws -> Expression {
            var e = try ternary()
            while accept("|") {
                guard case .ident(let name) = peek else { throw TemplateError("expected a filter name after '|'") }
                advance()
                guard let arity = ExpressionParser.filters[name] else {
                    throw TemplateError("unknown filter '\(name)' (available: \(ExpressionParser.filters.keys.sorted().joined(separator: ", ")))")
                }
                var args: [Expression] = []
                if accept("(") {
                    if !accept(")") {
                        repeat { args.append(try ternary()) } while accept(",")
                        try expect(")")
                    }
                }
                guard arity.contains(args.count) else {
                    throw TemplateError("filter '\(name)' takes \(arity.lowerBound == arity.upperBound ? "\(arity.lowerBound)" : "\(arity.lowerBound) to \(arity.upperBound)") argument(s)")
                }
                if name == "date", args.count == 2, case .literal(.string(let zone)) = args[1], TimeZone(identifier: zone) == nil {
                    throw TemplateError("unknown time zone '\(zone)' (use a name like Europe/Rome)")
                }
                e = .filter(e, name: name, args: args)
            }
            return e
        }

        mutating func ternary() throws -> Expression {
            let condition = try or()
            guard accept("?") else { return condition }
            let a = try ternary()
            try expect(":")
            let b = try ternary()
            return .ternary(condition, a, b)
        }

        mutating func or() throws -> Expression {
            var l = try and()
            while accept("||") { l = .binary(.or, l, try and()) }
            return l
        }

        mutating func and() throws -> Expression {
            var l = try comparison()
            while accept("&&") { l = .binary(.and, l, try comparison()) }
            return l
        }

        mutating func comparison() throws -> Expression {
            let l = try unary()
            for op in ["==", "!=", "<=", ">=", "<", ">"] where accept(op) {
                return .binary(BinaryOp(rawValue: op) ?? .eq, l, try unary())
            }
            return l
        }

        mutating func unary() throws -> Expression {
            if accept("!") { return .not(try unary()) }
            return try primary()
        }

        mutating func primary() throws -> Expression {
            switch peek {
            case .number(let n): advance(); return .literal(.number(n))
            case .string(let s): advance(); return .literal(.string(s))
            case .ident(let name):
                advance()
                switch name {
                case "true": return .literal(.bool(true))
                case "false": return .literal(.bool(false))
                case "null": return .literal(.null)
                default: return .path(try pathTail(first: name))
                }
            case .symbol("("):
                advance()
                let e = try pipeline()
                try expect(")")
                return e
            default:
                throw TemplateError("unexpected \(describe(peek))")
            }
        }

        mutating func pathTail(first: String) throws -> [TemplateValue.PathComponent] {
            var path: [TemplateValue.PathComponent] = [.key(first)]
            while true {
                if accept(".") {
                    guard case .ident(let key) = peek else { throw TemplateError("expected a name after '.'") }
                    advance()
                    path.append(.key(key))
                } else if accept("[") {
                    switch peek {
                    case .number(let n) where n >= 0 && n == n.rounded():
                        advance(); path.append(.index(Int(n)))
                    case .string(let s):
                        advance(); path.append(.key(s))
                    default:
                        throw TemplateError("expected a non-negative index or a quoted key inside '[ ]'")
                    }
                    try expect("]")
                } else {
                    return path
                }
            }
        }
    }
}

// MARK: - Evaluator

enum Evaluator {
    static func evaluate(_ e: Expression, _ ctx: TemplateValue) -> TemplateValue {
        switch e {
        case .literal(let v): return v
        case .path(let p): return ctx.lookup(p)
        case .not(let inner): return .bool(!evaluate(inner, ctx).isTruthy)
        case .ternary(let c, let a, let b): return evaluate(c, ctx).isTruthy ? evaluate(a, ctx) : evaluate(b, ctx)
        case .binary(let op, let l, let r):
            let lv = evaluate(l, ctx)
            switch op {
            case .and: return lv.isTruthy ? evaluate(r, ctx) : lv
            case .or: return lv.isTruthy ? lv : evaluate(r, ctx)
            default: return .bool(compare(op, lv, evaluate(r, ctx)))
            }
        case .filter(let input, let name, let args):
            return applyFilter(name, evaluate(input, ctx), args.map { evaluate($0, ctx) })
        }
    }

    private static func compare(_ op: BinaryOp, _ a: TemplateValue, _ b: TemplateValue) -> Bool {
        if let x = a.asNumber, let y = b.asNumber {
            switch op {
            case .eq: return x == y
            case .ne: return x != y
            case .lt: return x < y
            case .le: return x <= y
            case .gt: return x > y
            default: return x >= y
            }
        }
        if case .string(let x) = a, case .string(let y) = b {
            switch op {
            case .eq: return x == y
            case .ne: return x != y
            case .lt: return x < y
            case .le: return x <= y
            case .gt: return x > y
            default: return x >= y
            }
        }
        switch op {
        case .eq: return a == b
        case .ne: return a != b
        default: return false
        }
    }

    private static func applyFilter(_ name: String, _ v: TemplateValue, _ args: [TemplateValue]) -> TemplateValue {
        switch name {
        case "round":
            guard let n = v.asNumber else { return v }
            let digits = max(0, min(10, Int(args.first?.asNumber ?? 0)))
            let factor = pow(10.0, Double(digits))
            let rounded = (n * factor).rounded(.toNearestOrAwayFromZero) / factor
            return .string(String(format: "%.\(digits)f", rounded))
        case "int":
            guard let n = v.asNumber else { return v }
            return .number(n.rounded(.towardZero))
        case "default":
            switch v {
            case .null: return args[0]
            case .string(let s) where s.isEmpty: return args[0]
            default: return v
            }
        case "date":
            guard let date = date(from: v) else { return .string("") }
            let zone = args.count > 1 ? TimeZone(identifier: args[1].displayString) ?? .current : .current
            return .string(DateFormats.string(from: date, format: args[0].displayString, zone: zone))
        case "times":
            guard let n = v.asNumber, let factor = args.first?.asNumber else { return v }
            return .number(n * factor)
        case "upper": return .string(v.displayString.uppercased())
        case "lower": return .string(v.displayString.lowercased())
        case "trim": return .string(v.displayString.trimmingCharacters(in: .whitespacesAndNewlines))
        case "truncate":
            let limit = max(0, Int(args[0].asNumber ?? 0))
            let s = v.displayString
            return .string(s.count > limit ? String(s.prefix(limit)) + "…" : s)
        default: return v
        }
    }

    /// Unix timestamps (seconds, or milliseconds when very large) and ISO 8601 strings.
    private static func date(from v: TemplateValue) -> Date? {
        if let n = v.asNumber {
            return Date(timeIntervalSince1970: n > 1e11 ? n / 1000 : n)
        }
        if case .string(let s) = v {
            let withFraction = ISO8601DateFormatter()
            withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return ISO8601DateFormatter().date(from: s) ?? withFraction.date(from: s)
        }
        return nil
    }
}

/// Date formatters, kept because making one costs far more than using it and a clock asks every second.
private enum DateFormats {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: DateFormatter] = [:]

    static func string(from date: Date, format: String, zone: TimeZone) -> String {
        let key = "\(zone.identifier)|\(format)"
        lock.lock()
        defer { lock.unlock() }
        if let formatter = cache[key] { return formatter.string(from: date) }
        if cache.count > 64 { cache.removeAll() }
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.timeZone = zone
        cache[key] = formatter
        return formatter.string(from: date)
    }
}
