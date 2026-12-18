# Guide for AI agents: writing DeskWidgets widgets

You are helping a user create a desktop widget for **DeskWidgets** (macOS). A widget is a YAML file, plus optionally a script that supplies the data. This page is everything you need. Follow it literally: the YAML and the template language are **closed** (there is no way to express anything not listed here), and the validator tells you when you got it wrong.

Every ```` ```yaml widget ```` block below is validated by the test suite, so you can copy them.

## 1. Work loop

1. Ask the user what they want to see and how often it should refresh, if it is not obvious.
2. Each widget has a folder of its own. Write the widget file to `~/.config/deskwidgets/widgets/<name>/widget.yaml`, and the script, if any, to `~/.config/deskwidgets/widgets/<name>/scripts/<name>.sh`. The folder name should equal the widget's `name:`, which cannot be `scripts` or `images`. (Older widgets are a single `widgets/<name>.yaml` sharing `widgets/scripts/`: leave them as they are.)
3. `chmod +x` the script and run it by hand. Check that it prints valid JSON and exits 0.
4. Run `deskwidgets validate ~/.config/deskwidgets/widgets/<name>/widget.yaml` (one file per call). It prints `file:line:col: error: ...`. Fix and repeat until it prints `✓ ... is valid`.
5. The running app picks the file up by itself within a second (hot reload). If the user sees nothing, see [section 8](#8-when-nothing-appears).

If a file has an error, the app keeps the previous valid version running and lists the error in the menu bar under **Errors**.

## 2. Widget file

```yaml widget
name: hello
position: top-right
offset: { x: -24, y: 24 }
click_through: true

source:
  script: ./scripts/hello.sh
  interval: 5s
  format: json

layout:
  type: text
  value: "{{ greeting | default('...') }}"
```

| Key | Values | Notes |
|---|---|---|
| `name` | letters, digits, `-`, `_` | required; equals the file name; unique |
| `position` | `top-left` `top-right` `bottom-left` `bottom-right` `center` `top-center` `bottom-center` `left-center` `right-center` | default `top-left`. `top-center` = centered horizontally against the top edge; `left-center` = centered vertically against the left edge |
| `offset` | `{ x: N, y: N }` | points from the anchor, see the sign rule below |
| `display` | `main`, `0`, `1`, … or a display name | default `main` |
| `theme` | `system` `light` `dark` | default follows the system |
| `accent` | `#RRGGBB` | color used by `accent` |
| `click_through` | `true` / `false` | `true` for widgets that only display |
| `source` | mapping | optional; without it the widget is static |
| `layout` | one component | required |

**Offset sign rule (a common mistake).** `x` positive moves right and `y` positive moves **down**. From `top-right` use `{ x: -24, y: 24 }`. From `bottom-right` use `{ x: -24, y: -24 }`. On `top-center` use `{ x: 0, y: 24 }`; on `left-center`, `{ x: 24, y: 0 }`. A wrong sign places the widget off screen (the app then lists a warning).

Unknown keys are errors. Do not invent keys.

### `source`

| Key | Default | Notes |
|---|---|---|
| `script` | required | relative path, must stay inside the widget's folder |
| `interval` | `5s` | minimum `500ms`; units `ms` `s` `m` `h`; `never` for no timer (needs `on`) |
| `timeout` | `5s` | the run is killed after this |
| `format` | `auto` | `auto`, `json`, `keys`, `text` or `lines` |
| `on` | none | list of events that run the script at once, besides the interval |

Events (`on:`), for data that changes at a known moment:

| Event | Runs the script when |
|---|---|
| `{ file: ../../notes.txt }` | that file, or anything inside that folder, changes. `~` works; a relative path starts from the widget's folder |
| `power` | the power adapter is plugged in or removed, or the battery's state changes |
| `day` | the date changes |
| `network` | the connection drops, comes back or moves to another network |
| `volumes` | a disk or disk image is mounted, ejected or renamed |
| `apps` | an app opens, quits or comes to the front |
| `displays` | a display is connected or removed, or its resolution changes |
| `appearance` | the Mac switches between light and dark |
| `music` | Music or Spotify starts, pauses or changes song |
| `sound` | the output volume or mute changes, or sound goes to another device |

```yaml
name: inbox
source:
  script: ./scripts/inbox.sh
  interval: 10m          # a safety net; `never` only if the events cover everything the script reads
  on:
    - file: ~/Downloads
layout: { type: text, value: "{{ count | default(0) }} files" }
```

