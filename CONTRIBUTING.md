# Contributing

Thanks for helping. DeskWidgets is small on purpose; the goal is a widget engine that stays easy to read.

## Setup

```bash
git clone <your fork>
cd deskwidgets
swift build
swift test
```

Requires Xcode 15+ and macOS 14+. To run the app, open `deskwidgets.xcodeproj` and run the **DeskWidgetsApp** scheme. The `deskwidgets` scheme is the command line tool.

## Layout

| Path | What lives there |
| --- | --- |
| `Sources/WidgetCore` | YAML parsing, models, templates. No UI, no processes. Aim for ≥ 80% test coverage. |
| `Sources/WidgetRuntime` | Script runner, scheduler, file watching, widget manager. |
| `Sources/WidgetUI` | SwiftUI renderer and AppKit desktop panels. |
| `Sources/deskwidgets-cli` | The command line tool. |
| `deskwidgets/` | The menu bar app. |
| `Examples/` | Example widgets; they are tested. |

## Rules

- Swift 5.9+, no force unwraps (`!`) and no `try!`/`as!` outside tests. Errors are typed (`WidgetError`) and carry file, line and column when they come from a file.
- Public API gets doc comments.
- Yams is the only dependency. Please do not add another without discussing it first.
- Keep idle cost low: no polling where an event exists, no work while nothing changed.
- Anything visible should respect VoiceOver, Reduce Motion and Increase Contrast.
- Add tests with your change. Parser changes need a test for the error message too.
- Scripts must never need the network by default, and the engine must not make network requests.

## Adding a component

1. Add its spec to `Models.swift` and parsing (with unknown-key errors) to `WidgetParser.swift`.
2. Render it in `WidgetView.swift`.
3. Document it in `docs/components.md` and `docs/AGENT_GUIDE.md`, and add parser tests (`AgentGuideTests` checks the guide lists every component).

## Adding an example

Put `name.yaml` in `Examples/widgets/` (the `name:` must equal the file name) and its script in `Examples/widgets/scripts/`. `ExamplesTests` checks that it validates, the script is executable and has a shebang, and the output parses. A script that needs a third-party tool must say so and degrade to a JSON `error` message when it is missing.

## Pull requests

Keep them focused, say what you tried, and make sure `swift test` passes. For UI changes, include a screenshot in light and dark.
