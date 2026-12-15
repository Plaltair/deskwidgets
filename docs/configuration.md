# Configuration reference

Widgets live in `~/.config/deskwidgets/widgets/` (or `$XDG_CONFIG_HOME/deskwidgets/widgets`). Each one has a folder of its own, with everything it needs:

```
widgets/weather/
  widget.yaml     the widget
  scripts/        its scripts
  images/         its pictures
```

The folder should be named after the widget (`scripts` and `images` are reserved). A single `widgets/<name>.yaml` file, with its scripts in `widgets/scripts/`, as made by earlier versions, is read too.

Unknown keys are errors, so typos are caught by `deskwidgets validate`.

| Key | Type | Default | Notes |
|---|---|---|---|
| `name` | text | required | Letters, numbers, `-`, `_` |
| `position` | `top-left` `top-right` `bottom-left` `bottom-right` `center` `top-center` `bottom-center` `left-center` `right-center` | `top-left` | Relative to the display's visible frame. `top-center` is centered horizontally against the top edge, `left-center` centered vertically against the left edge, and so on. The words may come in either order: `center-right` is the same as `right-center` |
| `offset` | `{ x, y }` | `0, 0` | Points. Positive `y` moves down |
| `display` | `main`, index (`0`, `1`…) or display name | `main` | See [Displays](#displays) |
| `theme` | `system` `light` `dark` | global `theme` | Appearance of this widget |
| `accent` | `#RRGGBB` | global `accent` | Color for `accent`, default bar/gauge tint |
| `click_through` | bool | `false` | Mouse events pass through the widget. Must be `false` if the widget has a `button` |
| `source` | mapping | none | See below and [writing scripts](writing-scripts.md) |
| `layout` | node | required | See [components](components.md) |

## Displays

`display: main` is the display with the menu bar. `display: 1` is the second display in the system's list (`0` is the main one). `display: "LG UltraFine"` matches the display's name from System Settings, ignoring case.

Placement uses the display's visible area (below the menu bar, beside the Dock), so `position: top-right` with `offset: { x: -24, y: 24 }` leaves 24 points from the corner of the usable area.

If any part of a widget ends up outside its display, the menu bar icon turns into a warning triangle and **Errors** lists it (the widget file opens when you click it). The usual cause is a sign: on a bottom or right anchor, use a negative `y` or `x`.

If the display you asked for is **not connected**, the widget moves to the main display instead of disappearing, and moves back as soon as that display returns. Widgets follow size changes too: when a text grows, the widget stays anchored to its corner.

## `source`

| Key | Default | Notes |
|---|---|---|
| `script` | required | Relative to the widget file. Must stay inside the widget's folder |
| `interval` | `5s` | `500ms` minimum. Units: `ms`, `s`, `m`, `h`. Or `never`: no timer, only the events in `on` (at least one), plus a read at start and on wake |
| `timeout` | `5s` | |
| `format` | `auto` | `auto`, `json`, `keys`, `text` or `lines`: see [writing scripts](writing-scripts.md) |
| `on` | none | Events that run the script at once, such as `[power, day]`: see [when a script runs](writing-scripts.md#when-the-script-runs) |

## Colors

`#RRGGBB`, `#RRGGBBAA`, `primary`, `secondary`, `accent`, `white`, `black`, `clear`, or a `{{ template }}` that resolves to one of these.

Templates (`{{ }}`) are described in [writing scripts](writing-scripts.md).

## Hot reload

The menu bar app watches the config folder. Save a file and the change is applied within a fraction of a second, without restarting anything:

- **Edit** a widget file: only the widgets whose definition changed are restarted.
- **Add / delete** a widget's folder or file: the widget appears / disappears.
- **Typo or invalid file**: the **last valid version keeps running** and the error is listed in the menu under *Errors*, with file, line and column (click it to open the file). Fix the file and the error clears by itself.
- Two files with the same `name`: the second one is reported and ignored.
- Script failures (non-zero exit, timeout, invalid output) are listed too; the widget keeps its last data.

Scripts are not watched: they run fresh on every refresh, so edits apply on the next tick.

## `config.yaml` (optional)

Global settings in `~/.config/deskwidgets/config.yaml`. Unknown keys are errors; an invalid file keeps the previous settings.

| Key | Default | Notes |
|---|---|---|
| `refresh_floor` | `500ms` | No widget refreshes faster than this |
| `allow_scripts_outside_widget_folder` | `false` | Lets `source.script` point outside the widget's folder. Leave off unless you know why you need it |
| `battery_interval_multiplier` | `1` | On battery, scripts run only every Nth tick (`3` = three times less often) |
| `max_concurrent_scripts` | `3` | At most this many widget scripts read data at the same moment; the others wait their turn. Button and field scripts never wait |
| `theme` | `system` | `system` follows light/dark live; or force `light` / `dark` for all widgets |
| `accent` | system accent | `#RRGGBB` used for `accent` colors and as the default tint of bars and gauges |
| `font` | none | `{ design: default\|rounded\|monospaced\|serif, scale: 0.5–3 }`. `design` applies to text that sets none; `scale` multiplies all font and icon sizes |

## Menu bar app

The menu has *Manage Widgets*, *New Widget*, *Install Widget*, the *Errors* list, *Reload All*, *Open Config Folder*, *Variables* (the values DeskWidgets provides to templates, such as the time, each with a Copy button; every card starts closed each time the window opens), *Diagnostics*, *Start at Login* and *Quit*. The icon turns into a warning triangle while there are errors.

**Many widgets with scripts.** Each widget runs its script on its own timer, started at a different point of its interval so they do not all tick together, and at most `max_concurrent_scripts` (default 3) run at once; the others wait their turn. *Diagnostics* shows, for every widget, how often its script runs, how long it takes, how much of the time it is busy, how long it waited, and how many reads were late or failed, plus the events it listens to and how many reads they started: look there first when the Mac feels busy, then raise that widget's `interval` or make its script faster. Scripts started by a button or a field never wait.

*New Widget* opens the editor in two steps. In the first you only choose: the templates (and *Blank widget*, which starts with a title and the time and runs no script) are on the left, and the preview shows the one you pick. *Customize* goes to the second step, with the elements on the left, the preview and the settings on the right; *Templates* goes back, and choosing another template asks first if you would lose changes. In the second step each row or column in the list has an arrow that hides what is inside it, the selected element has a dashed outline in the preview, and clicking the selected row again, or an empty spot of the canvas, selects nothing. *Insert a value* replaces the text of a *Text* element with the value you choose. The preview keeps the variables from DeskWidgets (`mac.*`) up to date for the elements you are editing, as the desktop does.

The pencil beside a widget in *Manage Widgets*, or *Edit…* when you right-click it in the shelf, opens it in the visual editor (straight to the second step, with no template to choose). A file the editor wrote, and nobody changed by hand since, is updated in place. Any other file stays as it is: the editor saves a copy under a new name and turns the original off.

In the editor, *Data > My own script…* takes any script that starts with `#!`. One from outside the widget's folder is copied into its `scripts/` when you save (an existing file is never overwritten), so later changes to the original are not picked up. The values it prints are offered in the editor's menus once you have shown the live data.

A picture chosen in the editor (*Add > Picture > Choose File…*) is copied into the widget's `images/` when you save; an existing file is never overwritten.

While *Manage Widgets* is checked, the windows of other apps slide to the edges of the screen, as with *Show Desktop* (they come back when you are done), widgets float above other windows and can be dragged (their buttons do nothing until you are done: press *Done*, press Esc, click the desktop, switch to another app, or uncheck it). Starting it closes the widget editor if one is open, after asking when there are unsaved changes.

A shelf at the bottom of the screen shows your widgets, on the desktop or not used, and the ready-made ones. Drag one onto the desktop, or click it to put it where its file says; drag it back into the shelf, or click it again, to take it off (the choice is remembered across launches). Right-click one of yours to edit it, export it or move it to the Trash (its whole folder, if it has one). Drag the bar under the previews to move the shelf out of the way. To draw the preview of a widget that is off, only scripts that come with DeskWidgets, unchanged, and that neither use the internet nor need a permission are run, once each, when the shelf opens: they do not keep refreshing while it is open.

Dropping a widget rewrites only the `position` and `offset` in its file, and the widget stays on its display. The `position` is the part of the screen it was dropped in (a corner, or a centered one when it sits in the middle), so the offset stays small.

While you drag, the widget snaps to the edges and center of the screen, to a 24-point margin, to the edges and centers of other widgets, and next to them with a 12-point gap; pink lines show what it is aligned with, and a label shows the offset. Hold ⌘ to move it freely.


In the same mode you can resize a widget by pulling any of its edges (width or height) or corners (both). A white square appears when the pointer comes near, and the opposite side stays where it is. This sets `width` and `height` on the outermost element of `layout`, and changes `offset` when the widget has to move to keep that side in place. A side dragged down to the size of its content is removed from the file, so it follows the content again (double-click an edge to do it at once). Beside each widget, the pencil leaves this mode and opens the widget in the editor, and the red ✕ takes it off the desktop. The file stays, and the widget stays in the shelf.