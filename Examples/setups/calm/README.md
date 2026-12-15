# Calm

A quiet, glassy desktop: a big thin clock with a greeting, a photo frame, CPU and memory rings, and the music that is playing.
Four widgets that share one look, built only from what DeskWidgets already has (no extra tools, no network).

```bash
./Examples/install.sh --setup calm
```

| Widget | Where | What |
|---|---|---|
| `calm-clock` | top left | the time in a thin rounded font straight on the wallpaper, a greeting for the hour of the day, the date |
| `calm-vitals` | top right | CPU and memory rings on a frosted glass card |
| `calm-photo` | bottom left | six CC0 landscapes with a caption on a fade, and < > buttons |
| `calm-music` | bottom right | what Music or Spotify is playing, with play/pause, previous and next |

## What makes it look like one design

- **One recipe for glass:** `material: hudWindow` (the blur) plus a very light white `gradient` on top, a large `radius` (28) and a soft `shadow`. See `calm-vitals/widget.yaml` and `calm-music/widget.yaml`.
- **No box where there does not need to be one:** the clock is just text with a `shadow`, so it works on any wallpaper (the shadow keeps it readable on light pictures).
- **A fade instead of a bar behind the caption:** the photo caption sits on a `gradient` from clear to dark.
- **One font:** `design: rounded` everywhere, thin for the big numbers, medium or semibold for labels.
- **Quiet colors:** white text with a bit of transparency (`#FFFFFFB3`), and two soft accents (teal and pink) for the rings.
- **Space:** everything keeps about the same margin from the screen edge, and the corners get the same big radius.
- **Shadows:** the window grows by itself to make room for them, so you can make a shadow bigger without cutting it off. The files keep some `padding` of their own around the cards, which only adds space.

## Make it yours

Open any file and change a few lines: `offset` to move things, the `colors` of a `gradient`, `font.size`, the ring colors. For a light desktop, change `theme: dark` to `light` and the white text and glass colors to dark ones (`#000000B3`). The files are plain YAML: see [components](../../../docs/components.md).

The widgets reuse the scripts of the example widgets (`system.sh`, `slideshow.sh`, `now-playing.sh`; the clock needs none: it reads `mac.time` and `mac.hour`); the installer copies them. Existing files are never overwritten. To remove the setup, delete the `calm-*` folders from `~/.config/deskwidgets/widgets/`.
