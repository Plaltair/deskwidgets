# Changelog

What changed in each version of DeskWidgets, written for the people who use it.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- **Two more variables from DeskWidgets**: `mac.network` (`online`, and `kind`: `wifi`, `wired`, `cellular`, `other` or `none`; it never says which network, so it needs no permission) and `mac.thermal` (`nominal`, `fair`, `serious` or `critical`). Like the others they change when the Mac announces it, with no timer, no polling and no process, and they appear in the **Variables** window and in the editor's *Insert a value*.

## [0.5.1] - 2026-12-15

### Added

- **GIFs**: `image` now reads animated pictures. A GIF is still by default and shows the frame you choose (`frame: 12`, from 1); `play: hover` makes it move while the pointer is over it and `play: click` starts and stops it with a click. It goes back to its frame when it stops, it never moves with Reduce Motion, and nothing runs while it is still. The editor has the same two choices for a GIF, and there is a new **Animated picture** template (no script).

### Changed

- **The editor shows the widget as the root of its elements**: the left list starts with a **Widget** row, and the elements are inside it. Select it to change the whole widget (name, data, size, position, background) on the right; select an element for its own settings. The switch between **Element** and **Widget** on the right is gone.
- **Typing a size or a number in the editor no longer changes what you type**: a field that cannot go under 10 turned the first digit of 150 into 10 and rewrote the field. The text is now yours until you press Return or leave the field.

- **The weather widget is now a square card like the macOS one**: city with the location arrow, a large light temperature, the symbol and the conditions at the bottom. The colors follow the weather (clear, cloudy, rain, snow, storm, fog) and turn dark at night, with a moon in place of the sun. This applies to the example and to the New Widget template; widgets you already installed keep their look.

## [0.5.0] - 2026-12-15

### Added

- **The editor's list can hide what is inside**: each row or column has an arrow that opens and closes its children. The selected element is outlined in the preview, and clicking it again, or an empty spot of the canvas, selects nothing.
- **More variables from DeskWidgets**: `mac.battery` (`level`, `charging`, `plugged_in`, `present`), `mac.appearance` (`light` or `dark`), `mac.low_power` and `mac.sound` (`volume`, `muted`). They change when the Mac announces it (no timer, no polling, no process, no permission), and the engine listens only while a loaded widget reads one. A widget no longer needs a script for them.
- **Variables from DeskWidgets itself**: templates can read `mac.time` (the time, changing once a minute), `mac.hour` (the hour of the day, once an hour) and `mac.time_seconds` (once a second), so a clock needs no script. The menu bar has a new **Variables** window that lists them, shows what each gives right now with ready-made templates (each variable is a card that opens and closes), and has a **Copy** button for every one; the editor's **Insert a value** menu offers them too. The `date` filter takes a time zone: `date('HH:mm', 'Europe/London')`. DeskWidgets keeps one shared timer for them, runs it only while a widget uses them, and starts no process.
- **Shapes**: a new `shape` component (rectangle, circle or capsule, filled and/or outlined), also in the editor.
- **Rotation**: any component can be turned with `rotate`, by an angle (a number or a value from the data) or by the clock (`rotate: { clock: hour | minute | second }`). The clock reads the time of your Mac and moves the piece once a minute, the second hand once a second, with no script.
- **Repetition**: `list` takes `range: 60` instead of `items`, repeating its `item` that many times without any data (`index` from 0, `number` from 1), and `direction` (`column`, `row`, `layers`) to lay the copies out. The template filter `times(n)` multiplies, so a position becomes degrees.
- **`visible`**: a template on any component that leaves it out of the layout, and out of the room it takes, when it is not true.
- A new **Analog clock** example, made only of shapes and rotations. The face is drawn once; in tests it cost about 0.15 % of one processor core with the second hand and next to nothing without it.

### Changed

- **New Widget is now two steps.** First you only choose: the templates (or a blank widget) on the left and a preview of the one you pick. **Customize** then opens the elements and the settings; **Templates** goes back. Changing the template after editing asks first.
- The **blank widget** runs no script: its time comes from `mac.time`.
- **Insert a value** replaces the text with the value you choose, instead of adding it after the old one, so choosing it twice no longer repeats it.
- The **Variables** window starts with every card closed each time it opens.
- The **clock** example has no script any more and shows hours and minutes (`mac.time`), taking about 0.01 % of one processor core where it took about 2 % with the script. Showing the seconds is a one-line change (`mac.time_seconds`) that takes about 0.5–0.7 %. The `calm` and `studio` clocks need no script either, and their greeting reads `mac.hour`.
- The **calendar** example now looks like the calendar widget of macOS: the month in red, the weekday initials, and today in a filled circle. The button that opened the Calendar app is gone.

### Fixed

