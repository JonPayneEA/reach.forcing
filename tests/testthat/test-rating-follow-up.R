# ============================================================ #
# Tool:         test-rating-follow-up
# Description:  reach.utils::rating_follow_up() reads a real balance_diagnosis() (its verdicts are
#               tested in reach.utils, on diagnoses made by hand)
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-11-27
# Tier:         1
# Inputs:       A balance diagnosis of daily synthetic data; a hand-made gauging table
# Outputs:      None
# Dependencies: testthat
# ============================================================ #

days <- seq(as.POSIXct("2020-01-01", tz = "UTC"), as.POSIXct("2023-12-31", tz = "UTC"),
            by = 86400)
rain <- (seq_along(days) %% 7) + 1
pet <- rep(1.5, length(days))
floods <- data.frame(rain_start = seq(10, by = 80, length.out = 16), peak_flow = 1:16)
floods$rain_end <- floods$rain_start + 3
floods$peak_row <- floods$rain_end + 1
floods$quickflow_mm <- 2
# Flow 2.8 mm a day: inside Fu's range, so the balance closes and the rating is unlikely.
closes <- balance_diagnosis(days, rep(2.8 * 100 / 86.4, length(days)), list(ref = rain), pet,
                            100, floods, water_year_start = 1)

limbs <- function(residual, within, n) {
  data.frame(limb = 1:2, lower_level = c(0, 1), upper_level = c(1, 999), n_gaugings = n,
             gauged_max_stage = c(1, 2), median_residual_pct = residual,
             share_within_tol = within)
}

test_that("the follow-up reads the diagnosis: its record and its verdict on the rating", {
  f <- rating_follow_up(closes, gaugings = limbs(c(1, 12), c(0.95, 0.4), c(20, 15)))
  expect_identical(f$verdict, "fit a candidate rating")
  # The balance closes, so its row says the rating is unlikely, and nothing else calls for work.
  expect_identical(f$findings$check[1], "balance diagnosis")
  expect_identical(f$findings$status[1], "fine")
  expect_match(f$findings$finding[1], "the rating is unlikely")
  expect_s3_class(closes$record, "pdm_record_summary")
})
