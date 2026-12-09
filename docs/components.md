# Components

Every component accepts these style keys: `padding` (number, or `{ top, bottom, leading, trailing, horizontal, vertical }`),
`background` (`{ material, color, radius }`), `width`, `height`, `opacity` (0–1).

| `type` | Keys |
|---|---|
| `vstack` | `spacing`, `alignment` (`leading` `center` `trailing`), `children` |
| `hstack` | `spacing`, `alignment` (`top` `center` `bottom`), `children` |
| `text` | `value`, `font` (`{ size, weight, design }`), `color`, `line_limit` |
| `icon` | `name` (SF Symbol), `size`, `weight`, `color` |
| `bar` | `value`, `max` (default 100), `color`, `bar_height` (default 6) |
| `spacer` | `min_length` |

Font weights: `ultraLight thin light regular medium semibold bold heavy black`. Designs: `default rounded monospaced serif`.
Materials: `hudWindow popover menu sidebar headerView sheet windowBackground titlebar selection contentBackground underWindowBackground underPageBackground toolTip fullScreenUI`.

Coming later: `zstack`, `gauge`, `image` (milestone 5), `sparkline`, `list`, `button`.
