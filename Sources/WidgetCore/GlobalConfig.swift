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

    public init(refreshFloor: TimeInterval = SourceSpec.minimumInterval,
                allowScriptsOutsideWidgetFolder: Bool = false,
                batteryIntervalMultiplier: Int = 1) {
        self.refreshFloor = refreshFloor
        self.allowScriptsOutsideWidgetFolder = allowScriptsOutsideWidgetFolder
        self.batteryIntervalMultiplier = batteryIntervalMultiplier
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
                                                                "battery_interval_multiplier"])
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
