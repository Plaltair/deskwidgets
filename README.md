<p align="center"><img src="docs/images/logo.png" alt="DeskWidgets logo" width="140"></p>

<h1 align="center">DeskWidgets</h1>

<p align="center"><b>Make your Mac's desktop useful, with widgets you can build yourself.</b><br>
Put them together in a visual editor, or write them as a small text file.<br>
Free and open source, for macOS 14 and later.</p>

<p align="center"><img src="docs/images/studio.jpg" alt="A desktop with DeskWidgets: a large clock, a search capsule, CPU and memory rings, a calendar, a to-do list you can type into, a photo frame, a folder of pictures and the music that is playing" width="100%"></p>

## What is it?

DeskWidgets is a small app that lives in your menu bar and puts **widgets on your desktop**: they sit on top of your wallpaper, below your windows, on every Space.

A widget can be anything you can get your computer to print: the time, your battery, the song that is playing, your to-do list, the temperature of your home server, how many pull requests are waiting for you.

You can make one without writing any code: pick a template or start from a blank widget, add what you want and watch it take shape. Behind it there is a plain text file in a folder, which you can read, change, copy and send to a friend. There is no widget store and no account.

## Why would I want it?

- **See things without opening apps.** Time, calendar, system load, music, tasks: one glance at the desktop.
- **No code needed.** A visual editor with ready-made templates and data, and a live preview.
- **Make exactly the widget you need.** If you can get a piece of information with a command, you can put it on your desktop.
- **Change it and see it instantly.** Save the file and the widget updates, with no build step and no restart.
- **Up to date without busy loops.** A script runs every so often, or as soon as something happens: a file or the date changes, the charger or the network comes and goes, a disk is mounted, the song changes, and more.
- **Click it, type in it.** Widgets can have buttons (pause the music, start a timer, tick off a task, open a page), a text field (jot down a note, search the web) a console to type commands in, and a view of a folder, like a small Finder window.
- **Let an AI write it for you.** Describe what you want to your assistant; the [agent guide](docs/AGENT_GUIDE.md) teaches it how.
- **Keep it private.** The app makes no network requests and has no telemetry.

## See it in action

<p align="center"><img src="docs/images/demo.gif" alt="Widgets appear on a desktop, a YAML file is edited and its widget follows, widgets are dragged on and off the desktop, and commands are typed into the console" width="100%"><br>
<a href="docs/video/demo.mp4">The same as a video, in full quality</a></p>

### Build a widget without writing code

Choose **New Widget** from the menu bar. It takes two steps. First pick a template from the list, with a live preview next to it, or a blank widget, and press **Customize**. Then make it yours: add texts, rings and charts, pick what each one shows from a menu, change colors and size, then press **Add to Desktop**. The list on the left starts with **Widget**: select it to change the whole widget (name, data, size, position, background), or select an element inside it for that element's own settings, shown on the right.

<p align="center"><img src="docs/images/editor.gif" alt="In the editor, a few templates are tried, then a widget is built from a blank one by adding a title, the CPU load, a memory ring, a line chart and a bar, and giving it a blue background" width="1000"></p>

### Arrange them on your desktop

Choose **Manage Widgets**. Your other windows slide to the edges of the screen, as when you edit the widgets of macOS, and a shelf with all your widgets opens at the bottom.