- The variables from DeskWidgets (`mac.*`) now show in the editor's preview, and follow the elements as you edit them. Before, only the desktop kept them current.

## [0.4.0] - 2026-12-14

### Changed

- The menu bar menu has no keyboard shortcuts any more.
- **Edit Widgets** is now called **Manage Widgets**.
- Each widget now has a folder of its own, `widgets/<name>/`, with its `widget.yaml`, `scripts` and `images`: new, ready-made and installed widgets are made this way, and **Move to Trash** takes the whole folder. The widgets you already have, single files sharing `widgets/scripts`, keep working and are not moved.

### Added

- Install widgets made by others from a `.deskwidget` file: double-click it, or choose **Install Widget**. The app asks first, with its scripts and what it opens under **Show Details**, and the widget starts turned off.
- Share a widget of yours: right-click it in **Manage Widgets** and choose **Export…**. You see everything that goes into the file, with the lines that may be personal, before saving it.
- `deskwidgets export` and `deskwidgets install` do the same from a terminal.

## [0.3.1] - 2026-12-14

### Added

- A **Ready-Made** section in the **Edit Widgets** shelf with all the example widgets, with a preview. Drag one onto the desktop, or click it, and it becomes a widget of yours. Those that use the internet or need a permission show no preview until they are added.

### Changed

- The **Edit Widgets** shelf groups your widgets under **My Widgets**, split into **On Desktop** and **Not Used**, apart from the **Ready-Made** ones.

## [0.3.0] - 2026-12-13

### Added

- `source.on`: a widget can read its data as soon as something happens, not only every so often. The events are `file` (a file or a folder changes), `power` (the charger or the battery), `day` (the date changes), `network`, `volumes` (disks), `apps`, `displays`, `appearance` (light or dark), `music` (Music or Spotify) and `sound` (volume, mute, output device). With `interval: never` (**Never** in the editor) there is no timer at all. The editor has an **Updates** section to choose them, and *Diagnostics* shows which events each widget listens to and how often they ran its script.

### Changed

- The notes, quick note, battery and calendar examples now update on these events, and run their script much less often. The weather and now playing ones also update when the connection or the song changes.
- In the editor, the widget's name is the first field of the *Widget* tab.

### Fixed

- The editor window could open behind the app in front.

## [0.2.3] - 2026-12-12

### Added

- A `console` component, and a **Console** template: a small terminal on the desktop where you type a command and read what it prints. It is a real shell that runs with your permissions; only your keyboard can give it a command, and the editor asks before adding one. It is not a full terminal: programs that ask for input do not work.

## [0.2.2] - 2026-12-12

### Fixed

- A script that left behind a process outside its own group (with `setsid`, as a daemon does) could make its widget wait until that process ended, well past the timeout, while holding one of the places for running scripts. DeskWidgets now stops waiting for the output half a second after the script has ended.

## [0.2.1] - 2026-12-12

### Added

- A new ready-made desktop, **studio**: `./Examples/install.sh --setup studio` puts a search capsule, a to-do list you type into, a folder of pictures you can drop files on, a calendar, CPU and memory rings, a photo frame, the music that is playing and a clock on the desktop, all in one design. New pictures in the README show it and the new templates.

- A `field` component: a line you type, whose text goes to one of the widget's scripts as its last argument (never through a shell). A field can also open a web address with what you typed in it, on a site fixed in the widget. Two new templates use it: **Quick note** adds a task to your to-do list as you type it, and **Quick search** is a search capsule.
- A `folder` component that shows a folder as a list or as icons, like a small Finder window: it updates by itself, a click opens an item, you can drag a file out, and the right-click menu shows it in the Finder. It only reads, unless you add `drop: copy`: then files dropped on it are copied in, never overwriting anything. New templates **Recent downloads** and **Folder as icons**.
- **Diagnostics** in the menu bar menu: for each widget, how often its script runs, how long it takes, how much of the time it is busy, how long it waited and how many reads were late or failed.

### Changed

- Many widgets with scripts cost less: their timers no longer all tick together (each starts at a different point of its interval), and at most three scripts run at once (`max_concurrent_scripts` in `config.yaml`), the rest wait their turn.
- All the text of the app is now kept in string catalogs, ready for translations (English only for now). The editor window for a new widget is titled "Create Widget".
- In the editor, a picture shows where it comes from, as a text does: for the slideshow it reads `{{ image }}`, and you can type a path or a value yourself.

### Fixed

- A widget whose content grew (a new task, a longer text) sometimes kept its old window size, so its frosted background was cut and its corners looked wrong until you used Edit Widgets. The window now follows the content, and the blur has rounded corners of its own.

## [0.2.0] - 2026-12-11

### Added

