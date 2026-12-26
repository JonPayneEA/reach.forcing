# ============================================================ #
# Tool:         test_rain_script
# Description:  The rain comparison's script and settings: what it reads by default, draws and writes
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       compare_rain.R, rain.yml and the stages, as text
# Outputs:      testthat expectations
# Dependencies: testthat
# ============================================================ #

test_that("the rain comparison parses, stops until the area is set, and names its plots", {
  script <- system.file("scripts", "compare_rain.R", package = "reach.forcing")
  expect_true(nzchar(script))
  expect_no_error(parse(text = readLines(script)))
  code <- rain_code()
  # The area is left blank in the template, so the script cannot run on a wrong default.
  defaults <- read_rain_settings(system.file("examples", "rain.yml", package = "reach.forcing"))
  expect_identical(defaults$area_km2, NA_real_)
  expect_true(any(grepl("Fill in area_km2 in the settings file", code, fixed = TRUE)))
  # Every HOW TO READ note, in inst/notes/rain_comparison_plots.R, names a plot the comparison
  # draws, and every plot it draws has a note: 11, four for where the balance fails
  # (balance_years, flood_ratio_vs_rain, record_curves and candidate_band), the largest
  # events' windows (flood_windows), and drop_one_gauge.png, what each gauge adds.
  notes <- names(read_plot_notes(rain_notes_file()))
  expect_length(notes, 17)
  written <- code[!grepl("^\\s*#", code)]
  for (name in notes) {
    expect_true(any(grepl(sprintf('"%s"', name), written, fixed = TRUE)), info = name)
  }
  drawn <- unique(unlist(regmatches(written, gregexpr('"[a-z0-9_]+\\.png"', written))))
  expect_setequal(gsub('"', "", drawn), notes)
})

test_that("the rain comparison's summary is the report's marked blocks, never written apart", {
  code <- rain_code()
  # One product: summary.md comes from the report's own blocks, so it cannot drift from them.
  # The module writer does it, from the report's blocks, and the rain code goes through it.
  expect_true(grepl("blocks = if (report) blocks", gsub("\\s+", " ", paste(code, collapse = " ")),
                     fixed = TRUE))
  expect_true(any(grepl('summary = "summary.md")', deparse(reach.utils::module_finish),
                        fixed = TRUE)))
  expect_false(any(grepl("writeLines(lines", code, fixed = TRUE)))
  # Every alert is a verdict, so every alert is in the summary too.
  expect_true(any(grepl("alert <- function(text, ok) in_summary(report_alert(text, ok))", code,
                        fixed = TRUE)))
  # The settings as used, and what goes to calibration, are in the report.
  expect_true(any(grepl("settings_used.yml", code, fixed = TRUE)))
  expect_true(any(grepl('report_heading("Passed to calibration")', code, fixed = TRUE)))
})

# The settings the script runs on by default: the template, as read_rain_settings() reads it.
rain_defaults <- function() {
  read_rain_settings(system.file("examples", "rain.yml", package = "reach.forcing"))
}

test_that("the rain comparison finds its gauges by default, from a shapefile's centroid", {
  d <- rain_defaults()
  # The default way of working: a search of the Hydrology API around the catchment, the gauges
  # chosen afterwards, the boundary a shapefile, and the radius worked out from the boundary.
  expect_identical(d$gauge_source, "hydrology_api")
  expect_null(d$gauge_ids)
  expect_null(d$search_radius_km)
  expect_identical(d$catchment_boundary, "catchment.shp")
  expect_null(d$thiessen_weights)
})

test_that("the rain comparison has one period for everything, and both multiquadric averages", {
  code <- rain_code()
  # One period cuts every series and sets the downloads; the old download_ names are gone.
  d <- rain_defaults()
  expect_identical(c(d$period_from, d$period_to), c("2015-10-01", "2024-10-01"))
  expect_false(any(grepl("download_from|download_to", code)))
  # The gauges-only and gauges-with-H19 multiquadric averages are both built names.
  expect_true(all(c("multiquadric", "multiquadric_h19") %in% .rain_built_names))
  expect_true(any(grepl("built_names <- .rain_built_names", code, fixed = TRUE)))
})

test_that("the rain comparison can scale the multiquadric by a long-term average grid", {
  code <- rain_code()
  # Off by default; the grid's average is set against each series when given.
  expect_null(rain_defaults()$lta_rain_file)
  expect_true(any(grepl('"multiquadric_lta"', code, fixed = TRUE)))
  expect_true(any(grepl("long_term_average_check.csv", code, fixed = TRUE)))
})

test_that("the gauges can be corrected to the long-term average over a long record", {
  code <- rain_code()
  # Off by default; the correction record has its own window, and the downloads cover both.
  d <- rain_defaults()
  expect_identical(d$lta_correction, "none")
  expect_identical(c(d$correction_from, d$correction_to), c("2010-10-01", "2024-10-01"))
  expect_true(any(grepl("gauge_downloads_record.csv", code, fixed = TRUE)))
})

