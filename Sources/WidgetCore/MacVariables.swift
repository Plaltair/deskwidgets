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
    /// The battery: `present`, `level` (0–100), `charging` and `plugged_in`. Changes when the charge does.
    case battery
    /// `light` or `dark`, as the Mac shows it now. Changes when the look of the Mac does.
    case appearance
    /// Whether Low Power Mode is on. Changes when it is switched.
    case lowPower = "low_power"
    /// The output sound: `volume` (0–100) and `muted`. Changes when either does.
    case sound
    /// The network: `online` and `kind` (`wifi`, `wired`, `cellular`, `other` or `none`). Changes when the connection does.
    /// It says nothing about which network, so it needs no permission.
    case network
    /// How hard the Mac works to stay cool: `nominal`, `fair`, `serious` or `critical`. Changes when it does.
    case thermal

    /// The name the templates use for the whole group.
    public static let namespace = "mac"

    /// How it is written in a template.
    public var path: String { "\(Self.namespace).\(rawValue)" }

    /// The time ones, which the shared clock keeps; the others are kept by what the Mac tells us (`MacSystem`).
    public var isTime: Bool { self == .time || self == .hour || self == .timeSeconds }
    public static let timeVariables: Set<MacVariable> = [.time, .hour, .timeSeconds]

    /// The names after the variable (`mac.battery.level`), for the ones that hold several values.
    public var fields: [String] {
        switch self {
        case .battery: return ["present", "level", "charging", "plugged_in"]
        case .sound: return ["volume", "muted"]
        case .network: return ["online", "kind"]
        default: return []
        }
    }

    /// Every way to write a variable, for messages: `mac.time`, `mac.battery.level`…
    public static var allPaths: [String] {
        allCases.flatMap { variable in variable.fields.isEmpty ? [variable.path] : variable.fields.map { "\(variable.path).\($0)" } }
    }
}

// MARK: - What the app tells people about each variable

