import Foundation
import WidgetCore
import WidgetRuntime

private let exportUsage = """
usage: deskwidgets export <name|file> [--output <file>] [--description <text>] [--author <text>] [--add <path>]...
"""

/// Text from a package, safe to print in a terminal.
private func say(_ text: String) { print(WidgetPackage.visible(text)) }

private func show(_ title: String, _ lines: [String]) {
    guard !lines.isEmpty else { return }
    say("\n\(title):")
    lines.forEach { say("  \($0)") }
}

func export(_ args: [String]) -> Int32 {
    var target: String?
    var output: String?
    var manifest = PackageManifest()
    var extra: [String] = []
    var rest = args[...]
    while let argument = rest.popFirst() {
        if argument.hasPrefix("--") {
            guard let value = rest.popFirst() else { printErr(exportUsage); return 2 }
            switch argument {
            case "--output": output = value
            case "--description": manifest.description = value
            case "--author": manifest.author = value
            case "--add": extra.append(value)
            default: printErr(exportUsage); return 2
            }
        } else if target == nil {
            target = argument
        } else {
            printErr(exportUsage)
            return 2
        }
    }
    guard let target else { printErr(exportUsage); return 2 }

    // A name means a widget of the config folder.
    var widgetFile = fileURL(target)
    if Scaffold.isValidName(target), !FileManager.default.fileExists(atPath: widgetFile.path) {
        widgetFile = ConfigPaths.widgetsDirectory().appendingPathComponent("\(target).yaml")
    }
    guard FileManager.default.fileExists(atPath: widgetFile.path) else {
        printErr("error: no widget '\(target)'")
        return 1
    }
    do {
        let package = try WidgetPackage(widgetFile: widgetFile, manifest: manifest, extraFiles: extra)
        let file = fileURL(output ?? "\(package.definition.name).\(WidgetPackage.fileExtension)")
        try package.archive().write(to: file, options: .withoutOverwriting)
        say("Created \(file.path)")
        show("It holds", ["widget.yaml"] + package.files.keys.sorted())
        show("Check these lines before you share it, they may be personal", package.personalLines)
        say("\nWhoever gets the file can read everything in it.")
        return 0
    } catch {
        printErr("error: \(error.localizedDescription)")
        return 1
    }
}

func install(_ args: [String]) -> Int32 {
    guard args.count == 1 else { printErr("usage: deskwidgets install <file>"); return 2 }
    let folder = ConfigPaths.widgetsDirectory()
    do {
        let package = try WidgetPackage(contentsOf: fileURL(args[0]))
        let used = WidgetPackage.inUse(in: folder)
        let plan = try package.installPlan(in: folder, taken: used.names, reserved: used.scripts)
        let review = package.review

        for script in review.scripts {
            say("\n----- \(script.path) -----")
            say(script.text ?? "(not text: it cannot be read before it runs)")
        }
        say("\n----- widget.yaml -----")
        say(plan.widgetText)

        say("\n===== \(package.definition.name) =====")
        if let description = package.manifest.description { say(description) }
        if let author = package.manifest.author { say("Author, as the package says: \(author)") }
        if let version = package.manifest.requires { say("Needs DeskWidgets \(version) or later") }
        show("Opens", review.opens)
        show("Lists the folders", review.folders)
        show("Copies the files you drop into", review.dropFolders)
        show("Watches", review.watches)
        show("Pictures", review.pictures)
        show("Warnings (heuristics: none found proves nothing)", review.warnings.map(\.description))
        if review.hasConsole { say("\nwarning: it has a console: what is typed in it runs in a shell with your permissions") }
        if plan.name != package.definition.name { say("\nThat name is taken: it is installed as '\(plan.name)'.") }
        for (old, new) in plan.renamed.sorted(by: { $0.key < $1.key }) {
            say("You already have a different \(old): this one is saved as \(new).")
        }
        for path in plan.kept { say("Your \(path) is kept as it is, so the widget may not work as its author meant.") }
        say("\nIts scripts run with your permissions, like any program. Install it only if you trust who made it.")
        print("Install? [y/N] ", terminator: "")
        fflush(stdout)
        guard ["y", "yes"].contains(readLine()?.lowercased() ?? "") else {
            print("Nothing was written.")
            return 1
        }

        guard let defaults = UserDefaults(suiteName: WidgetManager.appDefaultsSuite) else {
            printErr("error: cannot reach the settings of DeskWidgets; nothing was written")
            return 1
        }
        // Before the file exists, so a running app never starts it.
        WidgetManager.turnOff(plan.name, in: defaults)
        let file = try WidgetPackage.install(plan, in: folder)
        say("Installed \(file.path)\nIt is off: add it to the desktop in Edit Widgets.")
        return 0
    } catch {
        printErr("error: \(error.localizedDescription)")
        return 1
    }
}
