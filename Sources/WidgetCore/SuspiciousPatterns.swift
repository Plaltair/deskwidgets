import Foundation

/// Heuristic scan for risky shell patterns in shared widgets.
///
/// This is **not a sandbox** and cannot catch obfuscated code: it only flags the most
/// common red flags so users look before they run something they downloaded.
public enum SuspiciousPatternScanner {
    private static let rules: [(pattern: String, message: String)] = [
        (#"(curl|wget)\b[^\n|]*\|\s*(sudo\s+)?(sh|bash|zsh)\b"#, "downloads and pipes code straight into a shell"),
        (#"base64\s+(-d|--decode|-D)[^\n]*\|\s*(sh|bash|zsh)\b"#, "decodes data and runs it as a script"),
        (#"\beval\b\s*[\"'`$(]"#, "uses eval on dynamic content"),
        (#"\brm\s+(-[a-zA-Z]*r[a-zA-Z]*f|-[a-zA-Z]*f[a-zA-Z]*r)[a-zA-Z]*\s+(/|~|\$HOME)(\s|$)"#, "recursively deletes a top-level folder"),
        (#"\bsudo\b"#, "asks for administrator privileges"),
        (#"\bosascript\b[^\n]*\bdo shell script\b[^\n]*administrator"#, "requests administrator privileges through AppleScript"),
        (#"\bcrontab\b|\blaunchctl\s+(load|bootstrap)\b"#, "installs a persistent background job"),
    ]

    /// Returns one warning per matching line.
    public static func scan(_ text: String, file: String? = nil) -> [WidgetError] {
        var warnings: [WidgetError] = []
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let lineText = String(line)
            for rule in rules {
                guard let regex = try? NSRegularExpression(pattern: rule.pattern) else { continue }
                let range = NSRange(lineText.startIndex..., in: lineText)
                if regex.firstMatch(in: lineText, range: range) != nil {
                    warnings.append(WidgetError(severity: .warning, file: file, line: index + 1,
                                                message: "suspicious pattern: \(rule.message)"))
                }
            }
        }
        return warnings
    }
}

/// Resolves a widget's script path and enforces the "stay inside the widget folder" rule.
public enum ScriptPath {
    /// Returns the script URL, or `nil` when it escapes the widget's folder.
    ///
    /// - Parameters:
    ///   - script: Path from `source.script`, relative to the widget file (absolute paths are allowed only with `allowOutside`).
    ///   - widgetFile: URL of the widget YAML.
    ///   - allowOutside: The user's explicit opt-in to run scripts from elsewhere.
    public static func resolve(_ script: String, widgetFile: URL, allowOutside: Bool = false) -> URL? {
        let folder = widgetFile.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let candidate = (script.hasPrefix("/")
            ? URL(fileURLWithPath: script)
            : folder.appendingPathComponent(script)).resolvingSymlinksInPath().standardizedFileURL
        if allowOutside { return candidate }
        let prefix = folder.path.hasSuffix("/") ? folder.path : folder.path + "/"
        return candidate.path.hasPrefix(prefix) ? candidate : nil
    }
}
