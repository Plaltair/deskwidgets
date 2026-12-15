# AGENTS.md

Guidance for AI agents (and humans) working on DeskWidgets: a scriptable desktop widget engine for macOS. See `README.md` for what it is and `CONTRIBUTING.md` for the code rules; this file holds what is easy to get wrong.

## Build and test

```bash
swift build && swift test                      # libraries, CLI, all tests
xcodebuild -project deskwidgets.xcodeproj -scheme DeskWidgetsApp -configuration Debug \
  -derivedDataPath .build/xcode build           # the menu bar app
```

- Xcode scheme **DeskWidgetsApp** is the menu bar app (product `DeskWidgets.app`). Scheme **deskwidgets** is the CLI. The app target used to share the CLI's name and Xcode ran the CLI instead; do not rename it back.
- When filtering build output use `grep -E "^\*\* BUILD|error:"`: a plain `grep error` matches Yams' `-Werror` flags.
- Tests that read internals need `@testable import WidgetCore` (the `TemplateValue` helpers are internal).

## Layout

`WidgetCore` (YAML, models, templates, placement math; no UI, no processes) → `WidgetRuntime` (script runner, scheduler, file watcher, `WidgetManager`) → `WidgetUI` (SwiftUI + AppKit panels) → `deskwidgets-cli` and the app in `deskwidgets/`. Keep the dependency direction. Yams is the only dependency.

## Decisions that are not obvious from the code

