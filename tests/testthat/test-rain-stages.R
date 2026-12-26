# ============================================================ #
# Tool:         test_rain_stages
# Description:  compare_rain()'s stages: the names each takes and gives, and the seeded ranking
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       None
# Outputs:      testthat expectations
# Dependencies: testthat
# ============================================================ #

# Guards: each stage is given only names that exist by then
test_that("the stages' names in and out line up", {
  known <- c(names(.rain_defaults()), "rain_settings", "report")
  for (s in c("data", "checks", "decide", "report", "settings_used")) {
    expect_true(all(.rain_stage_inputs[[s]] %in% known), info = s)
    known <- union(known, .rain_stage_outputs[[s]])
  }
})

test_that("the ranking leaves a session with no random state without one", {
  name <- ".Random.seed"
  old <- if (exists(name, envir = globalenv())) get(name, envir = globalenv())
  on.exit(if (!is.null(old)) assign(name, old, envir = globalenv()))
  set.seed(1)

  rm(list = name, envir = globalenv())
  measures <- data.frame(rain = c("a", "b", "c"), rain_mm_per_year = c(700, 800, 900),
                         lag_h = c(1, 2, 3))
  for (m in setdiff(.rain_better_low, c("total_apart_pct", "lag_apart_h"))) {
    measures[[m]] <- c(1, 2, 3)
  }
  for (m in .rain_better_high) measures[[m]] <- c(3, 2, 1)
  redraw <- function(k) list(missed_pct = c(1, 2, 3), ratio_spread = c(1, 2, 3))
  .rain_rank(measures, data.frame(), 5L, redraw, draws = 5L)
  expect_false(exists(name, envir = globalenv()))
})
