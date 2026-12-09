# Components

Every component accepts these style keys: `padding` (number, or `{ top, bottom, leading, trailing, horizontal, vertical }`),
`background` (`{ material, color, gradient, radius }`), `width`, `height`, `opacity` (0–1), `shadow` (`{ color, radius, x, y }`).

| `type` | Keys |
|---|---|
| `vstack` | `spacing`, `alignment` (`leading` `center` `trailing`), `children` |
| `hstack` | `spacing`, `alignment` (`top` `center` `bottom`), `children` |
| `text` | `value`, `font` (`{ size, weight, design }`), `color`, `line_limit` |
| `icon` | `name` (SF Symbol), `size`, `weight`, `color` |
| `bar` | `value`, `max` (default 100), `color`, `bar_height` (default 6) |
| `zstack` | `alignment` (`center` `top` `bottom` `leading` `trailing` `top-leading` `top-trailing` `bottom-leading` `bottom-trailing`), `children` (first child is at the back) |
| `gauge` | `value`, `max` (default 100), `size` (diameter, default 56), `line_width` (default 6), `color`, `label` (text in the middle) |
| `image` | `path` (a file in the widget's folder, relative to the widget file; may be a `{{ template }}`), `fit` (`fit` or `fill`), `radius`. Give it `width`/`height`, or it uses the picture's own size. With `fill` the picture covers the box and the excess is cropped. When the path changes the new picture replaces the old one with `transition`: `fade` (default), `slide`, `scale` or `none`, lasting `duration` seconds (default 0.6, at least 0.05). No animation with Reduce Motion. A missing file, or a path outside the widget's folder, shows a placeholder |
| `sparkline` | `values` (a list of numbers from the data) **or** `value` (one number that is remembered at every refresh) with `points` (how many, default 30, 2–500), `min`, `max` (fixed ends of the scale; default: follow the data), `color`, `line_width` (default 1.5), `fill` (shade under the line). Default size 120×28; set `width`/`height` |
| `list` | `items` (a template that gives a list), `item` (the layout of one entry), `limit` (default 10), `spacing` |
| `button` | `label`, `icon` (SF Symbol), `help`, `size` (default 13), `color`, `look` (`filled` or `plain`), `action` |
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
Colors can be templates. A shadow is drawn inside the widget's own window, so it is cut off at the window's edge (it looks like a hard rectangle). Leave room: put the shadowed component inside an outer stack with `padding` of at least **2 × `radius` + the offset** (`radius: 12, y: 5` needs 29, so use 32 or more). This also applies to a `text` that is the widget's outermost component.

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