test_that("the rain comparison is cut to the stretch every series covers", {
  code <- rain_code()
  # The latest first value and the earliest last one, across every series and the flow.
  expect_true(any(grepl("keep <- seq(max(spans[1, ]), min(spans[2, ]))", code, fixed = TRUE)))
  expect_true(any(grepl("the stretch every series covers", code, fixed = TRUE)))
})

test_that("the rain comparison builds the averages chosen in rain_methods", {
  code <- rain_code()
  # Every average is on the list by default, including the two new ones.
  expect_identical(rain_defaults()$rain_methods,
                   c("thiessen", "equal", "equal_all", "idw", "multiquadric", "multiquadric_lta",
                     "kriging", "ked_lta", "h19", "h19_bias", "h19_season", "multiquadric_h19",
                     "ked_h19"))
  # A name the script cannot build is refused, and an average whose inputs are missing is
  # listed as not built, with the reason.
  expect_error(.rain_series_names(data.frame(name = "g"), NULL, "nearest", NULL),
               "rain_methods names averages the script cannot build")
  expect_true(any(grepl("Not built, though asked for:", code, fixed = TRUE)))
})

test_that("the rain comparison counts its years from the month set, calendar years by default", {
  code <- rain_code()
  expect_identical(rain_defaults()$year_start_month, 1)
  expect_true(any(grepl("water_year_start = year_start_month", code, fixed = TRUE)))
})

test_that("the rain comparison needs the reach.forcing it was written for", {
  code <- rain_code()
  need <- sub('.*< "([0-9.]+)".*', "\\1", grep('packageVersion\\("reach.forcing"\\) <', code, value = TRUE))
  expect_length(need, 1)
  # The version it asks for is never newer than the package it ships in.
  expect_true(utils::packageVersion("reach.forcing") >= need)
})

test_that("the rain comparison says how sure its order is and what to calibrate on", {
  code <- rain_code()
  # The floods drawn again 200 times, the places taken in 90% of the draws.
  expect_true(any(grepl("^\\s*draws <- 200$", code)))
  expect_true(any(grepl("place_low", code, fixed = TRUE)))
  # A list for calibration, written out, with near-copies left off: the choosing is
  # .rain_recommend(), tested on its own in test-rain-ranking.R.
  expect_true(any(grepl("recommended_for_calibration.csv", code, fixed = TRUE)))
  expect_true(any(grepl(".rain_recommend(", code, fixed = TRUE)))
  # The conditional merge is kept with a key of the gauges it came from.
  expect_true(any(grepl("radar_merge_key.txt", code, fixed = TRUE)))
  # Kriging with the radar as the drift is kept the same way, with the variogram in its key.
  expect_true(any(grepl("radar_ked_key.txt", code, fixed = TRUE)))
  # Where the balance fails: the diagnosis on the series recommended first.
  expect_true(any(grepl("balance_diagnosis(grid$time,", code, fixed = TRUE)))
  # Whether the rating needs more work, at the head of the section.
  expect_true(any(grepl("follow_up <- rating_follow_up(diagnosis,", code, fixed = TRUE)))
  expect_true(any(grepl("balance_with_candidate.csv", code, fixed = TRUE)))
  expect_true(any(grepl("rating_band = rating_band_share)", code, fixed = TRUE)))
  # Radar by season: why the raw radar sits apart from the gauges.
  expect_true(any(grepl("radar_season <- .rain_radar_season(", code, fixed = TRUE)))
  expect_true(any(grepl("radar_by_season.csv", code, fixed = TRUE)))
  # h19_season: the radar scaled by fixed monthly factors, written for a forecasting system.
  expect_true(any(grepl("season_factors <- radar_season_factors(factor_pairs)", code,
                        fixed = TRUE)))
  expect_true(any(grepl("radar_season_factors.csv", code, fixed = TRUE)))
  # What each gauge adds: drop-one-gauge on the averages recommended, .rain_influence(),
  # tested on its own in test-rain-checks.R.
  expect_true(any(grepl("dropped <- .rain_influence(", code, fixed = TRUE)))
  # And tested out of sample, on alternate water years.
  tested <- "factor_test <- test_season_factors(factor_pairs, water_year_start = 10)"
  expect_true(any(grepl(tested, code, fixed = TRUE)))
  # The gauges' clocks, each against the radar over it or the other gauges: .rain_clocks(),
  # tested on its own in test-rain-checks.R.
  expect_true(any(grepl(".rain_clocks(grid$time, G, gauge_names, radar_at_gauges)", code,
                        fixed = TRUE)))
  expect_true(any(grepl("clock_check.csv", code, fixed = TRUE)))
})
