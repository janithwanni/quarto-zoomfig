# quarto-zoomfig

An interactive "zoom into a point" figure for Quarto HTML documents and revealjs
slides.

![An interactive zoom figure](example/images/main.png)

A main plot shows points of interest as pulsing rings. Clicking a ring zooms a
close-up out of that point; clicking the close-up (or pressing <kbd>Esc</kbd>)
zooms back out. The same close-ups can be stepped through as revealjs fragments.

## Install

Install as a Quarto extension with:

```bash
quarto add <org>/quarto-zoomfig
```

Or copy the extension directory into your project:

```bash
mkdir -p _extensions
cp -R path/to/quarto-zoomfig/_extensions/zoomfig _extensions/
```

Then enable the filter in the document or project `_quarto.yml`:

```yaml
filters:
  - zoomfig
```

The filter is not applied automatically: without `filters: [zoomfig]` the markup
is rendered as an ordinary fenced div.

## Markdown API

The filter reads a `.zoomfig` div whose first image is the main figure and whose
`.zoomfig-closeup` children are the close-ups:

```markdown
::: {.zoomfig #wombats panel="5.970% 1.871% 92.416% 92.416%"}
![](images/main.png){width=900 height=900}

::: {.zoomfig-closeup x="20.041%" y="31.405%" label="Elle"}
![](images/closeup-1.png){width=750 height=750}
:::

::: {.zoomfig-closeup x="63.430%" y="75.826%" label="Minibus"}
![](images/closeup-2.png){width=750 height=750}
:::
:::
```

  | Attribute   | Applies to         | Meaning                                                                                                                 |
  | ----------- | ------------------ | ----------------------------------------------------------------------------------------------------------------------- |
  | `#id`       | `.zoomfig`         | Unique id. Optional; one is generated if omitted.                                                                       |
  | `panel`     | `.zoomfig`         | Plotting panel inside the main image: `left top width height` as percentages of the image. Defaults to the whole image. |
  | `fragments` | `.zoomfig`         | `"true"` adds one revealjs fragment per close-up (plus one that zooms out).                                             |
  | `x`, `y`    | `.zoomfig-closeup` | Hotspot position as a percentage of the panel. Defaults to `50%`.                                                       |
  | `label`     | `.zoomfig-closeup` | Caption and accessible name. Falls back to the image alt text, then to "point N".                                       |

`x` and `y` are measured inside the panel, not the full image, so the same
coordinates work whether the image has axes, a title, or a legend.

## R API

`_extensions/zoomfig/zoomfig.R` does the geometry and emits the markup above. It
needs `ggplot2` and `knitr` (and uses `ragg` for rendering if available).

```r
source("_extensions/zoomfig/zoomfig.R")

zoom_figure(main, closeups, points, id = "wombats")
```

  | Argument                      | Default           | Meaning                                                       |
  | ----------------------------- | ----------------- | ------------------------------------------------------------- |
  | `main`                        | —                 | The ggplot shown first.                                       |
  | `closeups`                    | —                 | List of ggplots, one per row of `points`.                     |
  | `points`                      | —                 | Data frame with numeric `x` and `y`, plus a label column.     |
  | `id`                          | —                 | Unique name used for file names and the HTML id.              |
  | `name_col`                    | `NULL`            | Label column; `NULL` picks `name`, `label`, or `wombat_name`. |
  | `fragments`                   | `FALSE`           | Add revealjs fragment steps.                                  |
  | `width`, `height`, `dpi`      | `8`, `8`, `200`   | Main image size and resolution.                               |
  | `closeup_size`, `closeup_dpi` | `2.5`, `400`      | Close-up image size and resolution.                           |
  | `dir`                         | `"zoomfig_files"` | Output directory, relative to the document.                   |
  | `main_alt`                    | `""`              | Alternative text for the main image.                          |

`zoom_figure()` saves the PNGs, measures the panel on the same device that
writes the main image, maps data coordinates through the plot's scales (`log`,
dates) and coordinate system (`coord_flip()`, `coord_fixed()`), and returns the
fenced-div markup via `knitr::asis_output()`. Call it from a chunk as usual; no
`output: asis` is required.

```r
closeups <- lapply(seq_len(nrow(points)), function(i) {
  ggplot(data, aes(x, y)) +
    geom_point() +
    coord_cartesian(
      xlim = points$x[i] + c(-1, 1),
      ylim = points$y[i] + c(-1, 1)
    )
})

zoom_figure(main, closeups, points, id = "wombats")
```

### Pre-rendered images

If you already have images, compute the panel and hotspot coordinates with the
helpers and write the div yourself:

```r
source("_extensions/zoomfig/zoomfig.R")
library(ggplot2)

build <- ggplot_build(main)
panel <- zoomfig_locate_panel(main, "images/main.png", 6, 6, 150, build = build)
pos <- zoomfig_point_positions(build, points$x, points$y)

zoomfig_pct(panel$left)   # "5.970%"
zoomfig_pct(pos$x[1])     # "20.041%"
```

`example/make-images.R` is a complete script that generates the images used by
the examples.

## revealjs

Add `fragments="true"` (or `fragments = TRUE` in R) to make revealjs step
through the close-ups. With fragments, the first step opens the first close-up,
the next step switches to the second, and so on; the final step closes them.
Clicking a ring at any time jumps to that close-up.

Without fragments, the figure still works: click a ring, click the close-up to
dismiss, or press <kbd>Esc</kbd>.

## Notes and limitations

- Close-ups should have the same aspect ratio as the main image for the zoom-out
  effect to line up. Square images are the simplest choice.
- Hotspots are positioned from the first panel only; faceted main plots are not
  supported (a warning is emitted).
- The main image is scaled to the width of its container, so any size works. In
  revealjs the figure is capped to the slide height using the image's aspect
  ratio, so square plots fit under the heading.
- The filter injects `zoomfig.css` and `zoomfig.js` as HTML dependencies, so
  they work with `embed-resources: true` as well.
- By default the generated `zoomfig_files/` directory must ship with the HTML.
  With `embed-resources: true`, Quarto inlines the images as data URIs and
  produces one self-contained file.

## License

MIT. See [LICENSE](LICENSE).
