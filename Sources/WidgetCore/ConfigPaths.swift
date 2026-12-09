import Foundation

/// Locations of the user's configuration.
public enum ConfigPaths {
    /// `$XDG_CONFIG_HOME/deskwidgets`, or `~/.config/deskwidgets`.
    public static func configDirectory(environment: [String: String] = ProcessInfo.processInfo.environment,
                                       home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let xdg = environment["XDG_CONFIG_HOME"], xdg.hasPrefix("/") {
            return URL(fileURLWithPath: xdg).appendingPathComponent("deskwidgets", isDirectory: true)
        }
        return home.appendingPathComponent(".config/deskwidgets", isDirectory: true)
    }

    public static func widgetsDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        configDirectory(environment: environment).appendingPathComponent("widgets", isDirectory: true)
    }
}
