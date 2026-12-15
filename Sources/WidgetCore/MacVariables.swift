import Foundation

/// Values the engine itself keeps up to date for templates, under the name `mac`, so a widget that only
/// needs them needs no script: `{{ mac.time | date('HH:mm') }}`.
///
/// The set is closed. Every variable is read-only, needs no permission and does no polling of its own:
/// the engine refreshes one only while a loaded widget refers to it. A script cannot use the name `mac`
/// for its own data.
public enum MacVariable: String, CaseIterable, Sendable {
    /// The current time as Unix seconds, changing once a minute (on the minute). For `date` and `times`.
    case time
    /// The hour of the day, 0 to 23, in the Mac's time zone, changing once an hour (handy for a greeting).
    case hour
    /// The current time as Unix seconds, changing once a second. Costs a redraw a second: use `time`
    /// unless the seconds are shown.
    case timeSeconds = "time_seconds"

    /// The name the templates use for the whole group.
    public static let namespace = "mac"

    /// How it is written in a template.
    public var path: String { "\(Self.namespace).\(rawValue)" }
}

// MARK: - What the app tells people about each variable

/// A ready-to-paste template that uses a variable.
public struct MacVariableExample: Equatable, Identifiable, Sendable {
    public let title: String
    public let template: String
    public var id: String { template }
}

extension MacVariable: Identifiable {
    public var id: String { rawValue }

    /// The template that gives the variable itself.
    public var template: String { "{{ \(path) }}" }

    public var title: String {
        switch self {
        case .time: return L("Time and date")
        case .hour: return L("Hour of the day")
        case .timeSeconds: return L("Time, second by second")
        }
    }

    public var summary: String {
        switch self {
        case .time: return L("The current time. Format it with the date filter to show the time, the date, the weekday, or the time in another city.")
        case .hour: return L("The hour, from 0 to 23. Good for greetings, or for showing something only by day or by night.")
        case .timeSeconds: return L("The current time, changing every second. Use it only when the seconds are shown.")
        }
    }

    /// How often it changes, in words.
    public var changes: String {
        switch self {
        case .time: return L("Changes once a minute")
        case .hour: return L("Changes once an hour")
        case .timeSeconds: return L("Changes every second")
        }
    }

    /// Whether using it costs almost nothing. The ones that redraw a widget every second do not.
    public var isCheap: Bool { self != .timeSeconds }

    public var symbol: String {
        switch self {
        case .time: return "clock"
        case .hour: return "sun.horizon"
        case .timeSeconds: return "stopwatch"
        }
    }

    public var examples: [MacVariableExample] {
        func example(_ title: String, _ expression: String) -> MacVariableExample {
            MacVariableExample(title: title, template: "{{ \(expression) }}")
        }
        switch self {
        case .time:
            return [example(L("Time"), "mac.time | date('HH:mm')"),
                    example(L("Date"), "mac.time | date('EEEE d MMMM')"),
                    example(L("12-hour time"), "mac.time | date('h:mm a')"),
                    example(L("Time in another city"), "mac.time | date('HH:mm', 'Europe/London')")]
        case .hour:
            return [example(L("Greeting"), "mac.hour < 12 ? 'Good morning' : mac.hour < 18 ? 'Good afternoon' : 'Good evening'"),
                    example(L("Day or night"), "mac.hour >= 7 && mac.hour < 20 ? 'Day' : 'Night'")]
        case .timeSeconds:
            return [example(L("Time with seconds"), "mac.time_seconds | date('HH:mm:ss')")]
        }
    }

    /// The values of `variables` at `date`, as the templates see them.
    public static func values(at date: Date, for variables: Set<MacVariable>) -> [String: TemplateValue] {
        let seconds = floor(date.timeIntervalSince1970)
        var out: [String: TemplateValue] = [:]
        if variables.contains(.time) { out[MacVariable.time.rawValue] = .number((seconds / 60).rounded(.down) * 60) }
        if variables.contains(.hour) { out[MacVariable.hour.rawValue] = .number(Double(Calendar.current.component(.hour, from: date))) }
        if variables.contains(.timeSeconds) { out[MacVariable.timeSeconds.rawValue] = .number(seconds) }
        return out
    }

    /// What `template` shows at `date`: the same text a widget would, for the window that lists the variables.
    public static func preview(_ template: String, at date: Date) -> String {
        let values = values(at: date, for: Set(MacVariable.allCases))
        let context = TemplateValue.object([MacVariable.namespace: .object(values)])
        return (try? Template.parse(template))?.render(context) ?? ""
    }
}

extension Template {
    /// Every variable path the template reads, as written (`cpu.percent`, `mac.time`), ignoring `[n]` steps.
    var referencedPaths: [[String]] {
        var found: [[String]] = []
        func visit(_ e: Expression) {
            switch e {
            case .literal: break
            case .path(let components):
                var names: [String] = []
                for component in components {
                    guard case .key(let k) = component else { break }
                    names.append(k)
                }
                found.append(names)
            case .not(let inner): visit(inner)
            case .binary(_, let a, let b): visit(a); visit(b)
            case .ternary(let c, let a, let b): visit(c); visit(a); visit(b)
            case .filter(let inner, _, let args): visit(inner); args.forEach(visit)
            }
        }
        for case .expression(let e) in segments { visit(e) }
        return found
    }

    /// The `mac` variables the template uses, and the names after `mac.` that are not variables.
    static func macVariables(in source: String) -> (known: Set<MacVariable>, unknown: [String]) {
        guard source.contains("mac"), let template = try? Template.parse(source) else { return ([], []) }
        var known = Set<MacVariable>(), unknown: [String] = []
        for path in template.referencedPaths where path.first == MacVariable.namespace {
            if path.count >= 2, let variable = MacVariable(rawValue: path[1]) { known.insert(variable) }
            else { unknown.append(path.dropFirst().first ?? "") }
        }
        return (known, unknown)
    }
}

extension LayoutNode {
    /// Every template string the node and everything inside it contains (colors, values, paths, `visible`…).
    public var templates: [String] {
        var out: [String] = []
        func add(_ s: String?) { if let s, s.contains("{{") { out.append(s) } }
        func add(_ c: ColorValue?) { if case .template(let t)? = c { out.append(t) } }
        add(style.visible)
        add(style.rotate?.angle)
        add(style.background?.color)
        style.background?.gradient?.colors.forEach { add($0) }
        add(style.shadow?.color)
        switch kind {
        case .vstack(let s), .hstack(let s): out += s.children.flatMap(\.templates)
        case .zstack(let s): out += s.children.flatMap(\.templates)
        case .list(let s): add(s.items); out += s.item.templates
        case .text(let s): add(s.value); add(s.color)
        case .icon(let s): add(s.name); add(s.color)
        case .bar(let s): add(s.value); add(s.color)
        case .gauge(let s): add(s.value); add(s.label); add(s.color)
        case .image(let s): add(s.path)
        case .button(let s):
            add(s.label); add(s.icon); add(s.color)
            if case .openURL(let url) = s.action { add(url) }
        case .sparkline(let s): add(s.value); add(s.values); add(s.color)
        case .shape(let s): add(s.fill); add(s.stroke)
        case .field, .folder, .console, .spacer: break
        }
        return out
    }

    /// The `mac` variables anything in the layout reads, which the engine must then keep fresh.
    public var macVariables: Set<MacVariable> {
        templates.reduce(into: Set<MacVariable>()) { $0.formUnion(Template.macVariables(in: $1).known) }
    }
}
