rain <- data.frame(time = as.Date("2024-01-01") + 0:3, A = c(1, NA, NA, 3), B = c(3, 2, NA, NA))

test_that("a missing gauge's weight is shared, and no gauge at all is missing, not dry", {
  # 0.25 + 2.25 = 2.5; B alone; none; A alone.
  w <- c(A = 0.25, B = 0.75)
  expect_equal(areal_rainfall(rain, w), c(2.5, 2, NA, 3))
  expect_equal(areal_rainfall(as.matrix(rain[c("A", "B")]), w), c(2.5, 2, NA, 3))
  expect_equal(areal_rainfall(data.table::as.data.table(rain), w), c(2.5, 2, NA, 3))
  # Weights are scaled to sum to 1, and one step works as well as many.
  expect_equal(areal_rainfall(rain[1, ], c(B = 3, A = 1)), 2.5)
})

test_that("with no weights every gauge counts equally", {
  expect_equal(areal_rainfall(rain[c("A", "B")]), c(2, 2, NA, 3))
})

test_that("na.rm = FALSE leaves a step missing unless every weighted gauge reports", {
  expect_equal(areal_rainfall(rain, c(A = 0.25, B = 0.75), na.rm = FALSE), c(2.5, NA, NA, NA))
  expect_equal(areal_rainfall(rain, c(A = 0, B = 1), na.rm = FALSE), c(3, 2, NA, NA))
})

test_that("reach.basin's weights go straight in", {
  skip_if_not_installed("reach.basin", "0.2.0")
  w <- reach.basin::FlodeGaugeWeights(c(A = 0.25, B = 0.75), method = "thiessen")
  expect_equal(areal_rainfall(rain, w), c(2.5, 2, NA, 3))
  gauges <- as.matrix(rain[c("A", "B")])
  expect_equal(operational_rain(gauges, w)$rain_mm, c(2.5, 2, NA, 3))
})

test_that("bad inputs are refused", {
  expect_error(areal_rainfall(rain, c(A = 1, C = 1)), "no column for: C")
  expect_error(areal_rainfall(rain, c(0.5, 0.5)), "named by its gauge")
  expect_error(areal_rainfall(rain, c(A = -1, B = 2)), "0 or more")
  expect_error(areal_rainfall(rain), "must be numbers")          # the time is not a gauge
})
