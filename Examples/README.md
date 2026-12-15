# Examples

Twenty-one widgets. Most are driven by a small script you can read in `widgets/scripts/`; six need none (`clock`, `analog-clock`, `quick-search`, `downloads`, `folder-icons`, `console`). The two clocks read the time from DeskWidgets itself (`mac.time`, see **Variables** in the menu bar).

| Widget | Shows | Needs |
| --- | --- | --- |
| `clock` | Time and date, from the variables DeskWidgets provides (no script) | nothing |
| `analog-clock` | A round clock face with hour, minute and second hands, built from shapes and `rotate` (no script) | nothing |
| `system` | CPU and memory bars | nothing |
| `system-gauges` | CPU and memory as circular gauges | nothing |
| `calendar` | The current month as a grid, today highlighted | nothing |
| `gif` | A GIF that is still until you point at it (`play: hover`; `click` also works), on the frame you choose | nothing (a sample GIF is included; use your own) |
| `slideshow` | A square photo frame: six landscapes that change by themselves, with caption, dots and < > buttons | nothing (photos included, CC0) |
| `pomodoro` | A 25/5 minute timer with a progress ring, play/pause, skip and reset buttons, and a notification when a phase ends | nothing (macOS asks to allow notifications) |
| `notes` | A to-do list read from a plain text file (`~/.config/deskwidgets/notes.txt`), with buttons to tick off the first task and to open the file | nothing (your own file; a sample is created on first run) |
| `quick-note` | A to-do list with a text field: type a task, press Return, and it is added to `notes.txt` (the same file as `notes`) | nothing |
| `quick-search` | A search capsule: type, press Return, and the search opens in your browser (Google; change the address in the file) | nothing |
| `console` | A small terminal: type a command, press Return, read the output. A real shell with your permissions | nothing |
| `downloads` | The newest files in `~/Downloads`, like a small Finder: click to open, drag a file out, right-click to show it in the Finder. Add `drop: copy` to copy in files you drop on it | nothing (macOS asks to let DeskWidgets read Downloads) |
| `folder-icons` | A folder as icons with picture previews (your Desktop here; change `path`) | nothing (macOS asks to let DeskWidgets read the folder) |
| `network` | Download and upload speed, and free disk space with a bar | nothing |
| `photo-of-the-day` | Wikipedia's featured picture of the day, with description and photo credit | **network**: contacts en.wikipedia.org and saves the photo in `images/potd/` |
| `system-history` | CPU and memory as filled line charts of the last two minutes (`sparkline`) | nothing |
| `top-processes` | The five busiest apps, one row each (`list`) | nothing |
| `battery` | Level, charging state, time left | nothing |
| `now-playing` | Track in Music or Spotify | macOS asks to allow automation |
| `weather` | A card like the macOS one: colors follow conditions and day or night | **network**: edit `LOCATION` in `weather.sh`; contacts wttr.in |
| `next-event` | Next calendar event | `brew install ical-buddy` |

## Install

```bash
./Examples/install.sh              # everything
./Examples/install.sh clock system # just these
```

This copies files into `~/.config/deskwidgets/widgets/` and never overwrites. The running app picks them up automatically. Read the scripts first: they run with your permissions.

## Screenshots

![The slideshow widget](../docs/images/slideshow.png)

![The pomodoro widget](../docs/images/pomodoro.png)

![The notes widget](../docs/images/notes.png)

![The network widget](../docs/images/network.png)

![The system history widget](../docs/images/system-history.png)

![The top processes widget](../docs/images/top-processes.png)

![The weather widget](../docs/images/weather.png)

![The animated picture widget](../docs/images/gif-widget.gif)

![Several widgets together on a desktop](../docs/images/desktop.jpg)

## Setups: a whole desktop

A *setup* is several widgets designed together. Install one with `./Examples/install.sh --setup calm`: a big thin clock with a greeting, a photo frame, CPU and memory rings on frosted glass, and the music that is playing. See [`setups/calm`](setups/calm/README.md) for what makes it look like one design and how to change it. It uses `shadow` and `gradient` backgrounds, and the scripts of the example widgets.

The **studio** setup (`./Examples/install.sh --setup studio`) is the one that shows the most: a search capsule, a to-do list you type into, a folder of pictures you can drop files on, a calendar, CPU and memory rings, a photo frame, the music that is playing and a clock. See [`setups/studio`](setups/studio/README.md).

![The studio setup](../docs/images/studio.jpg)

## Photos

The `slideshow` photos are CC0 (public domain) pictures from Wikimedia Commons; the credits are in [`widgets/images/slideshow/CREDITS.md`](widgets/images/slideshow/CREDITS.md). Put your own `.jpg` or `.png` files in that folder, with an optional `captions.txt`, and they join the show.
