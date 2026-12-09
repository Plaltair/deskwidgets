import AppKit
import Foundation
import WidgetCore
import WidgetRuntime
import WidgetUI

let usage = """
deskwidgets — scriptable desktop widgets for macOS

USAGE:
  deskwidgets validate <file>   Check a widget file; exits 1 on errors
  deskwidgets run <file>        Preview a single widget on the desktop (Ctrl-C to quit)
  deskwidgets list              List widgets in the config folder
  deskwidgets new <name>        Create a starter widget in the config folder
  deskwidgets help              Show this message

Config folder: $XDG_CONFIG_HOME/deskwidgets or ~/.config/deskwidgets
"""

func printErr(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

/// Parses and checks a widget file. Returns the definition and prints diagnostics.
func check(_ url: URL) -> (WidgetDefinition?, errors: Int, warnings: Int) {
    var warnings = 0
    if let text = try? String(contentsOf: url, encoding: .utf8) {
        for w in SuspiciousPatternScanner.scan(text, file: url.lastPathComponent) { printErr("\(w)"); warnings += 1 }
    }
    let definition: WidgetDefinition
    do {
        definition = try WidgetParser.parse(file: url)
    } catch let e as WidgetError {
        printErr("\(e)")
        return (nil, 1, warnings)
    } catch {
        printErr("\(url.lastPathComponent): error: \(error.localizedDescription)")
        return (nil, 1, warnings)
    }
    var errors = 0
    if let source = definition.source {
        let name = url.lastPathComponent
        if let script = ScriptPath.resolve(source.script, widgetFile: url) {
            if !FileManager.default.fileExists(atPath: script.path) {
                printErr("\(name): warning: script not found: \(source.script)"); warnings += 1
            } else {
                if !FileManager.default.isExecutableFile(atPath: script.path) {
                    printErr("\(name): warning: script is not executable (chmod +x \(source.script))"); warnings += 1
                }
                if let text = try? String(contentsOf: script, encoding: .utf8) {
                    for w in SuspiciousPatternScanner.scan(text, file: source.script) { printErr("\(w)"); warnings += 1 }
                }
            }
        } else {
            printErr("\(name): error: script '\(source.script)' is outside the widget's folder; scripts must live next to the widget file")
            errors += 1
        }
    }
    return (definition, errors, warnings)
}

func fileURL(_ path: String) -> URL {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
}

func validate(_ args: [String]) -> Int32 {
    guard let path = args.first else { printErr("usage: deskwidgets validate <file>"); return 2 }
    let (definition, errors, warnings) = check(fileURL(path))
    if definition != nil, errors == 0 {
        print("✓ \(path) is valid\(warnings > 0 ? " (\(warnings) warning(s))" : "")")
        if warnings > 0 { print("Note: warnings are heuristics, not a sandbox. Read any script before you run it.") }
        return 0
    }
    return 1
}

func list() -> Int32 {
    let dir = ConfigPaths.widgetsDirectory()
    let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
        .filter { ["yaml", "yml"].contains($0.pathExtension) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    guard !files.isEmpty else {
        print("No widgets in \(dir.path). Create one with: deskwidgets new <name>")
        return 0
    }
    var failed = false
    for url in files {
        do {
            let d = try WidgetParser.parse(file: url)
            print("✓ \(d.name)\t\(d.position.rawValue)\t\(url.lastPathComponent)")
        } catch {
            failed = true
            print("✗ \(url.lastPathComponent)\t\(error)")
        }
    }
    return failed ? 1 : 0
}

let starterWidget = """
name: %NAME%
position: top-right
offset: { x: -24, y: 24 }
click_through: true

source:
  script: ./scripts/%NAME%.sh
  interval: 2s
  timeout: 5s
  format: json

layout:
  type: vstack
  spacing: 6
  padding: 12
  background: { material: hudWindow, radius: 14 }
  children:
    - type: text
      value: "Value: {{ value | default(\"n/a\") }}"
      font: { size: 16, weight: semibold }
    - type: bar
      value: "{{ value }}"
      max: 100
      color: "#4ADE80"
"""

let starterScript = """
#!/bin/sh
# Prints JSON on stdout. DeskWidgets passes DESKWIDGETS_WIDGET_NAME and DESKWIDGETS_CONFIG_DIR.
echo '{"value": 42}'
"""

func scaffold(_ args: [String]) -> Int32 {
    guard let name = args.first else { printErr("usage: deskwidgets new <name>"); return 2 }
    guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
        printErr("error: invalid name '\(name)' (use letters, numbers, '-' and '_')")
        return 2
    }
    let dir = ConfigPaths.widgetsDirectory()
    let widget = dir.appendingPathComponent("\(name).yaml")
    let script = dir.appendingPathComponent("scripts/\(name).sh")
    guard !FileManager.default.fileExists(atPath: widget.path) else {
        printErr("error: \(widget.path) already exists")
        return 1
    }
    do {
        try FileManager.default.createDirectory(at: script.deletingLastPathComponent(), withIntermediateDirectories: true)
        try starterWidget.replacingOccurrences(of: "%NAME%", with: name).write(to: widget, atomically: true, encoding: .utf8)
        if !FileManager.default.fileExists(atPath: script.path) {
            try starterScript.write(to: script, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        }
    } catch {
        printErr("error: \(error.localizedDescription)")
        return 1
    }
    print("Created \(widget.path)\nCreated \(script.path)")
    return 0
}

func run(_ args: [String]) -> Int32 {
    guard let path = args.first else { printErr("usage: deskwidgets run <file>"); return 2 }
    let (definition, errors, _) = check(fileURL(path))
    guard let definition, errors == 0 else { return 1 }
    print("Previewing '\(definition.name)'. Press Ctrl-C to quit.")
    let widgetFile = fileURL(path)
    signal(SIGINT) { _ in exit(0) }
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = WidgetController(definition: definition, widgetFile: widgetFile,
                                          configDirectory: ConfigPaths.configDirectory())
        controller.onError = { printErr("\(definition.name): \($0)") }
        let windows = DesktopWindowManager()
        windows.show(id: definition.name, definition: definition, store: controller.store)
        controller.start()
        app.run()
        controller.stop()
        _ = windows
    }
    return 0
}

let args = Array(CommandLine.arguments.dropFirst())
let rest = Array(args.dropFirst())
switch args.first {
case "validate": exit(validate(rest))
case "run": exit(run(rest))
case "list": exit(list())
case "new": exit(scaffold(rest))
case nil, "help", "-h", "--help": print(usage); exit(0)
default:
    printErr("unknown command '\(args[0])'\n\n\(usage)")
    exit(2)
}
