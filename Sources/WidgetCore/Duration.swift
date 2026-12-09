import Foundation

/// Parses durations such as `500ms`, `2s`, `5m`, `1h`, or a bare number of seconds.
public enum DurationParser {
    public static func parse(_ string: String) -> TimeInterval? {
        let s = string.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty else { return nil }
        let units: [(String, Double)] = [("ms", 0.001), ("s", 1), ("m", 60), ("h", 3600)]
        for (suffix, factor) in units where s.hasSuffix(suffix) {
            guard let n = Double(s.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)),
                  n.isFinite, n >= 0 else { return nil }
            return n * factor
        }
        guard let n = Double(s), n.isFinite, n >= 0 else { return nil }
        return n
    }
}
