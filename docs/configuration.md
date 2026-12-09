# Configuration reference

Widgets live in `~/.config/deskwidgets/widgets/*.yaml` (or `$XDG_CONFIG_HOME/deskwidgets/widgets`).
Unknown keys are errors, so typos are caught by `deskwidgets validate`.

| Key | Type | Default | Notes |
|---|---|---|---|
| `name` | text | required | Letters, numbers, `-`, `_` |
| `position` | `top-left` `top-right` `bottom-left` `bottom-right` `center` | `top-left` | Relative to the display's visible frame |
| `offset` | `{ x, y }` | `0, 0` | Points. Positive `y` moves down |
| `display` | `main`, index (`0`, `1`…) or display name | `main` | Applied in milestone 5 |
| `click_through` | bool | `false` | Mouse events pass through the widget |
| `source` | mapping | none | See below and [writing scripts](writing-scripts.md) |
| `layout` | node | required | See [components](components.md) |

## `source`

| Key | Default | Notes |
|---|---|---|
| `script` | required | Relative to the widget file. Must stay inside the widget's folder |
| `interval` | `5s` | `500ms` minimum. Units: `ms`, `s`, `m`, `h` |
| `timeout` | `5s` | |
| `format` | `json` | `json`, `text` or `lines` |

## Colors

`#RRGGBB`, `#RRGGBBAA`, `primary`, `secondary`, `accent`, `white`, `black`, `clear`, or a `{{ template }}` that resolves to one of these.

Templates (`{{ }}`) are described in [writing scripts](writing-scripts.md).

## Hot reload

The menu bar app watches the config folder. Save a file and the change is applied within a fraction of a second, without restarting anything:

- **Edit** `widgets/*.yaml`: only the widgets whose definition changed are restarted.
- **Add / delete** a file: the widget appears / disappears.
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

## Menu bar app

The menu lists every widget with a checkmark you can click to enable or disable it (remembered across launches), the *Errors* list, *New Example Widget*, *Reload All*, *Open Config Folder* and *Quit*. The icon turns into a warning triangle while there are errors.
