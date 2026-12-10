import Foundation

/// The example widgets and scripts shipped inside DeskWidgets.
enum BundledFiles {
    /// A file or folder inside the bundled `widgets` folder, or `nil` if there is none.
    static func url(_ path: String) -> URL? {
        guard let root = Bundle.module.url(forResource: "widgets", withExtension: nil) else { return nil }
        let url = root.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Writes an executable script without ever overwriting: an identical file is reused, a different
    /// one makes the new script take a numbered name (`weather-2.sh`).
    /// - Returns: The name the text was found or written under.
    static func write(_ text: String, named name: String, in folder: URL) throws -> String {
        let base = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension.isEmpty ? "" : ".\((name as NSString).pathExtension)"
        var candidate = name
        var number = 2
        while true {
            let url = folder.appendingPathComponent(candidate)
            guard FileManager.default.fileExists(atPath: url.path) else {
                try text.write(to: url, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
                return candidate
            }
            if (try? String(contentsOf: url, encoding: .utf8)) == text {
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
                return candidate
            }
            candidate = "\(base)-\(number)\(suffix)"
            number += 1
        }
    }
}
