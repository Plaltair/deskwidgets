# Security

## The model, in one paragraph

DeskWidgets runs **scripts you or someone else wrote, with your user's permissions**. The app is not sandboxed, on purpose: a widget that shows your calendar, battery or music needs access a sandbox would deny. Installing a widget is like installing a shell script: read it first.

## What DeskWidgets does and does not do

- It makes **no network requests** and has **no telemetry**. If a widget talks to the network (the `weather` and `photo-of-the-day` examples do), that is the widget's script, and it is documented in the script.
- Scripts run with a clean environment (`PATH`, `HOME`, `USER`, `LANG`, `TMPDIR`, `TZ` and two `DESKWIDGETS_*` variables), no stdin, a timeout, a 1 MB output cap, and in their own process group that is killed on timeout or when the widget is removed.
- Scripts must live **inside the widget's folder**. A `script:` path that escapes it (`../`, absolute paths, symlinks out) is rejected unless you set `allow_scripts_outside_widget_folder: true` in `config.yaml`.
- Template expressions (`{{ ... }}`) are a closed language: they cannot run code or read files.
- `image` paths are confined to the widget's folder.
- **Text fields** hand what you type to a script of the widget as its **last argument**, one word, never through a shell, so quotes or `;` in it are plain characters. Or they open an address whose site is written in the widget (`https://site/…?q={{ text }}`): the text is percent-encoded and can only follow the site, never change it. Nothing else can be a field's action.
- **Consoles** are the one place where any command runs, and only because **you type it**: a real shell (`zsh`) with your permissions. The widget file says where it starts and how it looks, and has no key for a command; scripts and data cannot write to it; previews and the editor never run one, the editor asks before adding one, and `validate` warns about it. Anyone at your unlocked Mac can use a console on your desktop, as they could use Terminal.
- **Folders** only read: the app lists a folder written in the widget (no templates) and opens, shows in the Finder or copies the path of an item when you ask. macOS asks you before it lets the app read Documents, Downloads or Desktop. With `drop: copy` (off unless the widget says so) files you drop on it are copied in, never overwriting, moving or removing anything.
- **Buttons** can only do what a fixed list of actions allows. `run_script` follows every rule above for scripts (inside the widget's folder, clean environment, timeout) and its arguments are passed as separate words, never through a shell. `open_url` opens only `http`, `https`, `mailto` and system-settings addresses, even when the address comes from a template. `open_app` and `open_path` take fixed values written in the widget file, never data from a script. Opening a file or app is as trusted as the widget file that names it.

- **Packages** (`.deskwidget`) are checked whole before anything is written: no links, no paths that leave the folder, a size limit. A package becomes a folder of its own, so it cannot supply a script another widget names. Installing (in the app or with `deskwidgets install`) shows the scripts and overwrites nothing, and the widget is off until you add it to the desktop. A package is not signed: the author it names is only what it says.

## What it does not protect you from

- A malicious script can do anything you can do: read your files, delete them, send them away.
- `deskwidgets validate` warns about risky patterns (for example `curl | sh`, `rm -rf`, `sudo`). It is a **heuristic, not a sandbox**: it is easy to evade and a clean result is not a guarantee.

## Practical advice

- Only install widgets whose scripts you have read, or from authors you trust.
- Run `deskwidgets validate` on widgets you download.
- Keep scripts in the widget's folder and leave `allow_scripts_outside_widget_folder` off.

## Reporting a vulnerability

Please report security problems **privately** through GitHub's "Report a vulnerability" (Security tab) on this repository, not in a public issue. Include the version, what you did and what happened. Examples of in-scope bugs: a way for a widget file (not its script) to run code, escape the widget folder, or make the app read files it should not.
