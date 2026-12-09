# DeskWidgets

Open source, scriptable desktop widget engine for macOS (SwiftUI + AppKit). Widgets are described in YAML and fed by scripts. Status: **milestone 1 (prototype)**.

## Getting started in 2 minutes

Open `deskwidgets.xcodeproj` in Xcode and press Run (⌘R). A clock appears at the top-right of the main display (all Spaces, below normal windows) and a menu bar icon lets you toggle it or quit.

The libraries (`WidgetCore`, `WidgetUI`) live in the Swift package at the repository root; the menu bar app is the Xcode target in `deskwidgets/`. The app is **not sandboxed** on purpose: widget scripts must run with the user's permissions (see the upcoming `SECURITY.md`).

```bash
swift test   # unit tests for the core library
```

## Roadmap

1. Prototype (done): menu bar app + hardcoded clock panel
2. Config and layout (YAML, SwiftUI renderer, CLI)
3. Scripts and templates
4. Hot reload and error handling
5. Multi-monitor and polish
6. Examples and docs
7. Distribution

License: MIT.
