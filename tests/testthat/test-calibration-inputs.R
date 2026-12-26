# The hand-off from compare_rain.R to calibrate_site.R: calibration_inputs.yml, written by
# write_calibration_inputs() and read by read_calibration_inputs().

# A comparison's output folder with the series' files in catchment_rain/, and its hand-off.
comparison <- function(rain = c(thiessen = "catchment_rain/thiessen.csv",
                                multiquadric = "catchment_rain/multiquadric.csv"),
                       step_hours = 0.25, rain_error = 0.12,
                       warnings = "Gauge A's clock: logged in local time.",
                       period = c("2010-10-01", "2018-10-01")) {
  folder <- tempfile("rain_comparison")
  dir.create(file.path(folder, "catchment_rain"), recursive = TRUE)
  for (f in rain) file.create(file.path(folder, f))
  write_calibration_inputs(file.path(folder, "calibration_inputs.yml"), rain, period = period,
                           step_hours = step_hours, rain_error = rain_error,
                           warnings = warnings, made_by = "test")
  folder
}

test_that("the hand-off reads back as written, its paths from its own folder", {
  folder <- comparison()
  ci <- read_calibration_inputs(folder)
  expect_s3_class(ci, "pdm_calibration_inputs")
  home <- normalizePath(folder, winslash = "/")
  # The order is kept: the first calibrates.
  expect_identical(names(ci$rain), c("thiessen", "multiquadric"))
  expect_identical(ci$rain$thiessen, file.path(home, "catchment_rain", "thiessen.csv"))
  expect_identical(ci$rain_error, 0.12)
  expect_identical(ci$step_hours, 0.25)
  expect_identical(ci$period, c("2010-10-01", "2018-10-01"))
  expect_identical(ci$warnings, "Gauge A's clock: logged in local time.")
  # The file itself, or its folder, both serve.
  expect_identical(read_calibration_inputs(file.path(folder, "calibration_inputs.yml"))$rain,
                   ci$rain)
  expect_output(print(ci), "thiessen.csv \\(calibrates\\)")
})

test_that("no rain error and no warnings read as NA and none", {
  ci <- read_calibration_inputs(comparison(rain_error = NA, warnings = character(0)))
  expect_identical(ci$rain_error, NA_real_)
  expect_identical(ci$warnings, character(0))
  expect_output(print(ci), "No warnings")
})

test_that("a missing hand-off or a missing series is refused with what to do", {
  expect_error(read_calibration_inputs(tempdir()), "run compare_rain()")
  folder <- comparison()
  unlink(file.path(folder, "catchment_rain", "multiquadric.csv"))
  expect_error(read_calibration_inputs(folder), "missing for multiquadric")
  expect_error(write_calibration_inputs(tempfile(), c("a.csv"), c("2010-10-01", "2011-10-01"),
                                        0.25), "named character vector")
  expect_error(write_calibration_inputs(tempfile(), c(a = "a.csv"), "2010-10-01", 0.25),
               "two dates")
})

test_that("the comparison writes the hand-off", {
  cr <- rain_code()
  call <- 'write_calibration_inputs(file.path(output_folder, "handoff.yml"),'
  expect_true(any(grepl(call, cr, fixed = TRUE)))
})

test_that("the hand-off carries the mask periods and the rating band", {
  folder <- tempfile("rain_comparison")
  dir.create(file.path(folder, "catchment_rain"), recursive = TRUE)
  file.create(file.path(folder, "catchment_rain", "thiessen.csv"))
  write_calibration_inputs(
    file.path(folder, "calibration_inputs.yml"), c(thiessen = "catchment_rain/thiessen.csv"),
    period = c("2010-10-01", "2018-10-01"), step_hours = 0.25,
    mask = data.frame(from = as.POSIXct("2015-12-05 06:00", tz = "UTC"),
                      to = as.POSIXct("2015-12-07 18:00", tz = "UTC"),
                      reason = "an event thiessen missed"),
    rating_band = data.frame(q = c(1, 50), lower = c(-0.05, -0.2), upper = c(0.05, 0.3)),
    rating_band_source = "the candidate's band")
  ci <- read_calibration_inputs(folder)
  expect_identical(ci$mask, data.frame(from = "2015-12-05 06:00", to = "2015-12-07 18:00",
                                       reason = "an event thiessen missed"))
  expect_identical(ci$rating_band, data.frame(q = c(1, 50), lower = c(-0.05, -0.2),
                                              upper = c(0.05, 0.3)))
  expect_identical(ci$rating_band_source, "the candidate's band")
  expect_output(print(ci), "Mask: 1 periods")
})

# A comparison with a band and a mask, for the peak tolerance tests.
banded <- function() {
  folder <- tempfile("rain_comparison")
  dir.create(file.path(folder, "catchment_rain"), recursive = TRUE)
  file.create(file.path(folder, "catchment_rain", "thiessen.csv"))
  write_calibration_inputs(
    file.path(folder, "calibration_inputs.yml"), c(thiessen = "catchment_rain/thiessen.csv"),
    period = c("2010-10-01", "2018-10-01"), step_hours = 0.25,
    mask = data.frame(from = "2012-01-01 00:00", to = "2012-01-02 00:00", reason = "missed"),
    rating_band = data.frame(q = c(1, 50), lower = c(-0.05, -0.2), upper = c(0.05, 0.3)),
    rating_band_source = "a test band")
  folder
}
