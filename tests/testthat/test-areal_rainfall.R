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

test_that("factors multiply each gauge's rain, and the weights are still shared", {
  w <- c(A = 0.25, B = 0.75)
  f <- c(B = 0.8, A = 1.2)
  # 0.25 x 1.2 + 0.75 x 2.4 = 2.1; B alone 1.6; none; A alone 3.6.
  expect_equal(areal_rainfall(rain, w, factors = f), c(2.1, 1.6, NA, 3.6))
  # Weights that carry their factors need nothing more.
  carried <- structure(w, factors = f)
  expect_equal(areal_rainfall(rain, carried), c(2.1, 1.6, NA, 3.6))
  gauges <- as.matrix(rain[c("A", "B")])
  expect_equal(operational_rain(gauges, carried)$rain_mm, c(2.1, 1.6, NA, 3.6))
  # H19 is not multiplied: (0.25 x 1.2 + 0.75 x 2.4 + 0.5 x 3) / 1.5 = 2.4.
  expect_equal(operational_rain(gauges[1, , drop = FALSE], carried, h19 = 3,
                                h19_weight = 0.5)$rain_mm, 2.4)
  # A gauge with no weight needs no factor.
  expect_equal(areal_rainfall(rain, c(A = 0, B = 1), factors = c(B = 0.8)), c(2.4, 1.6, NA, NA))
  expect_error(areal_rainfall(rain, w, factors = c(A = 1.2)), "no value for: B")
  expect_error(areal_rainfall(rain, w, factors = c(A = 0, B = 1)), "above 0")
})

test_that("SAAR-adjusted weights from reach.basin go straight in", {
  skip_if_not_installed("reach.basin", "0.3.0")
  w <- reach.basin::FlodeGaugeWeights(c(A = 0.25, B = 0.75), method = "thiessen")
  # Factors 1200 / 1000 and 800 / 1000.
  adjusted <- reach.basin::saar_adjusted_weights(
    w, data.frame(notation = c("A", "B"), saar = 1000),
    data.frame(notation = c("A", "B"), saar = c(1200, 800)))
  expect_equal(areal_rainfall(rain, adjusted), c(2.1, 1.6, NA, 3.6))
})

test_that("bad inputs are refused", {
  expect_error(areal_rainfall(rain, c(A = 1, C = 1)), "no column for: C")
  expect_error(areal_rainfall(rain, c(0.5, 0.5)), "named by its gauge")
  expect_error(areal_rainfall(rain, c(A = -1, B = 2)), "0 or more")
  expect_error(areal_rainfall(rain), "must be numbers")          # the time is not a gauge
})