Events close together run the script once, at most once a second. Do not watch a file the script itself writes on every run: it would run again each time. There are no other events.

Pick the interval from how fast the data changes: clock `1s`, CPU `3s`, music `5s`, battery `30s`, weather `10m`. Short intervals cost battery: every run starts a process (`osascript` is the slowest), so use the longest interval that still looks right (the examples use `1s` only for a clock with seconds, `3s` for CPU, `4s` for the slideshow).

What templates see:

| `format` | Data |
|---|---|
| `auto` | `json` when the output starts with `{` or `[`, otherwise `keys` (so leave `format` out for either). `text` and `lines` must be written |
| `json` | the printed object. A non-object becomes `{ "value": <it> }` |
| `keys` | one value per `name=value` line; `cpu.percent=40` is `{{ cpu.percent }}`; `true`/`false` are booleans; other lines are ignored. No lists |
| `text` | `{ "text": "<output>" }` |
| `lines` | `{ "lines": [...], "text": "<output>" }` |

## 3. Components

Every component accepts: `padding` (number or `{ top, bottom, leading, trailing, horizontal, vertical }`), `background` (`{ material, color, gradient, radius }`), `width`, `height`, `opacity` (0–1), `shadow` (`{ color, radius, x, y }`), `rotate` and `visible` (see below).

