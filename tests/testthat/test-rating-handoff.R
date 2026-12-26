# ============================================================ #
# Tool:         test_rating_handoff
# Description:  The rating review's hand-off read back, and the record's check in a few numbers
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       A hand-off and a record check built by hand
# Outputs:      testthat expectations
# Dependencies: testthat
# ============================================================ #

test_that("the record's summary counts the periods no known rating made, and passes through", {
  # Three assessed periods departing from the known ratings for 1%, 20% and an unknown share of
  # their steps, and one not assessed at 90%: with 5% allowed, one period fits none.
  rc <- list(revisions = data.frame(time = as.POSIXct(character(0), tz = "UTC"),
                                    kind = character(0)),
             periods = data.frame(period = 1:4, assessed = c(TRUE, TRUE, TRUE, FALSE),
                                  known_departing_share = c(0.01, 0.2, NA, 0.9)),
             steps = data.frame(period = 1:4, discharge_cms = 1),
             off_curve = data.frame(volume_m3 = numeric(0)),
             settings = list(step_seconds = 900))
  r <- record_summary(rc)
  expect_s3_class(r, "pdm_record_summary")
  expect_identical(r$unknown_periods, 1L)
  expect_identical(record_summary(r), r)
  # Without the export there is nothing to count.
  rc$periods$known_departing_share <- NULL
  expect_identical(record_summary(rc)$unknown_periods, NA_integer_)
})

# A rating module's hand-off by hand: 15-minute candidate flow 1 to 8 over two hours, one
# flow off the curve, the highest gauging 9 m3/s.
fake_rating_module <- function(catchment, flow = 1:8) {
  module <- file.path(catchment, "2_rating")
  dir.create(file.path(module, "series"), recursive = TRUE, showWarnings = FALSE)
  time <- as.POSIXct("2011-01-01", tz = "UTC") + 900 * (seq_along(flow) - 1)
  data.table::fwrite(data.frame(time = format(time, "%Y-%m-%d %H:%M:%S"), value = flow),
                     file.path(module, "series", "candidate_flow.csv"))
  yaml::write_yaml(list(
    module = module_record("2_rating", "fit a candidate rating", "reach.forcing"),
    step_hours = 0.25,
    record = list(off_curve_share = 0.02, unknown_periods = 0L,
                  revisions = list("2011-06-01 00:00")),
    gauged = list(count = 40L, lowest_stage_m = 0.2, highest_stage_m = 1, highest_m3s = 9),
    candidate = list(fitted = TRUE, flow_file = "series/candidate_flow.csv"),
    rating_band = list(source = "by hand", q = c(1, 10), lower = c(-0.1, -0.2),
                       upper = c(0.1, 0.2)),
    mask = list(list(from = "2011-02-01 00:00", to = "2011-02-02 00:00",
                     reason = "flow off the applied rating")),
    follow_up = list(verdict = "fit a candidate rating", action_needed = TRUE, why = "")),
    file.path(module, "handoff.yml"))
  module
}

test_that("the hand-off reads back, its series averaged onto a longer step", {
  folder <- tempfile("catchment-")
  on.exit(unlink(folder, recursive = TRUE), add = TRUE)
  expect_null(read_rating_handoff(file.path(folder, "2_rating")))
  module <- fake_rating_module(folder)
  hours <- as.POSIXct("2011-01-01", tz = "UTC") + 3600 * (0:2)
  h <- read_rating_handoff(module, hours, step_hours = 1)
  # The first hour is the mean of 1 to 4, 2.5; the second of 5 to 8, 6.5; the third has none.
  expect_identical(h$candidate_flow, c(2.5, 6.5, NA))
  # At the hand-off's own step, the values as they are.
  quarters <- as.POSIXct("2011-01-01", tz = "UTC") + 900 * (0:1)
  expect_identical(read_rating_handoff(module, quarters, 0.25)$candidate_flow, c(1, 2))
  expect_s3_class(h$record, "pdm_record_summary")
  expect_identical(h$record$off_curve_share, 0.02)
  expect_identical(h$record$unknown_periods, 0L)
  expect_identical(h$record$revisions, as.POSIXct("2011-06-01", tz = "UTC"))
  expect_true(is.na(h$record$above_top_share))
  expect_identical(h$mask$reason, "flow off the applied rating")
  expect_identical(h$rating_band$q, c(1, 10))
  # A missing step in the hour leaves that hour out.
  module <- fake_rating_module(folder, flow = c(1, 2, NA, 4, 5, 6, 7, 8))
  expect_identical(read_rating_handoff(module, hours, 1)$candidate_flow, c(NA, 6.5, NA))
})