/// A ready-to-paste template that uses a variable.
public struct MacVariableExample: Equatable, Identifiable, Sendable {
    public let title: String
    public let template: String
    /// Whether it is meant for a text (the editor's *Insert a value* offers only these); the others are for a color or an icon.
    public let forText: Bool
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
        case .battery: return L("Battery")
        case .appearance: return L("Light or dark")
        case .lowPower: return L("Low Power Mode")
        case .sound: return L("Sound")
        case .network: return L("Network")
        case .thermal: return L("Temperature state")
        }
    }

    public var summary: String {
        switch self {
        case .time: return L("The current time. Format it with the date filter to show the time, the date, the weekday, or the time in another city.")
        case .hour: return L("The hour, from 0 to 23. Good for greetings, or for showing something only by day or by night.")
        case .timeSeconds: return L("The current time, changing every second. Use it only when the seconds are shown.")
        case .battery: return L("Charge level, whether it is charging and whether the charger is plugged in. A Mac with no battery says present is false.")
        case .appearance: return L("Whether the Mac is in light or dark mode: change a widget's colors or icon with it.")
        case .lowPower: return L("True while Low Power Mode is on. Show a small warning, or nothing at all.")
        case .sound: return L("The volume of the sound output, from 0 to 100, and whether it is muted.")
        case .network: return L("Whether the Mac is online, and how: Wi-Fi, a cable or a mobile connection. It does not say which network.")
        case .thermal: return L("How hot the Mac runs: nominal, fair, serious or critical. Show a warning when it is not nominal.")
        }
    }

    /// How often it changes, in words.
    public var changes: String {
        switch self {
        case .time: return L("Changes once a minute")
        case .hour: return L("Changes once an hour")
        case .timeSeconds: return L("Changes every second")
        case .battery: return L("Changes when the charge does")
        case .appearance: return L("Changes when the Mac's look does")
        case .lowPower: return L("Changes when it is switched")
        case .sound: return L("Changes when the volume does")
        case .network: return L("Changes when the connection does")
        case .thermal: return L("Changes when the Mac heats up or cools down")
        }
    }

    /// Whether using it costs almost nothing. The ones that redraw a widget every second do not.
    public var isCheap: Bool { self != .timeSeconds }

    public var symbol: String {
        switch self {
        case .time: return "clock"
        case .hour: return "sun.horizon"
        case .timeSeconds: return "stopwatch"
        case .battery: return "battery.75"
        case .appearance: return "circle.lefthalf.filled"
        case .lowPower: return "leaf"
        case .sound: return "speaker.wave.2"
        case .network: return "wifi"
        case .thermal: return "thermometer.medium"
        }
    }

    public var examples: [MacVariableExample] {
        func example(_ title: String, _ expression: String, forText: Bool = true) -> MacVariableExample {
            MacVariableExample(title: title, template: "{{ \(expression) }}", forText: forText)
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
        case .battery:
            return [example(L("Charge"), "mac.battery.level | round(0)"),
                    example(L("Charging or not"), "mac.battery.charging ? 'Charging' : 'On battery'"),
                    example(L("Red when low (for a color)"), "mac.battery.level < 20 ? '#FF453A' : 'white'", forText: false),
                    example(L("Icon by level (for an icon)"), "mac.battery.level > 60 ? 'battery.100' : mac.battery.level > 25 ? 'battery.50' : 'battery.0'", forText: false)]
        case .appearance:
            return [example(L("Light or dark"), "mac.appearance"),
                    example(L("Text color that fits (for a color)"), "mac.appearance == 'dark' ? 'white' : 'black'", forText: false)]
        case .lowPower:
            return [example(L("Warning (empty when off, so it can hide a text)"), "mac.low_power ? 'Low Power Mode' : ''")]
        case .sound:
            return [example(L("Volume"), "mac.sound.volume | round(0)"),
                    example(L("Muted or not"), "mac.sound.muted ? 'Muted' : 'On'"),
                    example(L("Icon (for an icon)"), "mac.sound.muted ? 'speaker.slash.fill' : 'speaker.wave.2.fill'", forText: false)]
        case .network:
            return [example(L("Online or not"), "mac.network.online ? 'Online' : 'Offline'"),
                    example(L("Kind of connection"), "mac.network.kind"),
                    example(L("Icon (for an icon)"), "mac.network.kind == 'wifi' ? 'wifi' : mac.network.online ? 'network' : 'wifi.slash'", forText: false)]
        case .thermal:
            return [example(L("State"), "mac.thermal"),
                    example(L("Color by state (for a color)"), "mac.thermal == 'nominal' ? 'white' : mac.thermal == 'fair' ? '#FFD60A' : '#FF453A'", forText: false)]
        }
    }

    /// The values of the time `variables` at `date`, as the templates see them. The others are not about time.
    public static func values(at date: Date, for variables: Set<MacVariable>) -> [String: TemplateValue] {
        let seconds = floor(date.timeIntervalSince1970)
        var out: [String: TemplateValue] = [:]
        if variables.contains(.time) { out[MacVariable.time.rawValue] = .number((seconds / 60).rounded(.down) * 60) }
        if variables.contains(.hour) { out[MacVariable.hour.rawValue] = .number(Double(Calendar.current.component(.hour, from: date))) }
        if variables.contains(.timeSeconds) { out[MacVariable.timeSeconds.rawValue] = .number(seconds) }
        return out
    }

    /// What `template` shows at `date`: the same text a widget would, for the window that lists the variables.
    /// `system` holds the values of the other variables (``MacSystem`` reads them).
    public static func preview(_ template: String, at date: Date, system: [String: TemplateValue] = [:]) -> String {
        let values = values(at: date, for: Self.timeVariables).merging(system) { _, new in new }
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
            if path.count >= 2, let variable = MacVariable(rawValue: path[1]) {
                // A variable with several values must be asked for one of them by a name it has.
                if path.count >= 3, !variable.fields.isEmpty, !variable.fields.contains(path[2]) {
                    unknown.append("\(path[1]).\(path[2])")
                } else {
                    known.insert(variable)
                }
            } else { unknown.append(path.dropFirst().first ?? "") }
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
