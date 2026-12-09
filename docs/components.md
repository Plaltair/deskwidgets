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
| `zstack` | `alignment` (`center` `top` `bottom` `leading` `trailing` `top-leading` `top-trailing` `bottom-leading` `bottom-trailing`), `children` (first child is at the back) |
| `gauge` | `value`, `max` (default 100), `size` (diameter, default 56), `line_width` (default 6), `color`, `label` (text in the middle) |
| `image` | `path` (a file in the widget's folder, relative to the widget file), `fit` (`fit` or `fill`), `radius`. Give it `width`/`height`, or it uses the picture's own size. A missing file, or a path outside the widget's folder, shows a placeholder |
| `spacer` | `min_length` |

Font weights: `ultraLight thin light regular medium semibold bold heavy black`. Designs: `default rounded monospaced serif`.
Materials: `hudWindow popover menu sidebar headerView sheet windowBackground titlebar selection contentBackground underWindowBackground underPageBackground toolTip fullScreenUI`.

`bar` and `gauge` animate when the value changes, unless **Reduce Motion** is on. With **Increase Contrast** on, tracks are stronger and `secondary` text becomes full-strength.

The `hudWindow` material is always dark: for a light widget use `popover`, `sidebar` or `windowBackground`.

Coming later: `sparkline`, `list`, `button`.
