import Foundation

/// A ready-made source of data that can be used without writing a script: a bundled script plus a
/// readable description of what it prints.
public struct DataSource: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    /// SF Symbol shown next to the title.
    public let symbol: String
    /// File name of the bundled script that prints the data.
    public let script: String
    /// Other bundled scripts that buttons of this source run (play/pause, mark as done…).
    public let controlScripts: [String]
    public let interval: TimeInterval
    public let timeout: TimeInterval
    public let fields: [DataField]
    public let options: [DataOption]
    /// What the user should know before choosing it: network use, a permission, a tool to install.
    public let notice: String?
    public let usesNetwork: Bool
    /// What a button can do with this data, besides the actions every widget has.
    public let actions: [DataAction]
    /// Events that read the data again at once.
    public let events: [SourceEvent]

    init(id: String, title: String, summary: String, symbol: String, script: String, controlScripts: [String] = [],
         interval: TimeInterval, timeout: TimeInterval = 5, fields: [DataField], options: [DataOption] = [],
         notice: String? = nil, usesNetwork: Bool = false, actions: [DataAction] = [],
         events: [SourceEvent] = []) {
        self.events = events
        self.actions = actions
        self.id = id; self.title = title; self.summary = summary; self.symbol = symbol
        self.script = script; self.controlScripts = controlScripts
        self.interval = interval; self.timeout = timeout; self.fields = fields; self.options = options
        self.notice = notice; self.usesNetwork = usesNetwork
    }

    public func field(_ id: String) -> DataField? { fields.first { $0.id == id } }
}

/// Something a button can do with a ``DataSource``, such as "Next track". It runs one of its control scripts.
public struct DataAction: Identifiable, Equatable, Sendable {
    public var id: String { title }
    public let title: String
    /// SF Symbol a new button for it shows.
    public let symbol: String
    public let script: String
    public let arguments: [String]

    init(_ title: String, _ symbol: String, _ script: String, _ arguments: [String] = []) {
        self.title = title; self.symbol = symbol; self.script = script; self.arguments = arguments
    }

    public var buttonAction: ButtonAction {
        .runScript(path: "./scripts/\(script)", args: arguments, timeout: 10)
    }
}

/// One value a ``DataSource`` provides, such as "Battery level".
public struct DataField: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A number from 0 to 100: fits a bar, a gauge or a line chart.
        case percent
        case number
        case text
        /// True or false.
        case flag
        /// An SF Symbol name, for an `icon`.
        case symbol
        /// A picture path, for an `image`.
        case image
        /// Several entries, for a `list`. `itemFields` describe one entry.
        case list(itemFields: [DataField])
    }

    /// Unique within its source.
    public let id: String
    public let title: String
    public let kind: Kind
    /// The name in the script's output, with dots for nesting (`cpu.percent`).
    public let path: String
    /// A template that shows the value ready to read, with its unit (`{{ percent }}%`).
    public let text: String

    /// A template giving the bare value, for a bar, gauge, icon, image or list.
    public var value: String { "{{ \(path) }}" }

    init(_ id: String, _ title: String, _ kind: Kind, path: String? = nil, text: String? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.path = path ?? id
        self.text = text ?? "{{ \(path ?? id) }}"
    }
}

/// A setting of a ``DataSource``, such as the city of the weather. It is a `NAME=value` line in the script.
public struct DataOption: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A place name: letters, numbers, spaces and `' , . -`.
        case place
        case wholeNumber(ClosedRange<Int>)
    }

    /// The shell variable the option sets.
    public let id: String
    public let title: String
    public let kind: Kind
    public let defaultValue: String

    init(_ id: String, _ title: String, _ kind: Kind, default defaultValue: String) {
        self.id = id; self.title = title; self.kind = kind; self.defaultValue = defaultValue
    }

    /// Why `value` cannot be used, or `nil` when it is fine.
    public func problem(with value: String) -> String? {
        switch kind {
        case .place:
            let valid = value.contains { $0.isLetter || $0.isNumber }
                && value.count <= 80
                && value.allSatisfy { $0.isLetter || $0.isNumber || " ',.-".contains($0) }
            return valid ? nil : L("%@ can only have letters, numbers, spaces, apostrophes, commas, dots and dashes", title)
        case .wholeNumber(let range):
            if let n = Int(value), range.contains(n) { return nil }
            return L("%@ must be a whole number from %lld to %lld", title, range.lowerBound, range.upperBound)
        }
    }
}