- **Add:** drag a widget from the shelf onto the desktop, or click it.
- **Ready-made:** the **Ready-Made** section of the shelf has every [example widget](#ready-made-widgets). Drag one onto the desktop, or click it: a new widget of yours is created from it (a second one is named `clock-2`, and so on).
- **Place:** drag a widget around. Guides appear as it lines up with the screen or with your other widgets, and it snaps into place (hold ⌘ to move it freely). Drop it in another corner and it is anchored to that corner.
- **Resize:** pull any edge or corner.
- **Take off:** drag it back onto the shelf, or press the ✕ beside it. It stays in the shelf, ready for later.
- **Change:** the pencil beside a widget opens it in the editor. Right-click one of your cards in the shelf to edit it, export it or move it to the Trash.

Press **Done**, press Esc, or just click the desktop when you are happy.

<p align="center"><img src="docs/images/edit-widgets.gif" alt="The shelf opens at the bottom of the screen. The battery widget is dragged from it onto the desktop, then the clock is dragged back onto the shelf, which says it will be removed from the desktop. Done is pressed" width="840"></p>

<p align="center"><img src="docs/images/shelf.jpg" alt="The widget shelf: a search field, My Widgets split into On Desktop and Not Used, the Ready-Made ones apart, and a preview of each widget, with a New Widget card first" width="700"></p>

### Edit the file, the widget follows

Every time you save, the change is on your desktop within a moment. If you make a typo, the widget keeps running and the menu tells you the line that is wrong.

<p align="center"><img src="docs/images/live-edit.gif" alt="Lines are added to a YAML file and the widget on the desktop gains a color, an icon and a gauge" width="840"></p>

### Widgets you can click

<p align="center"><img src="docs/images/buttons.gif" alt="A pomodoro timer is started with its play button, then tasks are ticked off a to-do list" width="600"></p>

### Pictures that move

A GIF is still until you want it to move. Choose the frame it shows, and let it play while the pointer is over it (`play: hover`) or between two clicks (`play: click`). No script, no timer, and nothing runs while it is still. The **Animated picture** template is ready to use.

<p align="center"><img src="docs/images/gif-widget.gif" alt="An animated picture that is still, moves while the pointer is on it and stops again when the pointer leaves" width="360"></p>

## Install

You need macOS 14 (Sonoma) or later, on Apple silicon or Intel.

1. Download the `.dmg` file from the [latest release](https://github.com/Plaltair/deskwidgets/releases/latest).
2. Open it and drag **DeskWidgets** to your Applications folder.
3. Open DeskWidgets. A small grid icon appears in your menu bar (there is no Dock icon, except while the editor is open). To have your widgets back after a restart, choose **Start at Login** from it.

**The first time, macOS will block it** if the file name says `unsigned` or `not-notarized`, because the app is not yet certified by Apple. Go to **System Settings > Privacy & Security**, scroll down and press **Open Anyway**. You only need to do this once. Do it only for a file you downloaded from this repository.

<details>
<summary>Check that the download is intact</summary>

Download the `.sha256` file from the same release, put it next to the `.dmg` and run:

```bash
shasum -a 256 -c DeskWidgets-*.sha256
```
</details>

<details>
<summary>Or build it yourself</summary>

You need [Xcode](https://developer.apple.com/xcode/) 27.

```bash
git clone https://github.com/Plaltair/deskwidgets.git
cd deskwidgets
open deskwidgets.xcodeproj
```

In Xcode, choose the **DeskWidgetsApp** scheme at the top (not `deskwidgets`, which is the command line tool) and press Run (⌘R).
</details>

## Your first widget

1. Click the menu bar icon and choose **New Widget**.
2. Pick a template, or **Blank widget**, and press **Customize**. (**Templates** takes you back to the list.)
3. Make it yours while you watch the preview.
4. Press **Add to Desktop**.

> The visual editor is in version 0.1.1 and later.

**Prefer to edit a file?** Make a widget from the **Clock** template, then choose **Open Config Folder**, open `widgets/clock/widget.yaml` in any text editor, change something and save.

**Or install the ready-made ones.** They are in this repository: download it (**Code > Download ZIP**, or `git clone`), then run this in its folder:

```bash
./Examples/install.sh --setup calm   # a whole desktop that looks good together
./Examples/install.sh --setup studio # the same idea, with a search bar, a to-do list and a folder
./Examples/install.sh clock battery  # or just the widgets you pick
./Examples/install.sh                # or all of them
```

They appear by themselves. You can turn each one on or off from the menu bar icon.

> Widgets run scripts with your permissions. Install only widgets you trust, and read their scripts first. See [Security](SECURITY.md).

## What the editor can do

| | |
|---|---|
| **Start** | A first step of its own: twenty-one templates with a preview, or a blank widget that needs no script. Customizing comes after |
| **Elements** | Text, icon, shape, picture, progress bar, ring, line chart, list, button, text field, folder, console, rows, columns, layers and flexible space. Add, reorder, duplicate and delete them, with undo and redo. The list opens and closes what is inside a row or column; the selected element is outlined in the preview, and clicking it again, or an empty spot of the canvas, selects nothing |
| **Data** | Values from DeskWidgets itself (time, hour, battery, light or dark, Low Power Mode, volume: no script, and they work in the preview too), date and time, battery, CPU and memory, network and disk, busiest apps, weather, music, calendar, to-do list, pomodoro, photo of the day. Choose values by name |
| **Your own script** | Choose **My own script…**: what it prints shows up in the same menus. The editor asks before running it |
| **Updates** | How often the data is read, and what else reads it at once: the charger, the date, the network, the volume, a file and more |
| **Pictures** | **Choose File…** and your photo is copied next to your widgets |
| **Look** | Colors, fonts, glass or solid background, rounded corners, exact width and height. Pull the edges or corners of the preview, drag a slider or type the number |
| **Later** | The pencil beside a widget in **Manage Widgets** opens it again. A file you wrote by hand is never overwritten: your changes are saved as a copy |
| **Add** | In **Manage Widgets**, drag a widget from the shelf onto the desktop, or click it |
| **Place** | In **Manage Widgets**, drag with alignment guides, or hold ⌘ to move freely |
| **Resize** | In **Manage Widgets**, pull any edge or corner. Pull it back and the widget fits its content again |
| **Remove** | Its ✕, or drag it back into the shelf: it stays there for later. To delete it, right-click it in the shelf |

## Install a widget someone made

A `.deskwidget` file is one widget with its scripts and pictures. Double-click it, or choose **Install Widget** in the menu bar. DeskWidgets asks before installing it; **Show Details** lists what is in it (the scripts, what the buttons open, the folders it reads). It goes under **Not Used**: nothing runs until you add it to the desktop, and nothing of yours is overwritten.

A widget's scripts run with your permissions, so read them, or install only from people you trust.

To share one of yours, right-click it under **My Widgets** in **Manage Widgets** and choose **Export…**. Check what goes in first: whoever gets the file can read your scripts, with any city or key written in them.

From a terminal:

```bash
deskwidgets export weather --description "Weather with a big icon"
deskwidgets install weather.deskwidget
```

`install` prints the scripts and asks before writing anything.

It is a ZIP with `package.yaml` (`format: 1`, and optionally `description`, `author`, `requires`), `widget.yaml`, `scripts/` and `images/`. To make one by hand, compress a widget's folder in the Finder and rename the `.zip` to `.deskwidget`: `package.yaml` can be left out.

## Ready-made widgets

Twenty-two examples are included. Some of them:

| | |
|:---:|:---:|
| <img src="docs/images/slideshow.png" alt="Photo slideshow widget" width="240"><br>**Photo slideshow** | <img src="docs/images/system-history.png" alt="CPU and memory line charts" width="240"><br>**CPU and memory over time** |
| <img src="docs/images/pomodoro.png" alt="Pomodoro timer widget" width="200"><br>**Pomodoro timer** | <img src="docs/images/top-processes.png" alt="List of the busiest apps" width="240"><br>**Busiest apps** |
| <img src="docs/images/notes.png" alt="To-do list widget" width="240"><br>**To-do list** | <img src="docs/images/network.png" alt="Network speed and disk space" width="240"><br>**Network and disk** |
| <img src="docs/images/quick-note.png" alt="A to-do list with a text field to add a task" width="240"><br>**Quick note**: type, press Return | <img src="docs/images/quick-search.png" alt="A search capsule" width="300"><br>**Quick search**: type, press Return |
| <img src="docs/images/weather.png" alt="A weather card with the city, the temperature and the conditions, blue by day and dark at night" width="164"><br>**Weather**: colors follow the conditions | <img src="docs/images/gif-widget.gif" alt="An animated picture that moves when you point at it" width="200"><br>**Animated picture**: a GIF that plays under the pointer |
| <img src="docs/images/downloads.png" alt="The newest files of the Downloads folder with previews" width="240"><br>**Recent downloads**: a folder as a list | <img src="docs/images/folder-icons.png" alt="A folder as a grid of icons with picture previews" width="260"><br>**Folder as icons**: with previews |

Also: digital and analog clock, month calendar, system bars and gauges, battery, now playing, weather, picture of the day and next calendar event. The full list, with what each one needs, is in [`Examples/`](Examples/README.md).

## Let an AI make your widgets

For something the editor does not cover, such as a source of data you have no script for yet, an AI can write it. Give an AI assistant that can edit files on your Mac (such as Claude Code) the [agent guide](docs/AGENT_GUIDE.md), then ask for what you want:

> Read docs/AGENT_GUIDE.md, then make me a widget in the top left that shows how much free space my disk has, with a bar that turns red under 10%.

The guide holds everything the assistant needs, including how to check its own work with `validate`. It is also indexed in [llms.txt](llms.txt). Read the script it writes before you rely on it.

---

# For tinkerers and developers

## How it works

```
 your script  ──prints data──▶  DeskWidgets  ──fills {{ }}──▶  widget on the desktop
 (any language)                 (on a timer or on events)      (described in YAML)
```

A complete widget is a folder with two files. First the look, `~/.config/deskwidgets/widgets/cpu/widget.yaml`:

```yaml
name: cpu
position: top-right
offset: { x: -24, y: 24 }
source: { script: ./scripts/cpu.sh, interval: 3s }
layout:
  type: vstack
  spacing: 6
  padding: 12
  background: { material: hudWindow, radius: 14 }
  children:
    - type: text
      value: "CPU {{ percent | round(0) }}%"
      font: { size: 16, weight: semibold }
    - type: bar
      value: "{{ percent }}"
      color: "{{ percent > 80 ? '#F87171' : '#4ADE80' }}"
```

Then the data, `~/.config/deskwidgets/widgets/cpu/scripts/cpu.sh`:

```sh
#!/bin/sh
# Total CPU use in percent.
top -l 1 -n 0 | awk '/CPU usage/ { gsub("%", "", $3); gsub("%", "", $5); printf "percent=%.1f\n", $3 + $5 }'
```

Make the script executable (`chmod +x`) and the widget appears. Scripts can be written in shell, Python or anything else that starts with a `#!` line. The easiest way to give data is one `name=value` per line, as above. JSON works too, for lists and nested values; plain text and one item per line need `format: text` or `format: lines`.

The folder is the whole widget: copy it, share it or delete it in one piece. A single `widgets/<name>.yaml`, with its scripts in `widgets/scripts/`, as made by earlier versions, keeps working.

## What you can build with

| | |
|---|---|
| **Layout** | `vstack`, `hstack`, `zstack`, `spacer` |
| **Content** | `text`, `icon` (SF Symbols), `image` with fade/slide/scale transitions |
| **Data** | `bar`, `gauge`, `sparkline` (line chart), `list` (one row per item) |
| **Interaction** | `button`: open a link, an app or a file, run one of your scripts, refresh; `field`: type a line and hand it to one of your scripts or open a search; `console`: a shell you type in; `folder`: a folder like a small Finder window |
| **Style** | colors, system materials, gradients, shadows, rounded corners, light and dark themes |
| **Placement** | nine anchor points, offsets, any display |

Templates (`{{ cpu.percent | round(0) }}`) support comparisons, conditions and a few filters. They are deliberately small and cannot run code.

References: [configuration](docs/configuration.md) · [components](docs/components.md) · [writing scripts and templates](docs/writing-scripts.md)

## Command line

```bash
swift run deskwidgets new hello                     # create a new widget from a template
swift run deskwidgets validate path/to/widget.yaml  # errors with line and column, warnings for risky scripts
swift run deskwidgets run path/to/widget.yaml       # preview one widget (Ctrl-C to quit)
swift run deskwidgets list                          # list your widgets
swift run deskwidgets export hello                  # make hello.deskwidget, to share it
swift run deskwidgets install hello.deskwidget      # install one, after showing its scripts
```

## Security

Widget scripts run **with your permissions**: the app is deliberately not sandboxed, because a widget that reads your battery, music or calendar needs that access. Scripts get a clean environment, a timeout and an output limit, must live in the widget's folder, and buttons can only perform a fixed set of actions. `validate` warns about risky patterns such as `curl | sh`, but that is a heuristic, **not a sandbox**.

The app itself makes no network requests. Two examples do, from their scripts: weather and picture of the day. Details in [SECURITY.md](SECURITY.md).

## Under the hood

Written in Swift, with SwiftUI for the widgets and AppKit for the desktop windows. The code is split in layers, each depending only on the ones before it:

| Module | Does |
|---|---|
| `WidgetCore` | Reads, checks and writes YAML, templates, placement math, what the editor does to a widget. No UI, no processes |
| `WidgetRuntime` | Runs scripts on a schedule, watches files for changes |
| `WidgetUI` | Draws widgets, manages the desktop windows and holds the visual editor |
| `deskwidgets-cli`, `deskwidgets/` | The command line tool and the menu bar app |

The only dependency is [Yams](https://github.com/jpsim/Yams) (MIT), a YAML parser that keeps line and column numbers for precise error messages.

```bash
swift build && swift test     # libraries, command line tool and tests
```

## Project status

Young but usable. New versions are published on the [releases page](https://github.com/Plaltair/deskwidgets/releases); what changed in each one is in the [changelog](CHANGELOG.md). A Homebrew cask may come later.

## Contributing

Bug reports, ideas and new example widgets are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

MIT. See [LICENSE](LICENSE). The slideshow photos are public domain ([credits](Examples/widgets/images/slideshow/CREDITS.md)).