| `type` | Keys |
|---|---|
| `vstack` | `spacing`, `alignment` (`leading` `center` `trailing`), `children` |
| `hstack` | `spacing`, `alignment` (`top` `center` `bottom`), `children` |
| `zstack` | `alignment` (`center` `top` `bottom` `leading` `trailing` `top-leading` `top-trailing` `bottom-leading` `bottom-trailing`), `children` (first is at the back) |
| `text` | `value`, `font` (`{ size, weight, design }`), `color`, `line_limit` |
| `icon` | `name` (an SF Symbol), `size`, `weight`, `color` |
| `bar` | `value`, `max` (default 100), `color`, `bar_height` (default 6) |
| `gauge` | `value`, `max` (default 100), `size` (default 56), `line_width` (default 6), `color`, `label` |
| `shape` | `shape` (`rect` default, `circle`, `capsule`), `fill`, `stroke` (outline, drawn inside the edge), `line_width` (default 1), `radius` (corners of a `rect`). It fills the room it is given, so set `width` and `height`; with neither `fill` nor `stroke` it is filled with `primary` |
| `image` | `path` (file inside the widget's folder), `fit` (`fit` `fill`), `radius`, `transition` (`fade` default, `none`, `slide`, `scale`: how a new picture replaces the old one when `path` changes), `duration` (seconds, default 0.6), `play` (`none` default, `hover`, `click`) and `frame` (from 1, default 1) for a GIF: it is still on `frame` and moves only while the pointer is over it (`hover`) or between two clicks (`click`), never with Reduce Motion. A widget with a `play` is interactive: `click_through` must be false. No script is needed |
| `sparkline` | `values` (list of numbers from the data) **or** `value` (one number the engine remembers at each refresh, with `points`, default 30), `min`, `max`, `color`, `line_width`, `fill`. Default size 120×28: set `width`/`height` |
| `list` | `items` (template giving a list) **or** `range` (1–120: repeats `item` that many times, no data needed), `item` (layout of one entry), `limit` (default 10, not with `range`), `spacing`, `direction` (`column` default, `row`, `layers`: on top of each other) |
| `button` | `label`, `icon`, `help`, `size`, `color`, `look` (`filled` `plain`), `action` (see below) |
| `folder` | `path` (folder, `~` ok, no templates), `view` (`list` `grid`), `sort` (`modified` default, `name`, `size`, `kind`), `limit` (default 8), `show_hidden`, `columns` (grid, default 4), `detail` (`date` default, `size`, `none`), `drop` (`none` default, `copy`: files dropped on the widget are copied in, never overwriting; only when the user asks for it): a view of a folder that updates by itself; click opens an item, drag takes the file out, right-click shows it in the Finder. Needs `click_through: false`; macOS asks permission for Documents, Downloads and Desktop |
| `field` | `placeholder`, `size`, `look` (`filled` `plain`), `submit` (required): a line the user types. `{ run_script: ./scripts/x.sh }` (optional `args`, `timeout`) gets the text as its **last argument**, then the data refreshes; `{ open_url: "https://site/search?q={{ text }}" }` opens the address with the text percent-encoded in it (the site must be written out before `{{ text }}`, which appears once, with no other template) |
| `console` | `path` (start folder, default `~`, no templates), `rows` (3–60), `size`, `timeout`. A real shell the user types in; there is no key to give it a command. Add one only when the user asks for a terminal, and tell them it runs with their permissions |
| `spacer` | `min_length` |

- Weights: `ultraLight thin light regular medium semibold bold heavy black`. Designs: `default rounded monospaced serif`.
- Colors: `#RRGGBB`, `#RRGGBBAA`, `primary`, `secondary`, `accent`, `white`, `black`, `clear`. Not CSS names: `red` is an error.
- `background.material`: `hudWindow popover menu sidebar headerView sheet windowBackground titlebar selection contentBackground underWindowBackground underPageBackground toolTip fullScreenUI`. **`hudWindow` is always dark.** For a light widget use `popover`, `sidebar` or `windowBackground`.
- `shadow` (all four keys optional; `shadow: {}` is a soft dark shadow one point down) works on any component: use it on `text` placed straight on the wallpaper so it stays readable. `background.gradient` is `{ colors: [2 to 6 colors], angle }` (CSS-like degrees: `180` top to bottom, the default; `90` left to right) and is drawn over `material`/`color`, so use translucent colors (`#RRGGBBAA`) to blend with them. The window grows by itself to make room for shadows, and `position`/`offset` measure from the visible content: no extra `padding` is needed for a shadow.
- `rotate` turns any component around its center, in degrees clockwise: `rotate: { angle: 45 }` (a number or a template such as `"{{ heading }}"`) or `rotate: { clock: hour }` (`minute`, `second`; optional `timezone: Europe/London`). With `clock` the engine reads the time of the Mac and moves the component once a minute (once a second for `second`): no script, no polling, so a clock face costs almost nothing. The turn does not change the room the component takes in the layout. To put a piece at an angle on a round face, make a square `zstack` with `alignment: top`, a fixed `width` and `height`, `rotate` it, and put the piece inside: it sits at the top edge and swings around the center. A hand is the same square holding a long thin `shape` with `padding: { top: … }` so it starts at the center. Turn text back upright with a second `rotate` of the opposite angle on the text. `Examples/widgets/analog-clock.yaml` is a whole clock made this way.
- `visible` is a template: the component is left out of the layout, and takes no room, when it is not true. A missing or empty value is false, so `visible: "{{ w5[0] }}"` hides a row whose first cell is empty. Use it to drop rows or pieces the data does not fill (a calendar of four weeks is shorter than one of six).
- `list` with `range: 12` needs no data: inside `item`, `{{ index }}` counts from 0 and `{{ number }}` from 1. With `direction: layers` the copies sit on top of each other, which is how ticks and numbers go around a dial: `rotate: { angle: "{{ number | times(30) }}" }`.
- A `zstack` with a fixed `width`/`height` keeps its layers where its `alignment` says (`top`, `bottom-trailing`, …), not in the middle.
- `children` is a list of components. `layout` itself is one component, so wrap several in a `vstack`.
- `max` on `bar`/`gauge` is a plain number, never a template.
- `bar.value` and `gauge.value` are templates; `bar` and `gauge` animate unless the user turned on Reduce Motion.
- Font `weight` and `design`, like every number, are literals: a template cannot choose them. Vary the **color** instead.
- `sparkline` has two ways to get numbers: `value: "{{ cpu.percent }}"` (the engine remembers one reading per refresh, `points` of them: no script history needed) or `values: "{{ history }}"` (the script prints a list). Use `min`/`max` for a steady scale (`0`–`100` for percentages).
- `list` repeats `item` for each entry of a list in the data: `items: "{{ processes }}"`, with `{{ item.name }}`, `{{ index }}` (from 0) and `{{ number }}` (from 1) inside `item`. A text-lines source (`format: lines`) gives `{{ lines }}`. Use a `list` instead of writing the same row six times by hand; use `limit` to cap the rows.
- A widget with a `button`, a `field`, a `folder` or a `console` must have `click_through: false` (or leave the key out). With `true`, the validator reports an error.
- Put a `spacer` between items in an `hstack` to push them apart. Text next to a spacer keeps the room it needs.

### Buttons

`action` has exactly one of these keys:

| Key | Does |
|---|---|
| `open_url: "https://..."` | opens an address. Only `http`, `https`, `mailto`, `x-apple.systempreferences`. May contain a template |
| `open_app: Calendar` | opens an app by name or bundle id (fixed text, no template) |
| `open_path: "~/Documents"` | opens a file or folder (fixed text) |
| `run_script: ./scripts/x.sh` | runs a script from the widget's folder, then refreshes the data. Optional `args: [a, b]` (fixed words) and `timeout` (default `10s`) |
| `refresh: true` | runs the data script now |

Optional `optimistic: { name: value }` on a `run_script` button changes data values **at the click**, before the script ends, so a toggle feels instant: `optimistic: { playing: "{{ !playing }}" }` flips `playing` at once and the next real read confirms it. Values are literals or one `{{ }}` expression (`{{ !playing }}` stays a boolean). Use it for toggles (play/pause, on/off) where the icon or text depends on that data; do not use it when you cannot predict the result.

A button needs a `label` or an `icon`; an icon-only button also needs `help` (tooltip and VoiceOver text). There is **no** action that runs a command line or `shell:`: if the user wants something done, put it in a script in the widget's folder and call it with `run_script`. A button script is a script like any other (section 5), and the same safety rules apply (section 9). Only one runs at a time.

**Where templates are allowed (and `mac.*` works in all of them):** `visible`, `text.value`, `icon.name`, `bar.value`, `gauge.value`, `gauge.label`, `rotate.angle`, `sparkline.value`, `sparkline.values`, `list.items`, `image.path`, `button.label`, `button.icon`, `open_url`, `shadow.color`, `gradient` colors and any other color. Nowhere else: `width`, `spacing`, `font.size`, `max` and `position` are literals.

## 4. Templates

`{{ ... }}` reads the script's data. A missing value renders as empty text, so give it a fallback: `{{ temp | default('--') }}`.

| Syntax | Example |
|---|---|
| Path | `{{ cpu.percent }}`, `{{ items[0] }}`, `{{ cpu['name'] }}` |
| Literals | `42`, `'text'`, `"text"`, `true`, `false`, `null` |
| Comparison | `==` `!=` `<` `<=` `>` `>=` |
| Logic | `&&` `\|\|` `!` |
| Ternary | `{{ cpu.percent > 80 ? '#F87171' : '#4ADE80' }}`, chainable |
| Filters | `{{ value \| round(1) }}`; chain with more `\|` |
| Grouping | `( ... )` |

Filters: `round(n)` · `int` · `default(x)` · `date("HH:mm")` or `date("HH:mm", "Europe/London")` (Unix seconds, milliseconds or ISO 8601; the optional second argument is a time zone name) · `upper` · `lower` · `trim` · `truncate(n)` · `times(n)` (multiplies: `{{ number | times(30) }}`, `{{ index | times(-6) }}`).

**There is almost no arithmetic.** The only operation is the `times(n)` filter. `{{ a + b }}`, `{{ x * 100 }}`, function calls, loops, assignments and string concatenation with `+` do not exist. Do the math in the script and print the finished value. To join text, put several templates in one string: `"{{ used }} / {{ total }} GB"`.

Quote YAML strings that contain `{{`: `value: "{{ x }}"`.

**Variables the engine provides (`mac`).** A widget that only needs the time, the battery, the look of the Mac, Low Power Mode, the volume, the connection or the heat needs **no script and no `source`**:

| Variable | Is | Changes |
|---|---|---|
| `mac.time` | the current time, Unix seconds | once a minute, on the minute |
| `mac.hour` | the hour of the day, 0–23, in the Mac's time zone (`{{ mac.hour < 12 ? 'Good morning' : 'Hello' }}`) | once an hour |
| `mac.time_seconds` | the current time, Unix seconds | once a second |
| `mac.battery` | `mac.battery.present` (false on a Mac with no battery), `.level` (0–100), `.charging`, `.plugged_in` (true or false) | when the charge changes |
| `mac.appearance` | `light` or `dark` (`{{ mac.appearance == 'dark' ? 'white' : 'black' }}` for a color) | when the Mac's look changes |
| `mac.low_power` | true while Low Power Mode is on (`visible: "{{ mac.low_power }}"` shows a warning only then) | when it is switched |
| `mac.sound` | `mac.sound.volume` (0–100) and `.muted` (true or false), of the output | when either changes |
| `mac.network` | `mac.network.online` (true or false) and `.kind` (`wifi`, `wired`, `cellular`, `other` or `none`); never which network | when the connection changes |
| `mac.thermal` | `nominal`, `fair`, `serious` or `critical`: how hard the Mac works to stay cool | when it changes |

Use them with `date`: `{{ mac.time | date('HH:mm') }}`, `{{ mac.time | date('EEEE d MMMM') }}`, `{{ mac.time | date('HH:mm', 'Asia/Tokyo') }}` (a second clock). They work in any template (`visible`, `rotate.angle`, colors…). The engine keeps one shared timer for the time and listens to the Mac's own notifications for the others (the charge, the look, Low Power Mode, the volume), each only while a loaded widget reads it, with no process and no polling. A wrong name after `mac.battery.` or `mac.sound.` is a validator error too. **Pick `mac.time` unless the seconds are shown:** `mac.time_seconds` redraws the widget every second and uses roughly fifty times the processor time of a widget that changes once a minute. `mac` is a reserved name: a script cannot use it for its own data, and `mac.anything_else` is a validator error. The user can see this list, with what each gives right now and a Copy button, in the menu bar under **Variables**: point them there. For a clock face with hands, `rotate: { clock: … }` does the same job without any template.

Text that looks like a number (`"37"`) compares and rounds like a number.

## 5. Script contract

- Starts with a shebang (`#!/bin/sh`, `#!/usr/bin/env python3`), is executable, lives **inside the widget's folder** (`scripts/` next to the YAML).
- Prints the data on **stdout** (≤ 1 MB) and exits **0**. stdin is closed.
- Finishes before `timeout`. Do not start background processes: all of them are killed when the script exits.
- Runs with a **clean environment**: only `PATH` (`/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin`), `HOME`, `USER`, `LANG`, `TMPDIR`, `TZ`, `DESKWIDGETS_WIDGET_NAME`, `DESKWIDGETS_CONFIG_DIR`. Tokens from the user's shell are not there.
- **Put `export LC_ALL=C` at the top of any script that prints decimals**: in an Italian or French locale `awk`/`printf` print `12,5`, which is invalid JSON.
- In `sh` scripts, write `${var}` (with braces) whenever a variable is followed by a non-ASCII character such as `●` or `·`: in a UTF-8 locale `$var●` is read as one long variable name.
- Print numbers as JSON numbers (`12.5`, not `"12.5 %"`), booleans as `true`/`false`. Escape quotes and backslashes in strings; prefer `jq -n --arg` or Python's `json.dumps` over hand-built JSON when text comes from outside.
- If a needed tool is missing or the data is unavailable, **still exit 0** and print `{"error": "short human message"}`; the widget then shows the message. A non-zero exit shows the last good data and logs an error.
- Make as few calls as possible. Avoid heavy tools (`system_profiler`, `top` without `-l 1`) on short intervals.

Useful macOS data sources: `pmset -g batt` (battery), `vm_stat` + `sysctl hw.memsize` (memory), `ps -A -o %cpu=` (CPU), `osascript` (Music/Spotify, needs the user's permission), `icalBuddy` (calendar, `brew install ical-buddy`), `curl` (network: see below), `plutil -extract` (read JSON/plist without `jq`; `jq` is also at `/usr/bin/jq`).

## 6. Recipes

Static, no script:

```yaml widget
name: greeting
position: center
layout:
  type: text
  value: Hello
  font: { size: 28, weight: bold }
  padding: 16
  background: { material: hudWindow, radius: 14 }
```

A label with a value and a coloured bar:

```yaml widget
name: disk
position: bottom-left
offset: { x: 24, y: -24 }
click_through: true
source:
  script: ./scripts/disk.sh   # prints {"used_percent": 63.2, "free_gb": 180}
  interval: 5m
layout:
  type: vstack
  alignment: leading
  spacing: 6
  padding: 14
  width: 200
  background: { material: hudWindow, radius: 14 }
  children:
    - type: hstack
      children:
        - { type: icon, name: internaldrive, size: 13, color: secondary }
        - { type: text, value: Disk, font: { size: 12, weight: medium }, color: secondary }
        - { type: spacer }
        - { type: text, value: "{{ free_gb | round(0) }} GB free", font: { size: 12, weight: semibold } }
    - type: bar
      value: "{{ used_percent }}"
      color: "{{ used_percent > 90 ? '#F87171' : used_percent > 75 ? '#FBBF24' : '#4ADE80' }}"
```

A circular gauge with the number in the middle:

```yaml widget
name: cpu-gauge
position: top-left
offset: { x: 24, y: 24 }
click_through: true
source: { script: ./scripts/cpu.sh, interval: 3s }   # prints {"percent": 17.5}
layout:
  type: vstack
  spacing: 4
  padding: 14
  background: { material: hudWindow, radius: 14 }
  children:
    - type: gauge
      value: "{{ percent }}"
      size: 64
      line_width: 7
      color: "{{ percent > 85 ? '#F87171' : '#4ADE80' }}"
      label: "{{ percent | round(0) }}"
    - { type: text, value: CPU, font: { size: 11, weight: medium }, color: secondary }
```

Showing an icon that depends on the data, and a message when the script reports an error:

```yaml widget
name: status
position: top-right
offset: { x: -24, y: 24 }
click_through: true
source: { script: ./scripts/status.sh, interval: 30s }   # prints {"ok": true, "message": "All good"} or {"error": "..."}
layout:
  type: hstack
  spacing: 10
  padding: 14
  background: { material: hudWindow, radius: 14 }
  children:
    - type: icon
      name: "{{ ok ? 'checkmark.circle.fill' : 'exclamationmark.triangle.fill' }}"
      size: 24
      color: "{{ ok ? '#4ADE80' : '#FBBF24' }}"
    - type: text
      value: "{{ error ? error : message }}"
      font: { size: 14, weight: semibold }
      line_limit: 2
```

A button that runs a script and one that opens an app (the widget must not be click-through):

```yaml widget
name: player
position: bottom-left
offset: { x: 24, y: -24 }
click_through: false
source: { script: ./scripts/now.sh, interval: 5s }   # prints {"playing": true, "title": "Song"}
layout:
  type: hstack
  spacing: 8
  padding: 12
  background: { material: hudWindow, radius: 14 }
  children:
    - { type: button, icon: backward.fill, help: Previous, look: plain, action: { run_script: ./scripts/control.sh, args: [previous] } }
    - type: button
      icon: "{{ playing ? 'pause.fill' : 'play.fill' }}"
      help: Play or pause
      look: plain
      action: { run_script: ./scripts/control.sh, args: [playpause] }
      optimistic: { playing: "{{ !playing }}" }
    - { type: button, icon: forward.fill, help: Next, look: plain, action: { run_script: ./scripts/control.sh, args: [next] } }
    - { type: text, value: "{{ title | default('') }}", font: { size: 13, weight: medium }, line_limit: 1 }
    - { type: button, label: Music, action: { open_app: Music } }
```

Time from a timestamp (the script prints `{"time": 1796819135}`; `date` formats it):

```yaml widget
name: clock
position: top-right
offset: { x: -24, y: 24 }
click_through: true
source: { script: ./scripts/clock.sh, interval: 1s }
layout:
  type: text
  value: "{{ time | date('HH:mm:ss') | default('--:--:--') }}"
  font: { size: 34, weight: semibold, design: rounded }
  padding: { horizontal: 18, vertical: 14 }
  background: { material: hudWindow, radius: 14 }
```

Working, tested widgets with their scripts are in `Examples/widgets/`: copy their structure (`clock`, `calendar`, `slideshow`, `pomodoro`, `notes`, `quick-note`, `quick-search`, `downloads`, `folder-icons`, `system-history`, `top-processes`, `network`, `photo-of-the-day`, `system`, `system-gauges`, `battery`, `now-playing`, `weather`, `next-event`, `analog-clock`). `gif` is a single `image` with `play: hover` and no script (put your own GIF in `images/`); `slideshow` shows a square photo frame: a script chooses the file, `image` shows `"{{ image }}"` with `fit: fill`, and `button`s step through. `pomodoro` shows state kept between runs: a small file in `$TMPDIR` that the button script writes and the data script reads, with an optimistic play/pause icon. `notes` shows a widget over the user's own text file: the data script reads it, a button script edits it (`open_path` opens it in an editor), and the list is one multi-line string so the widget shrinks when it is short. `network` computes a rate from the change of counters between two runs (previous values kept in `$TMPDIR`). `photo-of-the-day` downloads a photo next to the widget (a script may write inside the widget's folder) and shows it with `image`; it keeps a cache, works offline with the last photo, and prints the photo credit. `Examples/setups/calm/` shows a whole coordinated desktop (frosted glass = `material` plus a light `gradient`, text with `shadow`): copy its look when the user wants something pretty. `system-history` draws sparklines from numbers the engine remembers; `top-processes` is a `list` over an array the script prints. `analog-clock` needs no script: shapes, `rotate`, `clock`, and `list` with `range`. `calendar` shows how to lay out a grid when templates have no loops: the script prints fixed keys (`w0[0]` … `w5[6]`) and the YAML lists every cell.

## 7. Validator messages and what they mean

| Message (abridged) | Fix |
|---|---|
| `unknown key 'valu' in text (allowed: ...)` | a typo or an invented key; use one from the list in the message |
| `invalid position 'bottom_right' (expected one of: ...)` | use `bottom-right` (hyphen) |
| `invalid template in value: unexpected character '+'` | no arithmetic: compute it in the script |
| `invalid template in value: unknown filter 'foo' (available: ...)` | only the listed filters exist |
| `invalid color 'red'` | use `#RRGGBB` or a named color from section 3 |
| `max must be a number` | `max` is a literal number, not a template |
| `script '../x.sh' is outside the widget's folder` | move the script into `scripts/` next to the YAML |
| `this widget has a button, so click_through must be false` | remove `click_through: true` |
| `a button with only an icon needs 'help'` | add `help: "what it does"` |
| `optimistic only applies to a run_script action` | move `optimistic` to a button whose action is `run_script` |
| `open_url '...' is not allowed` | only `http`, `https`, `mailto` and system-settings addresses |
| `action takes only one of ...` | keep a single key in `action` |
| `script not found` (warning) | the path in `source.script` does not exist yet |
| `script is not executable` (warning) | `chmod +x` it |

## 8. When nothing appears

1. Is the app running (grid icon in the menu bar)? If the icon shows a warning triangle, open **Errors**: it names the file and line.
2. Is the widget outside the screen? Check the sign of `offset` ([section 2](#2-widget-file)).
3. Is it disabled? The menu lists every widget with a checkmark.
4. Does the file name equal `name:`? Is another widget using the same `name` (the second is ignored)?
5. Does the script work by hand with the same minimal environment? `env -i PATH=/usr/bin:/bin HOME="$HOME" ./scripts/x.sh`.

## 9. Safety: what you must tell the user

- **Scripts run with the user's permissions and are not sandboxed.** Before installing a script, tell the user in a sentence what it reads and what it does. Never write a script that deletes, uploads or modifies files, uses `sudo`, or downloads and runs code.
- DeskWidgets itself makes no network requests. If a script uses the network (`curl`), say so explicitly, say which host receives what (for example the user's location and IP address), and keep the call to the minimum interval that makes sense. Prefer no network.
- Do not put secrets (API keys, tokens) in a widget or script that might be shared. Read them from a file the user controls and say where.
- `deskwidgets validate` warns about risky patterns such as `curl | sh`. It is a heuristic, **not a sandbox**: a clean result does not mean a script is safe.
- A button runs a script on a click, with the user's permissions: say in a sentence what each button does, and never make a button delete, upload or change files without the user asking for exactly that.
- Do not turn on `allow_scripts_outside_widget_folder` in `config.yaml` to make a script work; move the script instead.
- To share a widget, `deskwidgets export <name>` makes a `.deskwidget` file (scripts must be in `scripts/`, pictures in `images/`; `--add` includes a file only a script names). Tell the user which printed lines may be personal. Leave `deskwidgets install` to the user: it asks them to trust the scripts, so do not answer it for them.

## 10. Do not

- Invent keys, components (`html`, `chart`, `table`), actions (`shell`, `command`), filters or template syntax.
- Use arithmetic (other than `times(n)`), string `+`, or functions in `{{ }}`.
- Put a `{{ }}` in `max`, `width`, `font.size`, `spacing` or `position`.
- Use CSS color names or `rgb()`.
- Forget `export LC_ALL=C` in scripts that print decimals.
- Name the file differently from `name:`.
- Leave the user with an unvalidated widget.
