# Examples

Eight widgets, each driven by a small script you can read in `widgets/scripts/`.

| Widget | Shows | Needs |
| --- | --- | --- |
| `clock` | Time and date | nothing |
| `system` | CPU and memory bars | nothing |
| `system-gauges` | CPU and memory as circular gauges | nothing |
| `calendar` | The current month as a grid, today highlighted | nothing |
| `battery` | Level, charging state, time left | nothing |
| `now-playing` | Track in Music or Spotify | macOS asks to allow automation |
| `weather` | Temperature and conditions | **network**: edit `LOCATION` in `weather.sh`; contacts wttr.in |
| `next-event` | Next calendar event | `brew install ical-buddy` |

## Install

```bash
./Examples/install.sh              # everything
./Examples/install.sh clock system # just these
```

This copies files into `~/.config/deskwidgets/widgets/` and never overwrites. The running app picks them up automatically. Read the scripts first: they run with your permissions.

## Screenshots

<!-- TODO: add screenshots/GIF: docs/images/examples.png -->
