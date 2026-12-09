# Examples

Fifteen widgets, each driven by a small script you can read in `widgets/scripts/`.

| Widget | Shows | Needs |
| --- | --- | --- |
| `clock` | Time and date | nothing |
| `system` | CPU and memory bars | nothing |
| `system-gauges` | CPU and memory as circular gauges | nothing |
| `calendar` | The current month as a grid, today highlighted | nothing |
| `slideshow` | A square photo frame: six landscapes that change by themselves, with caption, dots and < > buttons | nothing (photos included, CC0) |
| `pomodoro` | A 25/5 minute timer with a progress ring, play/pause, skip and reset buttons, and a notification when a phase ends | nothing (macOS asks to allow notifications) |
| `notes` | A to-do list read from a plain text file (`~/.config/deskwidgets/notes.txt`), with buttons to tick off the first task and to open the file | nothing (your own file; a sample is created on first run) |
| `network` | Download and upload speed, and free disk space with a bar | nothing |
| `photo-of-the-day` | Wikipedia's featured picture of the day, with description and photo credit | **network**: contacts en.wikipedia.org and saves the photo in `images/potd/` |
| `system-history` | CPU and memory as filled line charts of the last two minutes (`sparkline`) | nothing |
| `top-processes` | The five busiest apps, one row each (`list`) | nothing |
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

![The slideshow widget](../docs/images/slideshow.png)

![The pomodoro widget](../docs/images/pomodoro.png)

![The notes widget](../docs/images/notes.png)

![The network widget](../docs/images/network.png)

![The system history widget](../docs/images/system-history.png)

![The top processes widget](../docs/images/top-processes.png)

<!-- TODO: screenshot / GIF of all the examples together: docs/images/examples.png -->

## Setups: a whole desktop

A *setup* is several widgets designed together. Install one with `./Examples/install.sh --setup calm`: a big thin clock with a greeting, a photo frame, CPU and memory rings on frosted glass, and the music that is playing. See [`setups/calm`](setups/calm/README.md) for what makes it look like one design and how to change it. It uses `shadow` and `gradient` backgrounds, and the scripts of the example widgets.

## Photos

The `slideshow` photos are CC0 (public domain) pictures from Wikimedia Commons; the credits are in [`widgets/images/slideshow/CREDITS.md`](widgets/images/slideshow/CREDITS.md). Put your own `.jpg` or `.png` files in that folder, with an optional `captions.txt`, and they join the show.
