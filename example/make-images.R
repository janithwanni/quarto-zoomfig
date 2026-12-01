# Regenerate the images used by the markdown example.
# Run from this directory:  Rscript make-images.R

source("../_extensions/zoomfig/zoomfig.R")
library(ggplot2)

dir.create("images", showWarnings = FALSE)

set.seed(42)
background <- data.frame(x = rnorm(150), y = rnorm(150))
points_of_interest <- data.frame(
  x = c(-1.45, 0.65, 1.30, -0.35),
  y = c(0.90, -1.25, 0.95, 1.35),
  name = c("Elle", "Minibus", "Ringo", "Kato")
)

main <- ggplot(background, aes(x, y)) +
  geom_point(colour = "grey65", alpha = 0.7, size = 1.6) +
  geom_point(
    data = points_of_interest,
    colour = "#c0392b", size = 3.2, shape = 21, fill = "#ff9400"
  ) +
  coord_fixed(xlim = c(-2.2, 2.2), ylim = c(-2.2, 2.2)) +
  labs(x = NULL, y = NULL) +
  theme_minimal(base_size = 14)

width <- 6
height <- 6
dpi <- 150
closeup_size <- 2.5
closeup_dpi <- 300

build <- ggplot_build(main)
panel <- zoomfig_locate_panel(
  main, "images/main.png", width, height, dpi, build = build
)
positions <- zoomfig_point_positions(
  build, points_of_interest$x, points_of_interest$y
)

cat(sprintf(
  'panel="%s %s %s %s"\n',
  zoomfig_pct(panel$left), zoomfig_pct(panel$top),
  zoomfig_pct(panel$width), zoomfig_pct(panel$height)
))

for (i in seq_len(nrow(points_of_interest))) {
  centre_x <- points_of_interest$x[i]
  centre_y <- points_of_interest$y[i]

  closeup <- ggplot(background, aes(x, y)) +
    geom_point(colour = "grey80", alpha = 0.5, size = 1.2) +
    geom_point(
      data = points_of_interest[i, ],
      colour = "#c0392b", size = 4, shape = 21, fill = "#ff9400"
    ) +
    coord_cartesian(
      xlim = centre_x + c(-0.65, 0.65),
      ylim = centre_y + c(-0.65, 0.65)
    ) +
    labs(x = NULL, y = NULL) +
    theme_minimal(base_size = 14)

  ggsave(
    sprintf("images/closeup-%d.png", i),
    closeup,
    width = closeup_size, height = closeup_size, dpi = closeup_dpi,
    bg = "white"
  )

  cat(sprintf(
    '%s: x="%s" y="%s"\n',
    points_of_interest$name[i],
    zoomfig_pct(positions$x[i]), zoomfig_pct(positions$y[i])
  ))
}
