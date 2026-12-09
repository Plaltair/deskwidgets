import Foundation

/// A problem found in a widget file, with its location when known.
public struct WidgetError: Error, Equatable, CustomStringConvertible, Sendable {
    public enum Severity: String, Sendable { case error, warning }

    public var severity: Severity
    public var file: String?
    /// 1-based line number, when known.
    public var line: Int?
    /// 1-based column number, when known.
    public var column: Int?
    public var message: String

    public init(severity: Severity = .error, file: String? = nil, line: Int? = nil,
                column: Int? = nil, message: String) {
        self.severity = severity
        self.file = file
        self.line = line
        self.column = column
        self.message = message
    }

    /// `file:line:col: error: message`, in the format editors and terminals understand.
    public var description: String {
        var location = file ?? "<widget>"
        if let line { location += ":\(line)" }
        if line != nil, let column { location += ":\(column)" }
        return "\(location): \(severity.rawValue): \(message)"
    }
}
