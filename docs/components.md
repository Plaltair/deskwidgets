# Components

Every component accepts these style keys: `padding` (number, or `{ top, bottom, leading, trailing, horizontal, vertical }`),
`background` (`{ material, color, gradient, radius }`), `width`, `height`, `opacity` (0–1), `shadow` (`{ color, radius, x, y }`), `rotate` (`{ angle }` or `{ clock }`: see Shapes and rotation), `visible` (a `{{ template }}`: the component is hidden, and takes no room, when it gives nothing, `false`, `0` or empty text).

| `type` | Keys |
|---|---|
| `vstack` | `spacing`, `alignment` (`leading` `center` `trailing`), `children` |
| `hstack` | `spacing`, `alignment` (`top` `center` `bottom`), `children` |
| `text` | `value`, `font` (`{ size, weight, design }`), `color`, `line_limit` |
| `icon` | `name` (SF Symbol), `size`, `weight`, `color` |
| `bar` | `value`, `max` (default 100), `color`, `bar_height` (default 6) |
| `zstack` | `alignment` (`center` `top` `bottom` `leading` `trailing` `top-leading` `top-trailing` `bottom-leading` `bottom-trailing`), `children` (first child is at the back) |
| `gauge` | `value`, `max` (default 100), `size` (diameter, default 56), `line_width` (default 6), `color`, `label` (text in the middle) |
| `image` | `path` (a file in the widget's folder, relative to the widget file; may be a `{{ template }}`), `fit` (`fit` or `fill`), `radius`. Give it `width`/`height`, or it uses the picture's own size. With `fill` the picture covers the box and the excess is cropped. When the path changes the new picture replaces the old one with `transition`: `fade` (default), `slide`, `scale` or `none`, lasting `duration` seconds (default 0.6, at least 0.05). No animation with Reduce Motion. A **GIF** (or another picture with several frames) is still by default: `frame` is the one it shows (from 1, default 1), and `play` makes it move: `hover` while the pointer is over it, `click` between two clicks (a click starts it, the next one stops it); `none` is the default. It goes back to `frame` when it stops, never moves with Reduce Motion, and needs `click_through: false` when it has a `play`. Nothing runs while it is still. A missing file, or a path outside the widget's folder, shows a placeholder |
| `sparkline` | `values` (a list of numbers from the data) **or** `value` (one number that is remembered at every refresh) with `points` (how many, default 30, 2–500), `min`, `max` (fixed ends of the scale; default: follow the data), `color`, `line_width` (default 1.5), `fill` (shade under the line). Default size 120×28; set `width`/`height` |
| `shape` | `shape` (`rect` default, `circle`, `capsule`), `fill`, `stroke`, `line_width` (default 1), `radius` (corner of a `rect`). Give it `width`/`height`. See Shapes and rotation |
| `list` | `items` (a template that gives a list) **or** `range` (repeat `item` that many times, 1–120), `item` (the layout of one entry), `limit` (default 10), `spacing`, `direction` (`column` default, `row`, `layers`: all entries on top of each other, for the ticks of a dial) |
| `button` | `label`, `icon` (SF Symbol), `help`, `size` (default 13), `color`, `look` (`filled` or `plain`), `action` |
| `folder` | `path` (a folder, `~` allowed, no templates), `view` (`list` default or `grid`), `sort` (`modified` default, `name`, `size`, `kind`), `limit` (default 8), `show_hidden` (default false), `columns` (grid, default 4), `detail` (list: `date` default, `size`, `none`), `drop` (`none` default or `copy`). See Folders |
| `field` | `placeholder` (the hint, default "Type here…"), `size` (default 13), `look` (`filled` default, or `plain`: only the text), `submit` (required: `run_script` or `open_url`). See Text fields |
| `console` | `path` (where it starts, default `~`, no templates), `rows` (visible lines, 3–60, default 10), `size` (default 12), `timeout` (default `60s`). A real shell: see Consoles |
| `spacer` | `min_length` |

Font weights: `ultraLight thin light regular medium semibold bold heavy black`. Designs: `default rounded monospaced serif`.
Materials: `hudWindow popover menu sidebar headerView sheet windowBackground titlebar selection contentBackground underWindowBackground underPageBackground toolTip fullScreenUI`.

`bar` and `gauge` animate when the value changes, unless **Reduce Motion** is on. With **Increase Contrast** on, tracks are stronger and `secondary` text becomes full-strength.

The `hudWindow` material is always dark: for a light widget use `popover`, `sidebar` or `windowBackground`.

## Shadow and gradient

`shadow` puts a soft shadow behind whatever the component draws: the letters of a `text`, an `icon`, a picture, or the background of a stack.
All four keys are optional (`shadow: {}` gives a soft dark shadow one point below):

```yaml
- { type: text, value: "{{ time }}", font: { size: 64, weight: thin }, color: white, shadow: { color: "#00000099", radius: 8, y: 2 } }
```

A `background` can have a `gradient` of 2 to 6 colors (translucent colors let the `material` or `color` underneath show through):

```yaml
background:
  material: hudWindow
  gradient: { colors: ["#FF6B6B33", "#60A5FA33"], angle: 135 }   # CSS-like angle: 180 top to bottom (default), 90 left to right
  radius: 20
```

`angle` is in degrees: 0 runs bottom to top, 90 left to right, 180 top to bottom, 270 right to left, 135 from the top-left corner to the bottom-right one.
Colors can be templates. The widget's window grows by itself to leave room for the shadows (about twice the `radius`, moved by `x`/`y`), minus any `padding` the shadow already has around it. `position` and `offset` still measure from the visible content, not from the shadow, so you do not have to think about it.

## Folders

A `folder` shows what is in a folder, like a small Finder window, and follows it as it changes (a new download appears by itself). It is **read only** unless you ask for `drop: copy`: clicking an item opens it with its default app, dragging an item takes the file out (onto the desktop, into a mail), and right-click offers **Show in Finder** and **Copy Path**. It never moves, renames or deletes anything, and a folder inside it is opened in the Finder, not entered.

**Dropping files in.** With `drop: copy`, files dragged onto the widget are **copied** into the folder: the originals stay where they are, a name that is taken becomes `name 2.ext` (nothing is ever overwritten), and a folder is never copied into itself. While a file is over the widget it shows a dashed outline. There is no `move`. It is off unless the widget says so.

```yaml
- type: folder
  path: "~/Downloads"
  sort: modified
  limit: 6
  detail: date           # or size, or none
```

`view: grid` shows icons with their names (`columns` of them), with a preview for pictures. The path is written in the widget, with no templates. A widget with a folder needs `click_through: false`. For Documents, Downloads or Desktop macOS asks, the first time, to let DeskWidgets read them; if you refuse, the widget says so. Examples: `downloads`, `folder-icons`.

## Text fields

A `field` is a line the user types. Click it, type, press Return: the text goes to the script named by `submit` as its **last argument**, the field empties, and the widget's data refreshes. The text is one argument, never part of a command line, so quotes, `;` or `$(…)` in it are just characters.

```yaml
- type: field
  placeholder: "Add a task and press Return"
  submit: { run_script: ./scripts/notes-add.sh }
```

```sh
#!/bin/sh
# $1 is what the user typed
printf '%s\n' "- [ ] $1" >> "$DESKWIDGETS_CONFIG_DIR/notes.txt"
```

`submit` can instead be an `open_url` that holds `{{ text }}` once, to search or look something up. The typed text is percent-encoded, and the site must be spelled out before it (`https://…/` or `https://…?`), so what is typed can never change where the address goes:

```yaml
- type: field
  look: plain            # no background of its own, for a widget that is already a capsule
  placeholder: "Search the web"
  submit: { open_url: "https://www.google.com/search?q={{ text }}" }
```

Nothing else is allowed in `submit`. A widget with a field needs `click_through: false`. The widget takes the keyboard when the field is clicked, without bringing DeskWidgets in front of your other apps. The `quick-note` example is a to-do list with a field, and `quick-search` is a search capsule.

## Consoles

A `console` is a small shell on the desktop: click it, type a command, press Return and read what it prints. Arrows go back through what you typed, `clear` empties it, and the stop button ends a command that is still running.

```yaml
- type: console
  path: "~/Projects"
  rows: 12
```

**It is a real shell, with your permissions**, and anyone at your unlocked Mac can use it. Only you can type in it: the widget file has no key to fill in or start a command, and scripts and their data cannot write to it. It does not run in the editor or in previews.

It is not a full terminal. Each command runs in its own `zsh` login shell, so `cd` is remembered but variables and aliases are not. A command that asks for input (an editor, a password prompt) stops with an error, background jobs end with the command, colors are removed, and a command still running after `timeout` is stopped. A widget with a console needs `click_through: false`; the `console` example is one.

## Buttons

A button does one thing when clicked, chosen with `action` (exactly one of these keys):

| Action | What it does |
|---|---|
| `open_url: "https://…"` | Opens an address in the default app. Allowed: `http`, `https`, `mailto`, `x-apple.systempreferences`. May use `{{ }}` (the filled-in address is checked again on click) |
| `open_app: Calendar` | Opens an app by name, or by bundle identifier (`com.apple.iCal`) |
| `open_path: "~/Documents"` | Opens a file or folder with its default app |
| `run_script: ./scripts/x.sh` | Runs a script from the widget's folder, then refreshes the widget's data. Optional `args: [next]` (plain words, no shell) and `timeout` (default 10s) |
| `refresh: true` | Runs the widget's data script now |

```yaml
- type: button
  icon: forward.fill
  help: Next track          # tooltip, and what VoiceOver reads (required if there is no label)
  look: plain
  action: { run_script: ./scripts/player.sh, args: [next] }
```

**Instant feedback with `optimistic`.** Reading the new state back takes a moment (for a music player, about a third of a second), so a button that toggles something can show the result at once:

```yaml
- type: button
  icon: "{{ playing ? 'pause.fill' : 'play.fill' }}"
  help: Play or pause
  action: { run_script: ./scripts/player.sh, args: [playpause] }
  optimistic: { playing: "{{ !playing }}" }
```

At the click, `playing` is set to the opposite of its current value, the icon flips, and the script runs. The next real read of the data replaces the guess, so it is corrected if the script did something else. Values are literals (`true`, `5`, `Paused`) or a single `{{ }}` expression over the current data (`{{ !playing }}` gives a true/false, not text). Keys are top-level data names. It only works with `run_script`. If the script fails, the old values come back and the error is listed. While the script runs, other clicks on the button are ignored and background reads are paused, so the guess is not undone by a read that started earlier.

- A widget with a button needs **`click_through: false`** (the default); with `true` the validator reports an error.
- Only one button script runs at a time per widget: a click while it is still running is ignored.
- Button scripts follow the same rules as data scripts: they must live in the widget's folder, run with a clean environment and are stopped at the timeout. `validate` checks them too.
- There is no way to run a command line: only these actions.

## Sparkline

A small line chart. Two ways to feed it:

```yaml
# 1. DeskWidgets remembers the number: the last 40 readings, one per refresh
- { type: sparkline, value: "{{ cpu.percent }}", points: 40, min: 0, max: 100, fill: true, width: 200, height: 36 }

# 2. The script prints the history itself, as a list: {"history": [3, 5, 4, 9]}
- { type: sparkline, values: "{{ history }}", width: 200, height: 36 }
```

With `value`, the history starts empty when the widget (re)loads and fills up as the data refreshes, so a 3 s interval with
40 points shows the last 2 minutes. Entries that are not numbers are skipped. Without `min` and `max` the line is scaled to its own
lowest and highest value, so a flat line sits in the middle; fix both to keep the scale steady. `color` may be a template.

## Lists

A `list` repeats its `item` layout for each entry of a list in the data:

```yaml
# data: {"events": [{"title": "Standup", "time": "10:00"}, {"title": "Lunch", "time": "13:00"}]}
- type: list
  items: "{{ events }}"
  limit: 5
  spacing: 4
  item:
    type: hstack
    children:
      - { type: text, value: "{{ item.time }}" }
      - { type: text, value: "{{ item.title }}" }
```

Inside `item`, templates see the widget's data plus three names: `item` (the entry: an object, or a plain text or number),
`index` (0, 1, 2…) and `number` (1, 2, 3…). A `source` with `format: lines` gives `{{ lines }}`, a list of text lines, ready for `items`.
If `items` is not a list, nothing is shown. `item` can hold any component, buttons included; a button in a list that uses `item`
in its `open_url` opens a different address for each row. The list takes only as many rows as there are entries, up to `limit`.

## Shapes and rotation

A `shape` is a plain rectangle, circle or capsule with a `fill` and/or an outline (`stroke`, `line_width`). Colors can be templates.

`rotate` turns any component around its center, after its size is set. Give it either an `angle` (degrees, may be a template) or a `clock`, not both:

```yaml
- { type: shape, shape: capsule, fill: white, width: 4, height: 60, rotate: { angle: 45 } }            # a fixed angle
- { type: shape, shape: capsule, fill: white, width: 4, height: 60, rotate: { angle: "{{ angle }}" } }  # from the data
- { type: shape, shape: capsule, fill: white, width: 4, height: 60, rotate: { clock: minute } }         # follows the Mac's time
```

`clock` is `hour`, `minute` or `second` (with an optional `timezone`, for example `Europe/London`). The hands move by themselves, with no script and no timer of ours: the hour and minute hands once a minute, the second hand once a second (it ticks; it does not sweep, because sweeping would redraw the screen 60 times a second). A `list` with `range` and `direction: layers`, each entry turned by `rotate: { angle: "{{ index | times(30) }}" }`, draws the 12 marks of a dial. The `analog-clock` example is built this way; a `zstack` with a fixed size keeps its layers centered.

## Variables from DeskWidgets

Templates can read `mac.time`, `mac.hour` and `mac.time_seconds` (the time), `mac.battery` (`.level`, `.charging`, `.plugged_in`, `.present`), `mac.appearance` (`light` or `dark`), `mac.low_power`, `mac.sound` (`.volume`, `.muted`), `mac.network` (`.online`, `.kind`: `wifi`, `wired`, `cellular`, `other` or `none`) and `mac.thermal` (`nominal`, `fair`, `serious` or `critical`): values DeskWidgets keeps up to date, so a clock, a battery, a volume or a connection indicator needs no script. They change when the Mac says so, with no polling. The set is closed and read-only, and needs no permission. See the **Variables** window in the menu bar for each one, what it costs and examples you can copy (its cards start closed every time it opens). The editor's preview shows them live too. A widget with a script can use them too; `mac` is a reserved name, so a script's own `mac` key is hidden.
