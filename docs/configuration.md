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
