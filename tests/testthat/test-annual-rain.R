day <- seq(as.Date("2019-10-01"), as.Date("2022-09-30"), by = "day") # 366, 365 and 365 days
wy <- c(rep(2019L, 366), rep(2020L, 365), rep(2021L, 365))

test_that("annual_rain() adds up each gauge by water year", {
  out <- annual_rain(cbind(A = rep(2, 1096), B = rep(1, 1096)), day)
  expect_equal(out$gauge, rep(c("A", "B"), each = 3))
  expect_equal(out$water_year, rep(2019:2021, 2))
  expect_equal(out$rain_mm, c(732, 730, 730, 366, 365, 365))
  expect_equal(out$coverage, rep(1, 6))
})

test_that("average_annual_rain() gives the mean and its standard error", {
  # Totals of 366, 730 and 1095: mean 2191 / 3; deviations from it squared over 2, then over 3.
  out <- average_annual_rain((wy - 2018) * 1, day)
  totals <- c(366, 2 * 365, 3 * 365)
  expect_equal(out$average_mm, 2191 / 3)
  expect_equal(out$standard_error_mm, sqrt(sum((totals - 2191 / 3)^2) / 2 / 3))
  expect_equal(out[c("years", "first_year", "last_year")],
               data.frame(years = 3L, first_year = 2019L, last_year = 2021L))
})

test_that("a gap is made up at the year's own rate, and a year with too many is left out", {
  rain <- rep(1, 1096)
  rain[which(wy == 2020L)[1:73]] <- NA # a fifth of 2020/21
  out <- annual_rain(rain, day, min_coverage = 0.8)
  expect_equal(out$coverage, c(1, 0.8, 1))
  expect_equal(out$rain_mm, c(366, 365, 365))
  expect_equal(annual_rain(rain, day, 0.8, rescale = FALSE)$rain_mm, c(366, 292, 365))
  expect_equal(average_annual_rain(rain, day)$average_mm, (366 + 365) / 2)
  # The same gap as rows that are not there at all.
  expect_equal(annual_rain(rain[!is.na(rain)], day[!is.na(rain)], min_coverage = 0.8), out)
})

test_that("part years at the ends do not count, and an empty year stays in the table", {
  keep <- day >= as.Date("2019-12-01") & wy != 2020L
  out <- annual_rain(rep(1, 1096)[keep], day[keep])
  expect_equal(out$complete, c(FALSE, FALSE, TRUE))
  expect_equal(out$coverage, c(305 / 366, 0, 1))
  # A part year is what was caught, not scaled up.
  expect_equal(out$rain_mm, c(305, NA, 365))
  one <- average_annual_rain(rep(1, 1096)[keep], day[keep])
  expect_equal(one$years, 1L)
  expect_identical(one$standard_error_mm, NA_real_)
  none <- average_annual_rain(c(1, 1), day[1:2])
  expect_identical(none$average_mm, NA_real_)
  expect_identical(none$first_year, NA_integer_)
})

test_that("15-minute rain turns over at 09:00 on 1 October", {
  time <- seq(as.POSIXct("2020-10-01 09:00", tz = "UTC"),
              as.POSIXct("2022-10-01 08:45", tz = "UTC"), by = 900)
  out <- annual_rain(rep(0.1, length(time)), time)
  expect_equal(out$water_year, 2020:2021)
  expect_equal(out$rain_mm, rep(365 * 96 * 0.1, 2))
})

test_that("negative rain is missing, and bad input is refused", {
  rain <- rep(1, 1096)
  rain[5] <- -9
  expect_message(out <- annual_rain(rain, day, rescale = FALSE), "1 readings")
  expect_equal(out$rain_mm[1], 365)
  expect_error(annual_rain(rep(1, 3), day[c(1, 1, 2)]), "must rise")
  expect_error(annual_rain(matrix(1, 3, 2), day[1:3]), "name each column")
  expect_error(annual_rain(1:3, day[1:2]), "same length")
})
