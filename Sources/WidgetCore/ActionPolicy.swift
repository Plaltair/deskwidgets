import Foundation

/// What button actions are allowed to open. Kept in the core so the parser and the runtime agree.
public enum ActionPolicy {
    /// Address schemes a button may open. No `file:`, and nothing that starts programs directly.
    public static let allowedURLSchemes: Set<String> = ["http", "https", "mailto", "x-apple.systempreferences"]

    /// The URL when it is well formed and its scheme is allowed, otherwise `nil`.
    public static func url(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              allowedURLSchemes.contains(scheme) else { return nil }
        return url
    }

    /// `~` and `~/…` expanded to the home folder.
    public static func expandHome(_ path: String, home: String = NSHomeDirectory()) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + String(path.dropFirst(1)) }
        return path
    }

    /// Where to look for an app named `name` (no `.app`), in order. A bundle identifier has no candidates here.
    public static func applicationCandidates(_ name: String, home: String = NSHomeDirectory()) -> [String] {
        guard !name.contains("/") else { return [] }
        let bare = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        return ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities",
                "/System/Library/CoreServices", home + "/Applications"]
            .map { "\($0)/\(bare).app" }
    }

    /// A bundle identifier looks like `com.apple.iCal`: dots, no spaces, no slash.
    public static func isBundleIdentifier(_ name: String) -> Bool {
        name.contains(".") && !name.contains(" ") && !name.contains("/") && !name.hasSuffix(".app")
    }
}
