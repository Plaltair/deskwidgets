# Writing scripts and templates

A widget can get data from a script. The engine runs it on a timer or when something happens, reads what it prints, and fills the `{{ }}` placeholders in the layout.

```yaml
source:
  script: ./scripts/cpu.sh   # relative to the widget file, must stay in the widget's folder
  interval: 2s               # 500ms minimum
  timeout: 5s
  format: auto               # auto (default) | json | keys | text | lines
```

## When the script runs

Every `interval` (default `5s`), when the widget starts and when the Mac wakes. It can also run as soon as something happens, so the interval can be much longer:

```yaml
source:
  script: ./scripts/inbox.sh
  interval: 10m
  on:
    - power
    - file: ~/Downloads
```

| In `on` | Runs the script when |
|---|---|
| `{ file: path }` | the file, or anything inside the folder, changes. `~` is your home; a relative path starts from the widget's folder |
| `power` | the charger is plugged in or removed, or the battery's state changes |
| `day` | the date changes |
| `network` | the connection drops, comes back or moves to another network |
| `volumes` | a disk or disk image is mounted, ejected or renamed |
| `apps` | an app opens, quits or comes to the front |
| `displays` | a display is connected or removed, or its resolution changes |
| `appearance` | the Mac switches between light and dark |
| `music` | Music or Spotify starts, pauses or changes song |
| `sound` | the output volume or mute changes, or sound goes to another device |

Events close together run the script once, at most once a second. Do not watch a file the script writes on every run: it would run again each time.

`interval: never` removes the timer (it needs at least one event). Use it only if the events cover everything the script reads; otherwise keep a long interval as a safety net. In the editor these are **Run it every** and **Also update on**.

## The easiest script

Print one `name=value` per line. Nothing else to declare: `format` can be left out.

```sh
#!/bin/sh
export LC_ALL=C    # decimals with a dot, so they count as numbers

echo "percent=$(df -P / | awk 'NR==2 { sub("%", "", $5); print $5 }')"
echo "label=Disk"
```

In the widget, `{{ label }}: {{ percent }}%`. In the editor, choose **My own script…** and the values appear in the menus.

## What the script must do

- Be executable (`chmod +x`) and start with a shebang (`#!/bin/sh`, `#!/usr/bin/env python3`, …).
- Print the data on **stdout** and exit with status 0. Anything on stderr is shown in the error message if the script fails.
- Finish before `timeout`, print at most **1 MB**, and not read stdin (it is closed).
- Not start background daemons: every process the script started is killed when it exits.

If a run fails (non-zero exit, timeout, invalid output), the widget **keeps showing the last good data** and the error is reported (CLI: on stderr; menu bar app: in the errors list). Runs never overlap: if one is still going when the next tick arrives, that tick is skipped.

## Formats

| `format` | Data your templates see |
|---|---|
| `auto` (default) | `json` if the output starts with `{` or `[` (or is a lone JSON value), otherwise `keys`. It depends only on the output |
| `keys` | One value per `name=value` line (see below) |
| `json` | The printed JSON object. A non-object root becomes `{ "value": <root> }` |
| `text` | `{ "text": "<output, trimmed>" }` |
| `lines` | `{ "lines": ["…", "…"], "text": "<output, trimmed>" }` |

Numbers printed as text (`"37"`) work like numbers in comparisons, `round` and `bar`.

With `keys` (or `auto`):

- A line is split at its first `=`, so the value may contain more. Spaces around the name and the value are dropped. No quotes are needed: they would be part of the value.
- Names are letters, digits and `_`, not starting with a digit. A dot makes a group: `cpu.percent=40` is `{{ cpu.percent }}`.
- `true` and `false` are yes and no; everything else is text, which works as a number when it is one.
- Other lines are ignored. If there is no `name=value` line at all, the run counts as failed.
- For a script that prints only a time, a word or a list of lines, set `format: text` or `format: lines`: `auto` cannot tell them from a mistake.
- A value is one line. For lists (`list`, `sparkline` with `values`) print JSON.

