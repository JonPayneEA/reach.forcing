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

test_that("compare_rain() runs on gauges with no positions, and says what it could not build", {
  folder <- withr::local_tempdir()
  data <- file.path(folder, "data")
  dir.create(data)
  time <- seq(as.POSIXct("2015-10-01", tz = "UTC"), by = 3600, length.out = 366 * 24)
  hour <- seq_along(time)
  # A day's rain every ten days, the same at the three gauges bar a scale of 1, 1.1 and 0.9; the
  # flow follows it, falling away over the days between.
  wet <- as.numeric((hour %% 240) < 24)
  flow <- 1 + 5 * as.numeric(stats::filter(wet, 0.98, method = "recursive")) / 24
  series <- function(name, value) {
    data.table::fwrite(data.frame(time = format(time, "%Y-%m-%d %H:%M:%S"), value = value),
                       file.path(data, name))
  }
  series("flow.csv", flow)
  series("pet.csv", rep(0.05, length(time)))
  for (k in 1:3) series(paste0("g", k, ".csv"), wet * c(1, 1.1, 0.9)[k])
  writeLines(c("x,y", "400000,200000", "408000,200000", "408000,208000", "400000,208000",
               "400000,200000"), file.path(data, "boundary.csv"))
  file.copy(system.file("examples", "rain_short.yml", package = "reach.forcing"),
            file.path(folder, "rain.yml"))
  gauges <- lapply(1:3, function(k) {
    list(name = paste0("g", k), file = paste0("g", k, ".csv"), x = NA, y = NA)
  })
  wanted <- list(area_km2 = 64, step_hours = 1, catchment_boundary = "boundary.csv",
                 period_from = "2015-10-01", period_to = "2016-10-01", gauge_source = "files",
                 flow_file = "flow.csv", pet_file = "pet.csv", gauges = gauges)
  for (n in names(wanted)) {
    reach.utils::set_yaml_setting(file.path(folder, "rain.yml"), n, wanted[[n]])
  }
  suppressWarnings(suppressMessages(compare_rain(folder)))
  summary <- paste(readLines(file.path(folder, "1_rain", "summary.md")), collapse = " ")
  expect_match(summary, "equal_all")
  expect_match(summary, "multiquadric (it needs every gauge's x and y)", fixed = TRUE)
  expect_match(summary, "thiessen (no Thiessen weights were given", fixed = TRUE)
})
