# ============================================================ #
# Tool:         test_rain_folder
# Description:  Where the rain comparison's files go: tables/, plots/, cache/ or the top
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       A temporary folder
# Outputs:      testthat expectations
# Dependencies: testthat
# ============================================================ #

test_that("the rain module's files go to tables/, plots/, cache/ or the top", {
  folder <- tempfile("module-")
  on.exit(unlink(folder, recursive = TRUE), add = TRUE)
  names <- c("rain_ranking.csv", "gauge_map.png", "gauge_downloads.csv", "radar_cells.rds",
             "radar_merge_key.txt", "handoff.yml", "report.html")
  # By the rule: a cache file to cache/, whatever its extension; any other CSV to tables/; a
  # PNG to plots/; the rest at the top.
  expect_identical(.rain_out(folder, names),
                   file.path(folder, c("tables/rain_ranking.csv", "plots/gauge_map.png",
                                       "cache/gauge_downloads.csv", "cache/radar_cells.rds",
                                       "cache/radar_merge_key.txt", "handoff.yml",
                                       "report.html")))
  expect_true(all(dir.exists(file.path(folder, c("tables", "plots", "cache")))))
})

test_that("a cache file left at the top by an older run moves into cache/", {
  folder <- tempfile("module-")
  on.exit(unlink(folder, recursive = TRUE), add = TRUE)
  dir.create(folder)
  writeLines("kept", file.path(folder, "radar_extract.csv"))
  path <- .rain_out(folder, "radar_extract.csv")
  expect_identical(readLines(path), "kept")
  expect_false(file.exists(file.path(folder, "radar_extract.csv")))
  # A cache file already in cache/ is never overwritten by one left at the top.
  writeLines("stale", file.path(folder, "radar_extract.csv"))
  .rain_out(folder, "radar_extract.csv")
  expect_identical(readLines(path), "kept")
})