- An easier way to write your own script: print one `name=value` per line instead of JSON. `format` can be left out: the output is read as JSON when it starts with `{` or `[`, and as `name=value` lines otherwise. In the editor, the choice of format moved under **Advanced**.

### Changed

- While the widget editor is open, DeskWidgets shows an icon in the Dock, so a lost window can be found again. It goes away when the editor closes.
- Moving a widget now also changes its `position` to the nearest part of the screen: drag a widget from the top right to the top left and it is anchored there, instead of keeping the top right with a long offset. Dropped in the middle it is centered.
- **Edit Widgets** replaces **Move Widgets**, and opens a shelf at the bottom of the screen with a preview of every widget. Drag one onto the desktop, or click it; drag it back, or press its ✕, to take it off. Search them, right-click to edit or delete one, or start a new one. Your other windows slide to the edges of the screen meanwhile, as when editing the widgets of macOS, and come back when you are done. The screen is no longer dimmed. Clicking the desktop or switching to another app ends editing too. An open editor is closed when you start (it asks first if it has changes you have not saved). The widgets that are off are drawn from one run of their script, at a short distance from each other, and not refreshed while the shelf is open.
- The menu bar menu is much shorter: the list of widgets and the **Edit Widget** and **Delete Widget** submenus are gone, since the shelf does all that.

## [0.1.2] - 2026-12-11

### Changed

- The ✕ beside a widget in **Move Widgets** now only takes it off the desktop. Nothing is deleted: click its name in the menu bar to bring it back. To delete a widget, use **Delete Widget**.

## [0.1.1] - 2026-12-10

Make and arrange widgets without writing any YAML.

### Removed

- **New Example Widget** in the menu bar: **New Widget** does the same and more.

### Added

- While moving widgets you can also resize them by pulling any edge (width or height) or corner (both); a white square appears when the pointer comes near, and the opposite side stays where it is. Two buttons beside each widget open it in the editor (the pencil) or delete it (the red ✕). Drag a side back to the size of its content and it follows the content again; double-click an edge to do that at once. The pointer shows what each part does. The rest of the screen is dimmed meanwhile. When you are done, press **Done** in the bar at the bottom of the screen, or Esc. Only `width`, `height` and, when needed, `offset` change in the file.
- **Start at Login** in the menu bar, so your widgets come back after a restart.
- Undo and redo in the editor (⌘Z, ⇧⌘Z, or the arrows at the bottom).
- **Delete Widget** in the menu bar: after a confirmation, the widget's file goes to the Trash.
- **New Widget** in the menu bar: make a widget without writing any YAML. Pick one of fifteen templates, change its size, background, accent color and position while watching a live preview, and add it to your desktop.
- An element editor in the same window: build a widget from a blank one, or change a template, by adding, reordering and deleting texts, icons, bars, rings, charts, buttons, rows and columns, each with its own settings. Choose where the data comes from in a menu.
- Every slider in the editor has a field next to it, to type the exact value.
- Add your own picture in the editor: **Add > Picture**, then **Choose File…**. It is copied next to your widgets when you save.
- Give a widget an exact width and height in the editor, by pulling any edge or corner of the preview or by typing them under **Dimensions**, or leave it as big as its content.
- Use your own script in the editor: choose **My own script…** as the data, say how often it runs, and pick the values it prints from the menus. The editor asks before running it, and saves a copy with your widgets.
- **Edit Widget** in the menu bar opens any widget in the editor. Widgets made there are updated in place; files written by hand are left untouched, and your changes are saved as a copy that takes their place.
- **Move Widgets**: drag widgets to a new place on their display. Guides appear and the widget snaps into line with the screen's margins and center and with other widgets (hold ⌘ to move freely). Only the `offset` line of the file changes, so comments and formatting stay.

## [0.1.0] - 2026-12-09

The first release.

### Added

- **Widgets on your desktop**, described in a YAML file, on every Space and below your windows. A menu bar app turns each one on or off.
- **Data from your own scripts**, in any language: JSON, text or lines, refreshed on a timer, with a timeout and a clean environment.
- **Live reload**: save a file and the widget updates. A mistake keeps the last good version running and shows the line that is wrong.
- **Building blocks**: text, SF Symbols icons, images with transitions, bars, gauges, line charts, lists, buttons and stacks.
- **Styling**: system materials, colors, gradients, shadows, light and dark themes.
- **Placement** on nine anchor points of any display.
- **Buttons** that open a link, an app or a file, run one of your scripts, or refresh the widget.
- **Command line tool** to create, check, preview and list widgets.
- **Fifteen example widgets** and a ready-made desktop called *Calm*.
- **A guide for AI assistants**, so they can write widgets for you.

### Known limitations

- The app is not signed by Apple: the first time, you have to allow it in **System Settings > Privacy & Security**.
- Widget scripts run with your permissions. Only install widgets you trust.