## Scripts that receive what the user typed

A script called by a `field` (see [components](components.md#text-fields)) gets the typed text as its **last argument**: `$1` when the field has no `args`. It is one argument whatever the user typed, so quote it (`"$1"`) and never build a command from it (`eval`, `sh -c`). A script run by a button or a field does not have to print anything; the widget's data is read again after it ends.

```sh
#!/bin/sh
printf '%s\n' "- [ ] $1" >> "$DESKWIDGETS_CONFIG_DIR/notes.txt"
```

## Environment

Scripts run with your permissions, in the widget's folder, with a **clean environment**:

| Variable | Value |
|---|---|
| `PATH` | `/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin` |
| `HOME`, `USER`, `LANG`, `TMPDIR`, `TZ` | copied from the engine |
| `DESKWIDGETS_WIDGET_NAME` | the widget's `name` |
| `DESKWIDGETS_CONFIG_DIR` | the config folder |

Nothing else is inherited (tokens in your shell environment are not passed on).

## Templates

`{{ path.to.value }}` reads from the data. Missing values render as empty text.

| Syntax | Example |
|---|---|
| Path | `{{ cpu.percent }}`, `{{ items[0] }}`, `{{ cpu['name'] }}` |
| Literals | `42`, `'text'`, `"text"`, `true`, `false`, `null` |
| Comparison | `==  !=  <  <=  >  >=` |
| Logic | `&&  \|\|  !` (`a \|\| 'x'` gives `'x'` when `a` is empty) |
| Ternary | `{{ cpu.percent > 80 ? '#F87171' : '#4ADE80' }}` |
| Filters | `{{ value \| round(1) }}`, chain with more `\|` |
| Grouping | `{{ (value \| round(0)) == 37 }}` |

Filters:

| Filter | Result |
|---|---|
| `round(n)` | Rounds to `n` decimals (default 0), always printed with `n` decimals |
| `int` | Drops the decimals |
| `default(x)` | `x` when the value is missing or empty text |
| `date("HH:mm")` | Formats a Unix timestamp (seconds or milliseconds) or an ISO 8601 string. A second argument gives a time zone: `date("HH:mm", "Europe/London")`. Pattern letters as in [Unicode date patterns](https://www.unicode.org/reports/tr35/tr35-dates.html#Date_Field_Symbol_Table) |
| `upper`, `lower`, `trim` | Text case and whitespace |
| `truncate(n)` | Cuts to `n` characters and adds `…` |
| `times(n)` | Multiplies a number by `n` (the only arithmetic: for angles, `{{ index \| times(30) }}`) |

Templates are a closed language: there is no arithmetic (beyond the `times(n)` filter), assignment, function call or loop, so they cannot run code. Syntax errors are found by `deskwidgets validate`, with the line number.

Besides the script's data, templates can read `mac.time`, `mac.hour`, `mac.time_seconds`, `mac.battery`, `mac.appearance`, `mac.low_power`, `mac.sound`, `mac.network` and `mac.thermal`, which DeskWidgets provides (no script needed for a clock or a battery; see the **Variables** window).

Templates work in `text.value`, `icon.name`, `bar.value`, and in color values (`color: "{{ … }}"` must produce a color such as `#RRGGBB`).

## Example

`~/.config/deskwidgets/widgets/cpu/widget.yaml`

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

`~/.config/deskwidgets/widgets/cpu/scripts/cpu.sh`

```sh
#!/bin/sh
# Total CPU use in percent, from the sum of per-process usage.
top -l 1 -n 0 | awk '/CPU usage/ { gsub("%", "", $3); gsub("%", "", $5); printf "{\"percent\": %.1f}\n", $3 + $5 }'
```

## Trust

Widgets and their scripts run with **your permissions**. Only install widgets you trust, and read their scripts first. `deskwidgets validate` flags a few risky patterns, but it is a heuristic, not a sandbox.
