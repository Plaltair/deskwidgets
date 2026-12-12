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
    var scripts: [(path: String, what: String)] = []
    if let source = definition.source { scripts.append((source.script, "script")) }
    if !definition.layout.consoles.isEmpty {
        printErr("\(url.lastPathComponent): warning: this widget has a console: what is typed in it runs in a shell with your permissions")
        warnings += 1
    }
    for button in definition.layout.buttons {
        if case .runScript(let path, _, _) = button.action { scripts.append((path, "button script")) }
    }
    for field in definition.layout.fields where !field.script.isEmpty { scripts.append((field.script, "field script")) }
    let name = url.lastPathComponent
    for (path, what) in scripts {
        if let script = ScriptPath.resolve(path, widgetFile: url) {
            if !FileManager.default.fileExists(atPath: script.path) {
                printErr("\(name): warning: \(what) not found: \(path)"); warnings += 1
            } else {
                if !FileManager.default.isExecutableFile(atPath: script.path) {
                    printErr("\(name): warning: \(what) is not executable (chmod +x \(path))"); warnings += 1
                }
                if let text = try? String(contentsOf: script, encoding: .utf8) {
                    for w in SuspiciousPatternScanner.scan(text, file: path) { printErr("\(w)"); warnings += 1 }
                }
            }
        } else {
            printErr("\(name): error: \(what) '\(path)' is outside the widget's folder; scripts must live next to the widget file")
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

func scaffold(_ args: [String]) -> Int32 {
    guard let name = args.first else { printErr("usage: deskwidgets new <name>"); return 2 }
    do {
        let created = try Scaffold.create(name: name, in: ConfigPaths.widgetsDirectory())
        print("Created \(created.widget.path)\nCreated \(created.script.path)")
        return 0
    } catch ScaffoldError.invalidName {
        printErr("error: invalid name '\(name)' (use letters, numbers, '-' and '_')")
        return 2
    } catch {
        printErr("error: \(error.localizedDescription)")
        return 1
    }
}

/// Prints issues once each, so a hot reload reports only what is new.
@MainActor
final class IssuePrinter {
    private var printed = Set<String>()
    func report(_ manager: WidgetManager) {
        let current = Set(manager.issues.map(\.text))
        for issue in manager.issues where !printed.contains(issue.text) { printErr(issue.text) }
        printed = current
    }
}

func run(_ args: [String]) -> Int32 {
    guard let path = args.first else { printErr("usage: deskwidgets run <file>"); return 2 }
    let widgetFile = fileURL(path)
    let (definition, errors, _) = check(widgetFile)
    guard let definition, errors == 0 else { return 1 }
    print("Previewing '\(definition.name)'. Edits to the file are applied automatically. Press Ctrl-C to quit.")
    signal(SIGINT) { _ in exit(0) }
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Preview must not remember enabled/disabled choices made in the menu bar app.
        let defaults = UserDefaults(suiteName: "deskwidgets.cli-preview") ?? .standard
        defaults.removeObject(forKey: "DeskWidgets.disabledWidgets")
        let manager = WidgetManager(configDirectory: ConfigPaths.configDirectory(), onlyFile: widgetFile, defaults: defaults)
        let presenter = DesktopPresenter()
        let printer = IssuePrinter()
        presenter.onUpdate = { printer.report($0) }
        manager.delegate = presenter
        manager.start()
        app.run()
        manager.stop()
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
