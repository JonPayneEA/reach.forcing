# ============================================================ #
# Tool:         test_rain_averages
# Description:  The rain comparison's catchment averages: the weighted average, the cell grid
#               and its Thiessen weights, the weight sets and the long-term average's cells,
#               on hand-built gauges whose answers are worked by hand
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-11-30
# Tier:         1
# Inputs:       Hand-built gauges and a square catchment
# Outputs:      testthat expectations
# Dependencies: testthat
# ============================================================ #

# Guards: the weights shared among the gauges reporting at each step
test_that("the weighted average, renormalised over the gauges reporting", {
  G <- cbind(a = c(2, 2, NA, NA), b = c(4, NA, 4, NA))
  # Weights 0.25 and 0.75: (0.5 + 3) = 3.5 with both; 2 with only a; 4 with only b; none.
  expect_equal(.rain_weighted_average(G, c(a = 0.25, b = 0.75)), c(3.5, 2, 4, NA))
})

# Guards: the cells inside the boundary and the gauge nearest each
test_that("the cell grid", {
  square <- data.frame(x = c(0, 4000, 4000, 0), y = c(0, 0, 4000, 4000))
  # The cells inside have centres at 500, 1500, 2500 and 3500 each way. Halfway between the
  # gauges is x = 1500, a tie, which goes to the first: half the 16 cells each.
  gauges <- data.frame(x = c(500, 2500), y = c(1500, 1500))
  g <- .rain_cell_grid(square, gauges, spacing = 1000)
  expect_equal(g$cells_x, seq(-500, 4500, by = 1000))
  expect_equal(tabulate(g$nearest), c(8L, 8L))
  expect_identical(sum(g$mask), length(g$nearest))
})

# Guards: a grid that starts on the western and southern edges, so leans to those sides
test_that("the cell grid leans to no side", {
  gauges <- data.frame(x = 0, y = 0)
  # Whole cells or not, the centres inside average to the rectangle's own centre.
  for (width in c(4000, 4300)) {
    b <- data.frame(x = c(0, width, width, 0), y = c(0, 0, 3000, 3000))
    g <- .rain_cell_grid(b, gauges, spacing = 1000)
    expect_equal(mean(g$cells_x[g$inside_cells[, 1]]), width / 2)
    expect_equal(mean(g$cells_y[g$inside_cells[, 2]]), 1500)
  }
  # 4 km by 3 km is 12 cells of 1 km2, so the cells inside add up to the area.
  b <- data.frame(x = c(0, 4000, 4000, 0), y = c(0, 0, 3000, 3000))
  expect_identical(sum(.rain_cell_grid(b, gauges, 1000)$mask), 12L)
})

# Guards: the weights compare_rain() works out are the exact shares, in the gauges' order
test_that("the Thiessen weights from the geometry", {
  skip_if_not_installed("reach.basin", "0.2.0")
  square <- data.frame(x = c(0, 4000, 4000, 0), y = c(0, 0, 4000, 4000))
  # Halfway at x = 1500 and the third gauge never the nearest.
  gauges <- data.frame(x = c(500, 2500, 20000), y = 1500)
  expect_equal(.rain_geometry_weights(square, gauges, c("west", "east", "far")),
               c(west = 0.375, east = 0.625, far = 0))
})

# Guards: a run that cannot work out its weights stops at the start, not after the downloads
test_that("reach.basin is asked for only when the weights must come from it", {
  expect_error(.rain_check_weights_source(NULL, "thiessen", have_basin = FALSE),
               "needs the reach.basin package")
  expect_no_error(.rain_check_weights_source(NULL, "thiessen", have_basin = TRUE))
  expect_no_error(.rain_check_weights_source(c(a = 1), "thiessen", have_basin = FALSE))
  expect_no_error(.rain_check_weights_source(NULL, "kriging", have_basin = FALSE))
})

# Guards: thiessen, equal and equal_all, built when they should be, skipped with their reasons
test_that("the weight sets", {
  all_three <- c("thiessen", "equal", "equal_all")
  # Weights for two of three gauges: equal shares them, equal_all takes all three.
  w <- .rain_weight_sets(c(a = 0.4, b = 0.6), c("a", "b", "c"), NULL, all_three)
  expect_identical(w$thiessen_source, "given")
  expect_equal(w$weights$equal, c(a = 0.5, b = 0.5))
  expect_equal(unname(w$weights$equal_all), rep(1 / 3, 3))
  expect_length(w$skipped, 0)
  # Every gauge weighted: equal_all would be equal, so it is skipped with its reason.
  w <- .rain_weight_sets(c(a = 0.4, b = 0.6), c("a", "b"), NULL, all_three)
  expect_identical(names(w$skipped), "equal_all")
  # None given: the geometry's stand in, a gauge with no share of the cells left out.
  w <- .rain_weight_sets(NULL, c("a", "b"), c(a = 1, b = 0), all_three)
  expect_identical(w$thiessen_source, "from the geometry")
  expect_equal(w$weights$thiessen, c(a = 1))
  # Neither: thiessen and equal skipped; only those asked for are kept.
  w <- .rain_weight_sets(NULL, c("a", "b"), NULL, c("thiessen", "equal_all"))
  expect_identical(names(w$weights), "equal_all")
  expect_identical(names(w$skipped), "thiessen")
})

# Guards: a surface on the wet steps put back on every step
test_that("the wet steps' values put back", {
  expect_equal(.rain_on_wet_steps(c(3, 5), c(0, NA, 0, 0), c(1, 4)), c(3, NA, 0, 5))
})

# Guards: the long-term average at each cell and the catchment's mean over those inside
test_that("the long-term average's cells", {
  # A grid rising 100 mm a year each column east: the mask's cells, 1000 and 1100, average 1050.
  local_mocked_bindings(lta_at = function(grid, x, y) 1000 + 100 * x)
  mask <- matrix(c(TRUE, FALSE, TRUE, FALSE), 2)
  l <- .rain_lta_cells(NULL, c(0, 1), c(0, 1), mask)
  expect_equal(l$cells, matrix(c(1000, 1100, 1000, 1100), 2))
  expect_equal(l$catchment, 1000)
  mask[2, 1] <- TRUE
  expect_equal(.rain_lta_cells(NULL, c(0, 1), c(0, 1), mask)$catchment, mean(c(1000, 1100,
                                                                                 1000)))
  local_mocked_bindings(lta_at = function(grid, x, y) ifelse(x > 0, NA, 1000))
  expect_error(.rain_lta_cells(NULL, c(0, 1), c(0, 1), mask), "no value for part")
})
