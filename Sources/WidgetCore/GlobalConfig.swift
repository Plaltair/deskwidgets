import Foundation
import Yams

/// Settings from the optional `config.yaml` in the config folder.
public struct GlobalConfig: Equatable, Sendable {
    /// No widget refreshes more often than this, whatever its own `interval` says.
    public var refreshFloor: TimeInterval
    /// Allow `source.script` paths outside the widget's folder. Off by default.
    public var allowScriptsOutsideWidgetFolder: Bool
    /// On battery power, scripts run only every Nth tick (`1` = no reduction).
    public var batteryIntervalMultiplier: Int
    /// At most this many widget scripts run at the same moment; the others wait their turn.
    public var maxConcurrentScripts: Int
    /// Appearance for all widgets (a widget's own `theme` wins).
    public var theme: ThemeMode
    /// Accent color for all widgets (a widget's own `accent` wins). `nil` = the system accent color.
    public var accent: FixedColor?
    /// Font design for text that does not set its own.
    public var fontDesign: FontDesign?
    /// Multiplies every font and icon size (for readability).
    public var fontScale: Double

    public init(refreshFloor: TimeInterval = SourceSpec.minimumInterval,
                allowScriptsOutsideWidgetFolder: Bool = false,
                batteryIntervalMultiplier: Int = 1,
                maxConcurrentScripts: Int = 3,
                theme: ThemeMode = .system, accent: FixedColor? = nil,
                fontDesign: FontDesign? = nil, fontScale: Double = 1) {
        self.theme = theme
        self.accent = accent
        self.fontDesign = fontDesign
        self.fontScale = fontScale
        self.refreshFloor = refreshFloor
        self.allowScriptsOutsideWidgetFolder = allowScriptsOutsideWidgetFolder
        self.batteryIntervalMultiplier = batteryIntervalMultiplier
        self.maxConcurrentScripts = maxConcurrentScripts
    }
}

/// Parses `config.yaml`. An empty file means "all defaults".
public enum GlobalConfigParser {
    public static func parse(yaml: String, file: String? = nil) throws -> GlobalConfig {
        let reader = Reader(file: file)
        let root: Node
        do {
            guard let node = try Yams.compose(yaml: yaml) else { return GlobalConfig() }
            root = node
        } catch let error as YamlError {
            throw reader.yamlError(error)
        }
        let keys = try reader.mapping(root, "config", allowed: ["refresh_floor", "allow_scripts_outside_widget_folder",
                                                                "battery_interval_multiplier", "max_concurrent_scripts", "theme", "accent", "font"])
        var config = GlobalConfig()
        if let n = keys["refresh_floor"] {
            config.refreshFloor = try reader.duration(n, "refresh_floor")
            if config.refreshFloor < SourceSpec.minimumInterval {
                throw reader.error("refresh_floor must be at least 500ms", at: n)
            }
        }
        if let n = keys["allow_scripts_outside_widget_folder"] {
            config.allowScriptsOutsideWidgetFolder = try reader.bool(n, "allow_scripts_outside_widget_folder")
        }
        if let n = keys["battery_interval_multiplier"] {
            config.batteryIntervalMultiplier = try reader.int(n, "battery_interval_multiplier", min: 1)
        }
        if let n = keys["max_concurrent_scripts"] {
            config.maxConcurrentScripts = try reader.int(n, "max_concurrent_scripts", min: 1)
        }
        if let n = keys["theme"] { config.theme = try reader.enumValue(n, "theme", as: ThemeMode.self) }
        if let n = keys["accent"] { config.accent = try reader.accent(n) }
        if let n = keys["font"] {
            let font = try reader.mapping(n, "font", allowed: ["design", "scale"])
            if let d = font["design"] { config.fontDesign = try reader.enumValue(d, "font.design", as: FontDesign.self) }
            if let sc = font["scale"] { config.fontScale = try reader.double(sc, "font.scale", min: 0.5, max: 3) }
        }
        return config
    }

    public static func parse(file url: URL) throws -> GlobalConfig {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw WidgetError(file: url.lastPathComponent, message: "cannot read file: \(error.localizedDescription)")
        }
        return try parse(yaml: text, file: url.lastPathComponent)
    }
}
