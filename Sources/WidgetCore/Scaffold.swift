import Foundation

public enum ScaffoldError: Error, LocalizedError, Equatable {
    case invalidName(String)
    case alreadyExists(String)
    case io(String)

    public var errorDescription: String? {
        switch self {
        case .invalidName(let n): return "invalid name '\(n)' (use letters, numbers, '-' and '_')"
        case .alreadyExists(let p): return "\(p) already exists"
        case .io(let m): return m
        }
    }
}

/// Creates a starter widget (a clock driven by a small script).
public enum Scaffold {
    public static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    /// The first of `base`, `base2`, `base3`… that does not exist in `widgetsDirectory`.
    public static func freeName(base: String, in widgetsDirectory: URL) -> String {
        var candidate = base
        var n = 2
        while WidgetLayout.isTaken(candidate, in: widgetsDirectory) {
            candidate = "\(base)\(n)"
            n += 1
        }
        return candidate
    }

    /// Writes `<name>/widget.yaml` and `<name>/scripts/<name>.sh` into `widgetsDirectory`. Never overwrites.
    @discardableResult
    public static func create(name: String, in widgetsDirectory: URL) throws -> (widget: URL, script: URL) {
        guard isValidName(name) else { throw ScaffoldError.invalidName(name) }
        let widget = WidgetLayout.file(for: name, in: widgetsDirectory)
        let script = widget.deletingLastPathComponent().appendingPathComponent("scripts/\(name).sh")
        let fm = FileManager.default
        guard !WidgetLayout.isTaken(name, in: widgetsDirectory) else {
            throw ScaffoldError.alreadyExists(WidgetLayout.existingFile(for: name, in: widgetsDirectory)?.path
                ?? widgetsDirectory.appendingPathComponent(name).path)
        }
        do {
            try fm.createDirectory(at: script.deletingLastPathComponent(), withIntermediateDirectories: true)
            try widgetYAML.replacingOccurrences(of: "%NAME%", with: name).write(to: widget, atomically: true, encoding: .utf8)
            if !fm.fileExists(atPath: script.path) {
                try scriptSource.write(to: script, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
            }
        } catch {
            throw ScaffoldError.io(error.localizedDescription)
        }
        return (widget, script)
    }

    static let widgetYAML = """
    name: %NAME%
    position: top-right
    offset: { x: -24, y: 24 }
    click_through: true

    source:
      script: ./scripts/%NAME%.sh
      interval: 1s
      timeout: 5s
      format: json

    layout:
      type: vstack
      alignment: leading
      spacing: 2
      padding: { horizontal: 18, vertical: 14 }
      background: { material: hudWindow, radius: 14 }
      children:
        - type: text
          value: "{{ time | date('HH:mm:ss') | default('--:--:--') }}"
          font: { size: 34, weight: semibold, design: rounded }
        - type: text
          value: "{{ time | date('EEEE d MMMM') }}"
          font: { size: 13, weight: medium }
          color: secondary

    """

    static let scriptSource = """
    #!/bin/sh
    # Prints JSON on stdout. DeskWidgets passes DESKWIDGETS_WIDGET_NAME and DESKWIDGETS_CONFIG_DIR.
    echo "{\\"time\\": $(date +%s)}"

    """
}