- The app is **not sandboxed** on purpose: scripts run with the user's permissions. Do not enable App Sandbox. Security model is in `SECURITY.md`; `validate` is a heuristic, not a sandbox.
- `source.on` is a closed set of events (`SourceEvent`: `file` and the words in `SourceEvent.named`), like the button actions: an event decides only when a script runs, never what runs. The interval stays as a safety net unless the file says `never`. Events come from public macOS notifications, except the distributed ones of Music and Spotify; none needs a permission or polling.
- No network requests and no telemetry in the engine. Only example scripts (`weather.sh`, `photo-of-the-day.sh`) touch the network, and say so.
- `deskwidgets.xcodeproj/project.pbxproj` was written by hand (objectVersion 110, synchronized folder `deskwidgets/`, local package reference `.`). Edit it with care; `xcodegen` is not available.
- Main display = `NSScreen.screens.first` (the one with the menu bar), not `NSScreen.main`.
- Placement offsets: positive `x` right, positive `y` **down**, measured from the anchor. A bottom or right anchor needs negative values. Widgets partly or fully off screen are reported as a `.placement` issue.
- Shadows are drawn inside the panel's own window, so `LayoutNode.shadowMargins` makes the window bigger by what the shadows need (minus padding already around them) and `Placement.windowFrame` keeps `position`/`offset` measured from the visible content. Do not place by the window frame.
- Panels sit at `desktopIcon + 1`, join all Spaces, and resize with their content (`FittingHostingView`); `Stack` children get layout priority so text is not squeezed by a `spacer`.
- Manage Widgets moves other windows aside with `CoreDockSendNotification("com.apple.showdesktop.awake")`, a **private** function looked up with `dlsym`: no public API shows the desktop. It is a toggle, so `DesktopReveal` checks where the windows are before flipping it back. Hiding the apps instead was tried and rejected: macOS keeps the last one unless the app takes a Dock icon.
- The `hudWindow` material is always dark; light widgets need `popover`, `sidebar` or `windowBackground`.
- In `sh` scripts always write `${var}` before a non-ASCII character (`$dots●` breaks in a UTF-8 locale; the engine passes the user's `LANG`).
- Example scripts must set `LC_ALL=C` when they print numbers (a comma decimal breaks JSON) and must degrade to a JSON `error` when a tool is missing.
- `Examples/` is tested by `ExamplesTests`: name equals file name, scripts executable with a shebang, valid JSON out.
- `Sources/WidgetCore/Resources/widgets` is a **symlink** to `Examples/widgets`: the editor templates (`WidgetTemplate.all`, one per example, tested) and the data catalog (`WidgetCore/Catalog/`) ship the examples themselves. The editor UI is in `WidgetUI/Editor/` and the operations on its element tree in `WidgetCore/Editing/` (everything the editor can add must survive `WidgetWriter` → `WidgetParser`, tested); its preview runs scripts in a temporary folder, and asks first for those that use the network or need a permission.
- Never lose what a user wrote: the editor writes over a widget file only if it is byte for byte what the editor would write (`isAsTheEditorWroteIt`), otherwise it saves a copy; dragging a widget changes only the `position` and `offset` lines (`OffsetRewriter`, which refuses when re-parsing would differ in anything else).
- `rotate` (`RotationSpec`, in `Style`) is the only way to put something at an angle. `clock:` turns the piece from the time of the Mac through SwiftUI's own timeline (`.everyMinute`, or one entry per second for the second hand): no script, no timer of ours. The second hand ticks; a hand that sweeps was measured and rejected, because it makes the window server compose a frame 60 times a second. `Examples/widgets/analog-clock.yaml` is built from a 140×140 square per tick, number and hand, turned around its center, and `ShapeRotationTests` checks that it needs no script. A `zstack` with a fixed size keeps its layers where its `alignment` says.
- `mac.*` (`MacVariable`, `MacClock`) are values the engine keeps for templates, so a widget needs no script for them: today `mac.time` (once a minute), `mac.hour` (once an hour) and `mac.time_seconds` (once a second). The set is closed, read-only and needs no permission. The ones that are not about time (`battery`, `appearance`, `low_power`, `sound`; `MacVariable.isTime` tells them apart, `fields` names what a nested one holds) are kept by `MacSystem` (`WidgetRuntime`): read once when a widget starts to use one, then again when the Mac announces a change (IOPS, the effective appearance, `NSProcessInfoPowerStateDidChange`, Core Audio; the same sources as `source.on`), with one listener per variable that exists only while a loaded widget reads it; the store publishes only a value that changed. A new variable adds a case to `MacVariable` (the compiler asks for its texts) and to `MacSystem.read`/`Listener`, and the docs test insists it is in the guide. `MacClock` is one shared timer, armed for the next minute or second only while a loaded widget reads one (`LayoutNode.macVariables` finds them in every template), with no process and no polling; the controller subscribes on `start()` and lets go on `stop()`. `mac` is reserved: the parser rejects unknown `mac.*` names and a script's own `mac` key is hidden behind it. Measured: the script clock cost about 2 % of a core (most of it in the child processes, which `proc_pid_rusage`'s `ri_child_*` shows and `ps` on the app does not), the `mac` clock with seconds about 0.5–0.7 %, without seconds about 0.01 %. `scripts/clock.sh` stays on purpose: it is the smallest example of a data script (the starter widget of `Scaffold`, the "Date and time" source of the editor, the recipe of the agent guide), and no shipped widget needs it any more. A new variable that needs polling must be sampled only while used. Each `MacVariable` also carries what the **Variables** window (`WidgetUI/Variables/`, menu bar and the editor's *Insert a value*) shows: title, summary, cadence, whether it is cheap, and copyable `examples`; `MacVariableTests` checks that every example parses and gives something, so adding a variable means filling those in too.
- New Widget is two steps in one window (`WidgetEditorView.Step`): `.choose` (template list and preview, no elements, no settings) and `.customize`. An existing widget opens straight in `.customize`. The blank template has no `source`: its time is `mac.time`.
- The editor's preview controller is built with a data-only definition (a spacer layout), so it cannot know which `mac.*` the elements read: `WidgetEditorModel.keepMacVariablesCurrent` subscribes the preview store to `MacClock`/`MacSystem` for the edited layout and runs on every change. Do not rely on `WidgetController.start()` for that.
- The selected element's outline in the preview is the `highlightedElement` environment value read by `LayoutView` (`path` of each node); it is `nil` on the desktop and in the first step. "Nothing selected" is `WidgetEditorModel.isDeselected` (the selection is then the root, where Add inserts). A drag gesture on the sidebar rows breaks the list's own selection: the re-click that deselects uses a tap plus `PressWatcher`, which notes the selection at mouse down.
- The Variables window forgets its state when it closes (`windowWillClose` drops it), so its cards always start closed.
- The catalog names each script's output keys and option lines (`LOCATION=`, `COUNT=`, `SHOW=`): renaming one breaks `DataCatalogTests`.

- A widget is a folder, `widgets/<name>/widget.yaml` with its own `scripts` and `images` (`WidgetLayout` is the only place that knows this); a single `widgets/<name>.yaml` sharing `widgets/scripts` is still read, so do not assume either. Messages name a file with `WidgetLayout.label`. The files in `Examples/widgets` stay flat: `movedIntoOwnFolder` (templates and packages) and `install.sh` adjust the `file:` events that point outside.
- A `.deskwidget` package (`WidgetCore/Packaging/`) is a ZIP we read and write ourselves, in memory, so it is judged whole before anything reaches the disk (no links, no paths leaving the folder, size limits). Do not extract one with an external tool. Installing (`PackageInstall.swift`, `WidgetUI/Install/`) makes a new folder, so only the widget's name can clash; it turns the widget off before writing it, and rewrites only the `name` line when it had to change. The document type is declared in `packaging/Info.plist`, merged with the generated one. Exporting is the right-click **Export…** in the shelf (`ExportView.swift`). `deskwidgets export` and `install` (`PackageCommands.swift`) do the same; the CLI turns the widget off in the app's defaults before writing it, and `WidgetManager.reload` reads them again. Anything a package shows goes through `WidgetPackage.visible`.

- `docs/AGENT_GUIDE.md` is the guide for agents that write *widgets* for users (not for working on this repo). `AgentGuideTests` validates its YAML examples and its claims about errors: when you add a component, filter, key or change a validator message, update the guide and its tests.

- The app icon is generated: edit `Tools/make-icon.swift` and run `swift Tools/make-icon.swift .`; do not hand-edit the PNGs in `AppIcon.appiconset`. The menu bar icon is an SF Symbol, not this artwork.

- Distribution: `.github/workflows/{ci,release}.yml` run on the `xcode-27` runner; `Tools/release.sh <version>` builds the disk image, and `Tools/publish.sh <version>` tests, builds and creates the draft release from the Mac (see `docs/releasing.md`). The hardened runtime needs `packaging/DeskWidgets.entitlements` (Apple events, calendar) plus the usage descriptions in the project, or scripts are refused without a prompt.

## Text the user reads

Every word the user sees (menus, windows, buttons, tooltips, alerts, the editor, template and data names, messages shown in the editor or the *Errors* menu) lives in a string catalog, never as a bare literal in the code. For now the app is in English only; the catalogs are there so a language can be added without touching the code.

- Write `L("Rounded corners")`, a module-private function that looks the text up in that module's `Localizable.xcstrings` (`Sources/WidgetCore/Localization.swift`, `Sources/WidgetUI/Localization.swift`, `deskwidgets/Localization.swift`). **The key is the English text.** A missing translation shows English.
- Do not write `Text("…")`, `Button("…")`, `Toggle("…")`, `.help("…")`, `NSMenuItem(title: "…")`, `alert.messageText = "…"` and the like: SwiftUI would look the text up in the app's bundle, not the module's. Use `Text(L("…"))`, `Button(L("…")) { }`. `LocalizationTests` fails on a bare literal.
- Numbers and names go in as arguments with a format specifier in the key, never by interpolation (`L` takes a `StaticString`, so interpolation does not compile): `L("Items: %lld", count)`, `L("Open %@", name)`, `L("%lld%% visible", percent)`. Reword the text rather than build a sentence from pieces: word order differs between languages.
- A list of choices (an enum with names to show) gets a `title` property that returns `L(…)`; do not use `rawValue` as the shown text.
- Text a user sees on a screen belongs in a catalog; text for **files and scripts** does not: parser and validator messages, the script runner's errors, CLI output, YAML keys, SF Symbol names, data keys, identifiers and logs stay plain English. They quote YAML and are asserted by tests.
- After adding, changing or removing text run `python3 Tools/update-strings.py` (it rewrites the three catalogs from the `L("…")` calls; `--check` only reports). Two keys that differ only in case or punctuation make Xcode generate the same symbol and fail the build: the script warns, reword one.
- To add a language later: translate the keys in the catalogs in Xcode (String Catalog editor), add the language to the project's `knownRegions`; no code changes.

## Workflow

- Work in small steps: plan, build, test, update docs (and `CHANGELOG.md` for changes users notice), commit once per feature, then summarize what works, what is missing and a recommendation.
- Stay on the current branch (`main`) unless told otherwise. Do not push.
- Verify UI changes in the real app, not only in tests: run the built `DeskWidgets.app` with `XDG_CONFIG_HOME` pointing at a temporary config, and capture windows with `screencapture -x -o -l <windowID>`. Never touch the user's `~/.config/deskwidgets` for experiments.
- Do not run `brew install` or other global installs; tell the user what is needed instead.
- New text for the user goes through `L("…")` and the catalogs (see "Text the user reads"); run `python3 Tools/update-strings.py`.
- Commit messages end with the `Co-Authored-By` trailer given by the session's attribution reminder.

## Status

Milestones 1–7 are done, plus the agent guide. The Homebrew cask draft was skipped at the user's request. The repository is public at `github.com/Plaltair/deskwidgets`; `main` refuses force pushes. v0.1.0 (unsigned) was published with `Tools/publish.sh`; the tag-triggered release build has not run on GitHub yet. Buttons exist, and `image` supports templated paths with a configurable transition (`fade`, `slide`, `scale`, `none`) shown by the `slideshow` example (closed set of actions, see `ActionPolicy`; never add a free command-line action: the `console` component is the only free shell, and only the keyboard feeds it, never a widget file, a script or data). `Examples/setups/<name>/` holds ready-made desktops (widgets that reuse the scripts in `Examples/widgets/scripts`; `install.sh --setup <name>`; tested by `ExamplesTests`). `sparkline` (engine-side history via `value`, or `values` from the data) and `list` (`item` scoped with `item`, `index`, `number`) exist.
