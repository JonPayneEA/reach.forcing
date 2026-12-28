# Tests for water_balance(): water-year totals, the Budyko limits, flags for single bad years and
# for lasting changes, and gaps.

# Six 365-day years of random hourly rain with a constant evaporation, through a unit hydrograph
# that yields 40 per cent of it.
balance_record <- function(years = 6) {
  d <- river(years * 8760, 4)
  time <- as.POSIXct("2018-10-01", tz = "UTC") + 3600 * (seq_along(d$rain) - 1)
  list(forcing = data.frame(time = time, rain = d$rain, pet = 0.09), flow = d$flow - 0.4)
}

in_year <- function(time, ending) {
  time >= as.POSIXct(sprintf("%d-10-01", ending - 1), tz = "UTC") &
    time < as.POSIXct(sprintf("%d-10-01", ending), tz = "UTC")
}

# Guards: totals are right, a sound record raises no flag, and the baseflow index is a share
test_that("water_balance totals a sound record and flags nothing", {
  d <- balance_record()
  wb <- water_balance(d$forcing, d$flow, 20)
  expect_s3_class(wb, "pdm_water_balance")
  expect_equal(wb$years$period,
               c("2018/19", "2019/20", "2020/21", "2021/22", "2022/23", "2023/24"))
  # The record opens at midnight on 1 October 2018, nine hours before its first water year.
  early <- d$forcing$time < as.POSIXct("2018-10-01 09:00", tz = "UTC")
  expect_equal(sum(wb$years$rain_mm), sum(d$forcing$rain[!early]), tolerance = 1e-9)
  expect_equal(wb$record$rain_mm, sum(d$forcing$rain), tolerance = 1e-9)
  expect_equal(wb$record$flow_mm, sum(d$flow) * 3.6 / 20, tolerance = 1e-9)
  expect_equal(wb$record$runoff_ratio, wb$record$flow_mm / wb$record$rain_mm)
  expect_length(wb$flags, 0)
  expect_true(wb$bfi > 0 && wb$bfi < 1)
  expect_output(print(wb), "Nothing implausible")
})

# Guards: a rain gauge under-recording for one year flags that year alone, not a lasting change
test_that("one bad year is flagged on its own", {
  d <- balance_record()
  k <- in_year(d$forcing$time, 2021)
  d$forcing$rain[k] <- d$forcing$rain[k] * 0.45
  wb <- water_balance(d$forcing, d$flow, 20)
  expect_match(wb$years$flags[wb$years$period == "2020/21"], "flow above rain")
  expect_match(wb$years$flags[wb$years$period == "2020/21"], "apart from other years")
  expect_true(all(!nzchar(wb$years$flags[wb$years$period != "2020/21"])))
  expect_null(wb$change$message)
  expect_output(print(wb), "CHECK")
})

# Guards: a new rating from one year on leaves no single year apart, but is found as a change
test_that("a lasting change in the runoff ratio is found", {
  d <- balance_record()
  late <- d$forcing$time >= as.POSIXct("2021-10-01", tz = "UTC")
  d$flow[late] <- d$flow[late] * 1.5
  wb <- water_balance(d$forcing, d$flow, 20)
  expect_equal(wb$change$after_year, "2020/21")
  expect_gt(wb$change$change, 0.25)
  expect_true(any(grepl("changes after water year 2020/21", wb$flags)))
})

# Guards: missing flow leaves rain out too, so a gap is not a dry year; part years are not judged
test_that("gaps and part years are handled", {
  d <- balance_record(years = 4)
  k <- which(in_year(d$forcing$time, 2020))
  d$flow[k[1:2000]] <- NA
  wb <- water_balance(d$forcing, d$flow, 20)
  y <- wb$years[wb$years$period == "2019/20", ]
  expect_lt(y$complete, 0.9)
  expect_equal(y$flags, "incomplete")
  whole <- balance_record(years = 4)
  full <- water_balance(whole$forcing, whole$flow, 20)
  ratio <- full$years$runoff_ratio[full$years$period == "2019/20"]
  expect_equal(y$runoff_ratio, ratio, tolerance = 0.15)
  part <- water_balance(d$forcing[-(1:3000), ], d$flow[-(1:3000)], 20)
  expect_equal(part$years$flags[1], "incomplete")
  expect_error(water_balance(d$forcing[c("rain", "pet")], d$flow, 20), "time, rain and pet")
  expect_error(water_balance(d$forcing, d$flow[-1], 20), "as long as")
  expect_error(water_balance(d$forcing, d$flow, 20, water_year_start = 13), "month")
})

