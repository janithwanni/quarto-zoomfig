# zoomfig.R — R helper for the zoomfig Quarto extension.
#
# zoom_figure() saves a main ggplot and one close-up per point of interest as
# PNGs, works out where each point sits inside the saved image, and emits the
# small fenced-div markup that `zoomfig.lua` turns into an interactive figure.
#
# Usage:
#   source("_extensions/zoomfig/zoomfig.R")
#   zoom_figure(main, closeups, points, id = "wombats")
#
# Behaviour and styling live in zoomfig.js and zoomfig.css.

zoomfig_dir <- "zoomfig_files"

zoomfig_device <- function(filename, width, height, dpi) {
  if (requireNamespace("ragg", quietly = TRUE)) {
    ragg::agg_png(
      filename,
      width = width, height = height, units = "in", res = dpi,
      background = "white"
    )
  } else {
    grDevices::png(
      filename,
      width = width, height = height, units = "in", res = dpi,
      bg = "white"
    )
  }
}

# Draw `plot` into `filename` and return the panel's bounding box as fractions
# of the image (left/top/width/height, top-left origin) plus the data ranges.
# Measuring on the same device that writes the file keeps the two in sync.
zoomfig_locate_panel <- function(plot, filename, width, height, dpi, build = NULL) {
  if (is.null(build)) {
    build <- ggplot2::ggplot_build(plot)
  }
  gt <- ggplot2::ggplotGrob(plot)
  zoomfig_device(filename, width, height, dpi)
  on.exit(grDevices::dev.off(), add = TRUE)

  grid::grid.newpage()
  grid::grid.draw(gt)
  grid::grid.force()

  found <- FALSE
  left <- 0
  top <- 0
  panel_width <- 1
  panel_height <- 1

  try({
    viewports <- grid::grid.ls(viewports = TRUE, print = FALSE)$name
    # ggplot2 < 4 names the viewport "panel" or "panel-1-1"; ggplot2 4
    # appends a layout suffix ("panel.9-7-9-7", or
    # "panel-1-1.10-7-10-7" for facets). Skip "panel-spacing" and named
    # grobs such as "panel.border".
    panel_vp <- grep(
      "^panel(-[0-9]+-[0-9]+)?([.][0-9]+(-[0-9]+)*)?$",
      viewports, value = TRUE
    )
    if (length(panel_vp) > 0) {
      grid::downViewport(panel_vp[[1]])
      lower_left <- grid::deviceLoc(
        grid::unit(0, "npc"), grid::unit(0, "npc"),
        valueOnly = TRUE
      )
      upper_right <- grid::deviceLoc(
        grid::unit(1, "npc"), grid::unit(1, "npc"),
        valueOnly = TRUE
      )
      left <- lower_left$x / width
      top <- 1 - upper_right$y / height
      panel_width <- (upper_right$x - lower_left$x) / width
      panel_height <- (upper_right$y - lower_left$y) / height
      found <- TRUE
    }
  }, silent = TRUE)

  if (!found) {
    warning(
      "zoomfig: could not locate the plotting panel; ",
      "placing hotspots relative to the whole image.",
      call. = FALSE
    )
  }

  params <- build$layout$panel_params[[1]]
  if (length(build$layout$panel_params) > 1) {
    warning(
      "zoomfig: the main plot has multiple panels; hotspots are placed ",
      "using the first panel only.",
      call. = FALSE
    )
  }

  list(
    left = left,
    top = top,
    width = panel_width,
    height = panel_height,
    x_range = params$x.range,
    y_range = params$y.range
  )
}

# Map data coordinates to panel-relative positions (0-1, bottom-left origin),
# honouring scale transformations (log, date, ...) and coordinate systems
# (coord_flip, coord_fixed, ...).
zoomfig_point_positions <- function(build, x, y) {
  params <- build$layout$panel_params[[1]]

  x_scale <- build$layout$panel_scales_x[[1]]
  y_scale <- build$layout$panel_scales_y[[1]]
  if (!is.null(x_scale)) {
    transformed <- try(x_scale$transform(x), silent = TRUE)
    if (!inherits(transformed, "try-error") && is.numeric(transformed)) {
      x <- transformed
    }
  }
  if (!is.null(y_scale)) {
    transformed <- try(y_scale$transform(y), silent = TRUE)
    if (!inherits(transformed, "try-error") && is.numeric(transformed)) {
      y <- transformed
    }
  }

  coords <- try(
    build$plot$coordinates$transform(data.frame(x = x, y = y), params),
    silent = TRUE
  )
  if (inherits(coords, "try-error")) {
    px <- (x - params$x.range[1]) / diff(params$x.range)
    py <- 1 - (y - params$y.range[1]) / diff(params$y.range)
  } else {
    px <- coords$x
    py <- 1 - coords$y
  }
  list(x = px, y = py)
}

zoomfig_pct <- function(x) {
  if (length(x) == 0 || !is.finite(x)) {
    return("50.000%")
  }
  sprintf("%.3f%%", 100 * x)
}

zoomfig_file <- function(path) gsub("\\\\", "/", path)

zoomfig_attr <- function(x) {
  x <- as.character(x)
  x <- gsub("[\r\n]+", " ", x)
  # Double quotes delimit the attribute; braces would end the fenced div
  # header early, so replace both with safe characters.
  x <- gsub("\"", "'", x, fixed = TRUE)
  x <- gsub("{", "(", x, fixed = TRUE)
  x <- gsub("}", ")", x, fixed = TRUE)
  x
}

zoomfig_alt <- function(x) {
  x <- as.character(x)
  x <- gsub("\\", "\\\\", x, fixed = TRUE)
  x <- gsub("[", "\\[", x, fixed = TRUE)
  x <- gsub("]", "\\]", x, fixed = TRUE)
  x
}

