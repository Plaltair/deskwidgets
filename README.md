<p align="center"><img src="docs/images/logo.png" alt="DeskWidgets logo" width="160"></p>

# DeskWidgets

Open source, scriptable desktop widget engine for macOS (SwiftUI + AppKit). Widgets are described in YAML and fed by scripts. Status: **all milestones done, first release not yet published**.

## Install

macOS 14 or later, Apple silicon or Intel. No release has been published yet; until then, [build it yourself](#getting-started-in-2-minutes).

When there is one: download the `.dmg` from the repository's **Releases** page, open it and drag **DeskWidgets** to Applications. It lives in the menu bar (no Dock icon).

If the file name says `unsigned` or `not-notarized`, macOS blocks it the first time. Open it once, then go to **System Settings > Privacy & Security** and press **Open Anyway**. Only do this for a file you got from this repository; you can check it against the `.sha256` file next to it with `shasum -a 256 -c <file>.sha256`.

## Getting started in 2 minutes


Open `deskwidgets.xcodeproj` in Xcode, choose the **DeskWidgetsApp** scheme (not `deskwidgets`, which is the command line tool) and press Run (⌘R). A grid icon appears in the menu bar. Choose **New Example Widget** and a clock shows up at the top-right of your desktop (on all Spaces, below normal windows). Open the config folder from the same menu, edit `widgets/example.yaml`, save: the widget updates instantly. Make a typo and the widget keeps running while the menu shows the error with its line number.

The libraries (`WidgetCore`, `WidgetRuntime`, `WidgetUI`) live in the Swift package at the repository root; the menu bar app is the Xcode target in `deskwidgets/`. The app is **not sandboxed** on purpose: widget scripts must run with the user's permissions (see [SECURITY.md](SECURITY.md)).

### Command line

```bash
swift run deskwidgets new hello                     # scaffold ~/.config/deskwidgets/widgets/hello.yaml
swift run deskwidgets validate path/to/widget.yaml  # errors as file:line:col, warnings for risky scripts
swift run deskwidgets run path/to/widget.yaml       # preview one widget (Ctrl-C to quit)
swift run deskwidgets list
swift test                                          # unit tests
```

`run` runs the widget's script on its interval and updates the widget live; edits to the file are applied automatically.
**Using an AI agent?** Point it at [docs/AGENT_GUIDE.md](docs/AGENT_GUIDE.md) (also indexed in [llms.txt](llms.txt)): it holds everything needed to write widgets that validate.

See [configuration](docs/configuration.md), [components](docs/components.md) and [writing scripts](docs/writing-scripts.md).

## Examples

A ready-made desktop (`./Examples/install.sh --setup calm`) and fifteen example widgets live in [`Examples/`](Examples/README.md): clock, month calendar, photo slideshow, pomodoro timer, to-do notes, network speed, picture of the day, CPU/memory (bars, gauges and line charts), busiest apps, battery, now playing, weather and next calendar event.

```bash
./Examples/install.sh            # copies them into ~/.config/deskwidgets/widgets
```

<!-- TODO: screenshot / GIF of the examples on a desktop: docs/images/examples.png -->

## Dependencies

- [Yams](https://github.com/jpsim/Yams) (MIT): YAML parser that keeps line/column marks, used for precise error messages. No other dependencies.

`validate` warns about risky patterns such as `curl | sh`. This is a heuristic, **not a sandbox**: widget scripts run with your permissions.

## Roadmap

1. Prototype (done): menu bar app + hardcoded clock panel
2. Config and layout (done): YAML parser, validation, SwiftUI renderer, CLI
3. Scripts and templates (done): script runner with timeout and process-group kill, template engine, live updates
4. Hot reload and error handling (done): FSEvents watcher, last-valid fallback, error list in the menu, `config.yaml`
5. Multi-monitor and polish (done): display selection with fallback, light/dark and accent themes, `gauge`, `sparkline`, `list`, `zstack`, `image`, text `shadow` and gradient backgrounds (with fade/slide/scale transitions), `button`, Reduce Motion / Increase Contrast
6. Examples and docs (done): fifteen tested example widgets with scripts, installer, `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, issue and pull request templates
7. Distribution (done): CI on GitHub Actions, a release workflow with signing and notarization ([how to release](docs/releasing.md)). A Homebrew cask is left for later

See [CONTRIBUTING.md](CONTRIBUTING.md) to help.

License: MIT.