# Guards (regression): with water_year_start = 1 every year was named by the year after it,
# since a year was named by adding one to the calendar year from the start month on. A
# calendar year is now named by itself. A record from 1 October 2018 for six 365-day years
# (2,190 days, to 28 September 2024) holds the end of 2018, 2019 to 2023 whole, and most of
# 2024: seven calendar years, 2018 to 2024, and the rain of 2020 is the rain dated 2020.
test_that("calendar years are named by themselves", {
  d <- balance_record()
  wb <- water_balance(d$forcing, d$flow, 20, water_year_start = 1)
  expect_equal(wb$years$period, as.character(2018:2024))
  in_2020 <- format(d$forcing$time, "%Y") == "2020"
  expect_equal(wb$years$rain_mm[wb$years$period == "2020"], sum(d$forcing$rain[in_2020]),
               tolerance = 1e-9)
  # Water years are named by both their years. The first runs from October 2018 to September
  # 2019; the sixth, from October 2023, is the last.
  expect_equal(water_balance(d$forcing, d$flow, 20)$years$period,
               c("2018/19", "2019/20", "2020/21", "2021/22", "2022/23", "2023/24"))
})

test_that("Fu's curve lies under both limits, and matches its form at an aridity of 1", {
  expect_equal(fu_curve(0), 0)
  expect_lt(fu_curve(5), 1)
  expect_lt(fu_curve(0.5), 0.5)
  # With w = 2 and aridity 1: 1 + 1 - sqrt(1 + 1).
  expect_equal(fu_curve(1, w = 2), 2 - sqrt(2))
})

# Guards: water years split at midnight, and a few opening hours taken for a year
test_that("water years start at 09:00 GMT, and daily values go by their date", {
  # Two years of hourly steps from 09:00 on 1 October 2021, with 1 mm an hour in the nine hours
  # before 09:00 on 1 October 2022 and none elsewhere: 9 mm, all in 2021/22.
  time <- seq(as.POSIXct("2021-10-01 09:00", tz = "UTC"), by = 3600, length.out = 2 * 8760)
  late <- time >= as.POSIXct("2022-10-01", tz = "UTC") &
    time < as.POSIXct("2022-10-01 09:00", tz = "UTC")
  forcing <- data.frame(time = time, rain = as.numeric(late), pet = 0.1)
  years <- water_balance(forcing, rep(1, length(time)), area_km2 = 10)$years
  expect_equal(years$period, c("2021/22", "2022/23"))
  expect_equal(years$rain_mm, c(9, 0))

  # The same record opened nine hours earlier still has two years.
  time <- seq(as.POSIXct("2021-10-01", tz = "UTC"), by = 3600, length.out = 2 * 8760 + 9)
  forcing <- data.frame(time = time, rain = 1, pet = 0.1)
  out <- water_balance(forcing, rep(1, length(time)), area_km2 = 10)
  expect_equal(out$years$steps, c(8760, 8760))
  expect_equal(out$record$steps, 2 * 8760 + 9)

  # Days stamped at midnight: 365 in each.
  time <- seq(as.POSIXct("2021-10-01", tz = "UTC"), by = "day", length.out = 730)
  forcing <- data.frame(time = time, rain = 1, pet = 0.1)
  expect_equal(water_balance(forcing, rep(1, 730), area_km2 = 10)$years$steps, c(365, 365))
})

# Guards: a record or a year with no step holding rain, evaporation and flow together gave
# "missing value where TRUE/FALSE needed"
test_that("nothing to balance is said plainly, and an empty year is incomplete", {
  time <- seq(as.POSIXct("2019-10-01", tz = "UTC"), by = "day", length.out = 731)
  forcing <- data.frame(time = time, rain = 4, pet = 3)
  expect_error(water_balance(forcing, rep(NA_real_, 731), area_km2 = 20), "No step has rain")
  # The first water year, 366 days, has no flow; the second has 1 mm a day.
  flow <- rep(20 / (3.6 * 24), 731)
  flow[1:366] <- NA
  w <- water_balance(forcing, flow, area_km2 = 20, min_complete = 0)
  expect_identical(w$years$flags, c("incomplete", ""))
  expect_equal(w$years$runoff_ratio[2], 0.25)
})
