# Contributing

Thanks for helping. DeskWidgets is small on purpose; the goal is a widget engine that stays easy to read.

By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md). Found a security problem? Do not open an issue: see [SECURITY.md](SECURITY.md).

## How to contribute

1. For anything bigger than a typo or a small fix, open an issue first (use the templates) so we can agree on the idea.
2. Fork the repository and create a branch for your change (`fix-calendar-offset`, `add-clock-example`). Do not work on `main`.
3. Make the change with tests and docs (the pull request template has the checklist), then open a pull request against `main`.
4. A maintainer reviews it; changes are merged with a squash so each pull request is one commit.

## Setup

```bash
git clone <your fork>
cd deskwidgets
swift build
swift test
```

Requires Xcode 15+ and macOS 14+. To run the app, open `deskwidgets.xcodeproj` and run the **DeskWidgetsApp** scheme. The `deskwidgets` scheme is the command line tool.

GitHub Actions runs the build, the tests and the app build on every pull request. Releases are described in [docs/releasing.md](docs/releasing.md).

If your change is one users will notice, add a line under **Unreleased** in [CHANGELOG.md](CHANGELOG.md).

## Layout

| Path | What lives there |
| --- | --- |
| `Sources/WidgetCore` | YAML parsing, models, templates. No UI, no processes. Aim for ≥ 80% test coverage. |
| `Sources/WidgetRuntime` | Script runner, scheduler, file watching, widget manager. |
| `Sources/WidgetUI` | SwiftUI renderer and AppKit desktop panels. |
| `Sources/deskwidgets-cli` | The command line tool. |
| `deskwidgets/` | The menu bar app. |
| `Examples/` | Example widgets; they are tested. |
| `Tools/` | Helper scripts. `swift Tools/make-icon.swift .` redraws the app icon and `docs/images/logo.png` (it is drawn in code, so change colors there). |

## Rules

- Swift 5.9+, no force unwraps (`!`) and no `try!`/`as!` outside tests. Errors are typed (`WidgetError`) and carry file, line and column when they come from a file.
- Public API gets doc comments.
- Yams is the only dependency. Please do not add another without discussing it first.
- Keep idle cost low: no polling where an event exists, no work while nothing changed.
- Anything visible should respect VoiceOver, Reduce Motion and Increase Contrast.
- Text the user reads goes through `L("…")` and the string catalogs, never a bare literal in a view or a menu; run `python3 Tools/update-strings.py` after changing it (details in `AGENTS.md`). The tests fail if a catalog is out of date.
- Add tests with your change. Parser changes need a test for the error message too.
- Scripts must never need the network by default, and the engine must not make network requests.

## Adding a component

1. Add its spec to `Models.swift`, parsing (with unknown-key errors) to `WidgetParser.swift` and the reverse to `WidgetWriter.swift`, with a case in `WidgetWriterTests`. The same goes for a new key on an existing component.
2. Render it in `WidgetView.swift`.
3. Document it in `docs/components.md` and `docs/AGENT_GUIDE.md`, and add parser tests (`AgentGuideTests` checks the guide lists every component).

## Adding an example

Put `name.yaml` in `Examples/widgets/` (the `name:` must equal the file name) and its script in `Examples/widgets/scripts/`. Add it to `WidgetTemplate.all` too, so it shows up in the template list of the New Widget window. `ExamplesTests` checks that it validates, the script is executable and has a shebang, and the output parses. A script that needs a third-party tool must say so and degrade to a JSON `error` message when it is missing.

## Pull requests

Keep them focused, say what you tried, and make sure `swift test` passes. For UI changes, include a screenshot in light and dark.