#' Interactive zoom figure
#'
#' @param main ggplot shown on the slide.
#' @param closeups list of ggplots, one per point, in the same order as `points`.
#' @param points data frame with numeric `x` and `y` columns plus a label column.
#' @param id unique id, used for file names and the figure's HTML id.
#' @param name_col label column. `NULL` picks `name`, `label`, or `wombat_name`,
#'   in that order.
#' @param fragments add one hidden fragment per point (plus a final one that
#'   zooms back out) so revealjs steps through the close-ups.
#' @param width,height main image size in inches.
#' @param dpi resolution of the main image.
#' @param closeup_size close-up image size in inches (square).
#' @param closeup_dpi resolution of the close-up images.
#' @param dir directory for the generated PNGs, relative to the document.
#' @param main_alt alternative text for the main image.
zoom_figure <- function(
  main,
  closeups,
  points,
  id,
  name_col = NULL,
  fragments = FALSE,
  width = 8,
  height = 8,
  closeup_size = 2.5,
  closeup_dpi = 400,
  dpi = 200,
  dir = zoomfig_dir,
  main_alt = ""
) {
  if (!requireNamespace("ggplot2", quietly = TRUE)) {
    stop("zoom_figure() needs the ggplot2 package.", call. = FALSE)
  }
  if (!inherits(main, "ggplot")) {
    stop("`main` must be a ggplot.", call. = FALSE)
  }
  if (!is.data.frame(points)) {
    stop("`points` must be a data frame.", call. = FALSE)
  }
  if (!all(c("x", "y") %in% names(points))) {
    stop("`points` must have `x` and `y` columns.", call. = FALSE)
  }
  if (!is.numeric(points$x) || !is.numeric(points$y)) {
    stop("`points$x` and `points$y` must be numeric.", call. = FALSE)
  }
  if (any(!is.finite(points$x)) || any(!is.finite(points$y))) {
    stop("`points$x` and `points$y` must be finite.", call. = FALSE)
  }
  if (inherits(closeups, "ggplot")) {
    closeups <- list(closeups)
  }
  if (!is.list(closeups) ||
      !all(vapply(closeups, inherits, logical(1), what = "ggplot"))) {
    stop("`closeups` must be a list of ggplots.", call. = FALSE)
  }
  if (length(closeups) != nrow(points)) {
    stop("`closeups` must have one ggplot per row of `points`.", call. = FALSE)
  }
  if (missing(id) || !nzchar(id)) {
    stop("`id` is required (a short unique name, e.g. \"wombats\").", call. = FALSE)
  }

  if (is.null(name_col)) {
    candidates <- c("name", "label", "wombat_name")
    name_col <- candidates[candidates %in% names(points)][1]
    if (is.na(name_col)) {
      stop(
        "`points` needs a label column (name, label, wombat_name, or `name_col`).",
        call. = FALSE
      )
    }
  }
  if (!name_col %in% names(points)) {
    stop("Column `", name_col, "` was not found in `points`.", call. = FALSE)
  }

  id <- gsub("[^A-Za-z0-9_.:-]", "-", id)
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)

  main_file <- file.path(dir, paste0(id, "-main.png"))
  build <- ggplot2::ggplot_build(main)
  panel <- zoomfig_locate_panel(main, main_file, width, height, dpi, build = build)

  positions <- zoomfig_point_positions(build, points$x, points$y)
  px <- positions$x
  py <- positions$y

  outside <- px < 0 | px > 1 | py < 0 | py > 1
  if (any(outside, na.rm = TRUE)) {
    warning(
      "zoomfig: ",
      sum(outside, na.rm = TRUE),
      " point(s) fall outside the panel; their hotspots may be misplaced.",
      call. = FALSE
    )
  }

  labels <- zoomfig_attr(points[[name_col]])
  closeup_px <- round(closeup_size * closeup_dpi)

  lines <- c(
    sprintf(
      '::: {.zoomfig #%s panel="%s %s %s %s"%s}',
      id,
      zoomfig_pct(panel$left),
      zoomfig_pct(panel$top),
      zoomfig_pct(panel$width),
      zoomfig_pct(panel$height),
      if (isTRUE(fragments)) ' fragments="true"' else ""
    ),
    sprintf(
      '![%s](%s){width=%d height=%d}',
      zoomfig_alt(main_alt),
      zoomfig_file(main_file),
      round(width * dpi),
      round(height * dpi)
    ),
    ""
  )

  for (i in seq_along(closeups)) {
    closeup_file <- file.path(dir, sprintf("%s-closeup-%d.png", id, i))
    ggplot2::ggsave(
      filename = closeup_file,
      plot = closeups[[i]],
      width = closeup_size,
      height = closeup_size,
      dpi = closeup_dpi,
      bg = "white"
    )

    lines <- c(
      lines,
      sprintf(
        '::: {.zoomfig-closeup x="%s" y="%s" label="%s"}',
        zoomfig_pct(px[i]),
        zoomfig_pct(py[i]),
        labels[i]
      ),
      sprintf(
        '![](%s){width=%d height=%d}',
        zoomfig_file(closeup_file),
        closeup_px,
        closeup_px
      ),
      ":::",
      ""
    )
  }

  lines <- c(lines, ":::", "")

  if (requireNamespace("knitr", quietly = TRUE) &&
      !is.null(knitr::opts_knit$get("out.format"))) {
    knitr::asis_output(paste(lines, collapse = "\n"))
  } else {
    cat(paste(lines, collapse = "\n"), "\n", sep = "")
    invisible(lines)
  }
}
