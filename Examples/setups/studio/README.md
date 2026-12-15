# Studio

A desktop that shows what DeskWidgets can do, all in one design: a search capsule, a to-do list you type into, a folder of pictures you can drop files on, a photo frame, a calendar, CPU and memory rings, the music that is playing and a big thin clock.
Eight widgets that share one look, made only from what DeskWidgets already has (no extra tools, no network).

![The studio setup on a desktop](../../../docs/images/studio.jpg)

```bash
./Examples/install.sh --setup studio
```

| Widget | Where | What |
|---|---|---|
| `studio-clock` | top left | the time in a thin rounded font straight on the wallpaper, a greeting for the hour of the day, the date |
| `studio-search` | top center | a capsule: click it, type, press Return and the search opens in your browser (`field` with `open_url`) |
| `studio-vitals` | top right | CPU and memory rings on a frosted glass card |
| `studio-calendar` | left | the current month, today in orange |
| `studio-photo` | bottom left | six CC0 landscapes with a caption on a fade, and < > buttons |
| `studio-folder` | bottom center | the newest files of a folder, with picture previews; click opens, drag a file out, drop files on it to copy them in (`folder`) |
| `studio-notes` | right | a to-do list: type a task and press Return to add it to `notes.txt`, tick off the first one with the button (`field` with `run_script`) |
| `studio-music` | bottom right | what Music or Spotify is playing, with play/pause, previous and next |

## Things to know

- **The folder** shows `~/Pictures`. Change `path` in `studio-folder/widget.yaml` to show another one. The first time, macOS asks to let DeskWidgets read it. `drop: copy` copies files dropped on it and never overwrites, moves or removes anything; delete that line to turn it off.
- **The glass** is `material: popover` (the blur) with a white `color` and a light `gradient` on top, for a light wallpaper (`theme: light`). Change them for a dark one.
- **The search** goes to Google. Change the address in `studio-search/widget.yaml` (`https://duckduckgo.com/?q={{ text }}`, for example); the typed text is encoded and can only follow the site written there.
- **Sizes:** the picture above was taken on a 1680 × 1050 desktop. The widgets keep their distance from the screen edges, so on a bigger display there is more room between them.
- To use the same look with other widgets, copy the `background` block of any of these files.
