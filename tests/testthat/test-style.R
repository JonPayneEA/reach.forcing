# Tests for the chart style (R/style.R) and plot() and autoplot() on a gauge_response() result.

test_that("no colour is written outside reach.viz", {
  folder <- testthat::test_path("..", "..", "R")
  skip_if_not(file.exists(file.path(folder, "style.R")), "the source is not here")
  code <- unlist(lapply(list.files(folder, "[.]R$", full.names = TRUE), readLines))
  code <- sub("^\\s*#.*", "", code)
  found <- grep("#[0-9A-Fa-f]{6}\\b|[\"']gr[ea]y[0-9]*[\"']|hcl\\.colors", code, value = TRUE)
  expect_equal(found, character(0))
})

# Guards: a series keeps its colour in every plot, and no two of the first twelve averages or
# twelve gauges look alike
test_that("each series has a style of its own", {
  names <- paste0("s", 1:24)
  average <- rep(c(TRUE, FALSE), each = 12)
  s <- .series_style(names, average)
  expect_equal(s$name, names)
  expect_false(anyDuplicated(s[c("colour", "lty")]) > 0)
  expect_equal(s$colour[1:6], unname(reach.viz::flood_palette()))
  # Averages are solid, or dot-dashed past six; gauges dashed, or dotted past six.
  expect_equal(s$lty, rep(c(1, 4, 2, 3), each = 6))
  # A gauge added at the end moves nothing before it.
  expect_equal(.series_style(names[1:20], average[1:20]), s[1:20, ])
})

test_that("labels are moved apart, kept in order and kept on the plot", {
  # Far enough apart already: nothing moves.
  expect_equal(.spread(c(1, 3, 6), 1), c(1, 3, 6))
  # Three at 5 with a step of 1 sit centred on 5.
  expect_equal(.spread(c(5, 5, 5), 1), c(4, 5, 6))
  # Two at 9.9 under a top of 10: 9 and 10. The one at 2 stays.
  expect_equal(.spread(c(2, 9.9, 9.9), 1, 0, 10), c(2, 9, 10))
  expect_equal(.spread(4, 1), 4)
})

test_that("plot() and autoplot() draw a gauge response", {
  set.seed(1)
  rain <- matrix(ifelse(stats::runif(3 * 2000) < 0.05, stats::rexp(3 * 2000), 0), ncol = 3,
                 dimnames = list(NULL, c("a", "b", "c")))
  flow <- 1 + as.numeric(stats::filter(rain[, 1], 0.95, method = "recursive"))
  x <- gauge_response(as.data.frame(rain), flow, area_km2 = 50)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  margins <- graphics::par("mar")
  expect_silent(plot(x))
  expect_equal(graphics::par("mar"), margins)
  g <- ggplot2::autoplot(x)
  expect_silent(ggplot2::ggplotGrob(g))
  # One line for each gauge, in the same colours as plot().
  lines <- ggplot2::layer_data(g, 3)
  expect_equal(unique(lines$colour), .series_style(c("a", "b", "c"))$colour)
})
