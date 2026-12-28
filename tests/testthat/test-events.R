# Tests for response_time_dmca() and find_events().

# Guards: the response time of a symmetric response is its centre of mass, the lag the
# method is defined to estimate
test_that("response_time_dmca recovers the lag of a symmetric response", {
  rain <- random_rain(20000, 1)
  for (k in c(6, 12)) {
    expect_equal(response_time_dmca(rain, respond(rain, triangle(k)))$response_h, k)
  }
  half_hourly <- response_time_dmca(rain, respond(rain, triangle(6)), dt = 0.5)
  expect_equal(half_hourly$response_h, 3)
  expect_equal(half_hourly$window, 13L)
})

# Guards: the compiled search agrees with the R reference
test_that("the compiled DMCA search matches the R reference", {
  rain <- random_rain(5000, 2)
  flow <- 0.3 + respond(rain, triangle(4)) + 0.05 * sin(seq_len(5000) / 50)
  compiled <- response_time_dmca(rain, flow, max_response_h = 60)
  old <- options(reach.forcing.engine = "r")
  on.exit(options(old), add = TRUE)
  reference <- response_time_dmca(rain, flow, max_response_h = 60)
  expect_equal(compiled$response_steps, reference$response_steps)
  expect_lt(max(abs(compiled$curve$rho - reference$curve$rho)), 1e-12)
})

# Guards: the moving mean shrinks its window at the ends, as the published method's does
test_that("the moving mean shrinks at the ends", {
  x <- c(3, 1, 4, 1, 5, 9, 2, 6)
  brute <- vapply(seq_along(x), function(i) mean(x[max(1, i - 2):min(8, i + 2)]), numeric(1))
  expect_equal(.moving_mean(x, 2), brute)
})

# Guards: a search that ends at its longest window warns, and bad input is refused
test_that("response_time_dmca warns at the search limit and checks its input", {
  rain <- random_rain(3000, 3)
  expect_warning(response_time_dmca(rain, respond(rain, triangle(20)), max_response_h = 5),
                 "longest searched")
  expect_error(response_time_dmca(1:3, 1:4), "same length")
  expect_error(response_time_dmca(rain, rain, dt = 0), "dt")
  expect_error(response_time_dmca(rep(0, 100), rep(1, 100)), "does not vary")
})

# Guards: two separate storms on a receding baseflow are two events, with rain windows on the
# storms and flow peaks where the response puts them
test_that("find_events finds known storms", {
  n <- 600
  rain <- numeric(n)
  rain[100:105] <- c(2, 5, 8, 6, 3, 1)
  rain[350:352] <- c(4, 10, 4)
  flow <- 0.5 * exp(-seq_len(n) / 3000) + respond(rain, triangle(6))
  time <- seq(as.POSIXct("2020-01-01", tz = "UTC"), by = 3600, length.out = n)
  ev <- find_events(rain, flow, time, dt = 1, rain_min = 0.2, max_response_h = 30,
                    area_km2 = 10)
  expect_equal(nrow(ev), 2L)
  expect_equal(ev$rain_start, c(100L, 350L))
  expect_equal(ev$rain_end, c(105L, 352L))
  expect_equal(ev$rain_mm, c(25, 18))
  expect_equal(ev$peak_row, c(108L, 357L))
  expect_true(all(ev$flow_start >= ev$rain_start & ev$flow_end > ev$rain_end))
  expect_true(all(ev$flow_end[1] < ev$flow_start[2]))
  expect_equal(ev$rain_start_time, time[ev$rain_start])
  expect_true(all(ev$quickflow_mm > 0 & ev$quickflow_mm < ev$flow_mm))
  expect_true(all(attr(ev, "baseflow") <= flow))
  expect_equal(attr(ev, "rain_min"), 0.2)
  # The default rain_min scales with the step: 0.2 mm/h hourly, 0.04 mm/h daily.
  expect_equal(attr(find_events(rain, flow, dt = 1, max_response_h = 30), "rain_min"), 0.2)
  # When no rain is intense enough to count, there are no events: an empty table.
  quiet <- find_events(rain, flow, dt = 1, rain_min = 100, max_response_h = 30, area_km2 = 10)
  expect_equal(nrow(quiet), 0L)
  expect_true(all(c("rain_start", "flow_end", "runoff_ratio") %in% names(quiet)))
})

# Guards: overlapping events merge into one spanning both
test_that("overlapping events merge", {
  ev <- cbind(rain_start = c(10L, 15L, 40L), rain_end = c(20L, 25L, 45L),
              flow_start = c(12L, 18L, 42L), flow_end = c(30L, 28L, 60L))
  merged <- .merge_overlaps(ev)
  expect_equal(unname(merged[, "rain_start"]), c(10L, 40L))
  expect_equal(unname(merged[, "flow_end"]), c(30L, 60L))
})

# Guards: fragments of one flood merge into one event; independent floods stay apart
test_that("independent events merge the fragments of one flood", {
  rows <- function(...) {
    m <- rbind(...)
    colnames(m) <- c("rain_start", "rain_end", "flow_start", "flow_end")
    m
  }
  # One long flood: a rise to 10 from row 20 to 60 and a fall back by row 100, hourly steps
  q <- c(rep(1, 20), seq(1, 10, length.out = 40), seq(10, 1, length.out = 40), rep(1, 100))
  # Three slices of it, as DMCA-ESR cuts a multi-burst flood: overlapping windows, peaks close
  parts <- rows(c(18, 25, 20, 55), c(40, 45, 50, 62), c(55, 58, 61, 95))
  one <- .independent_rows(parts, q, dt = 1, response_h = 4, separation = 3, trough = 2 / 3)
  expect_equal(nrow(one), 1)
  expect_equal(unname(one[1, ]), c(18, 58, 20, 95))
  # Two floods apart: the flow falls back between them, and the peaks are far apart
  q2 <- c(q[1:110], q[11:110], rep(1, 10))
  two <- .independent_rows(rows(c(18, 25, 20, 100), c(118, 125, 120, 200)), q2, dt = 1,
                           response_h = 4, separation = 3, trough = 2 / 3)
  expect_equal(nrow(two), 2)
  # Close peaks with no real trough between them are one flood even without overlap
  q3 <- c(rep(1, 20), rep(8, 5), 7, rep(9, 5), rep(1, 50))
  near <- .independent_rows(rows(c(18, 22, 20, 25), c(24, 28, 26, 40)), q3, dt = 1,
                            response_h = 4, separation = 3, trough = 2 / 3)
  expect_equal(nrow(near), 1)
  expect_identical(.independent_rows(parts[1, , drop = FALSE], q, 1, 4, 3, 2 / 3),
                   parts[1, , drop = FALSE])
})

# ---- Flow windows that start at the foot of the rise -----------------------------------------

test_that("a flow window that starts up the rising limb is moved back to its foot", {
  flow <- c(rep(1, 20), 1 + 10 * sin(seq(0, pi / 2, length.out = 12))^2, 11 - seq(1, 30) / 3,
            rep(1, 10))
  rows <- cbind(rain_start = 18L, rain_end = 25L, flow_start = 28L, flow_end = 55L)
  out <- .extend_foot(rows, flow, 500L)
  expect_equal(unname(out[1, "flow_start"]), 21L)
  expect_equal(unname(out[1, "flow_end"]), 55L)
  # already at the foot: unchanged
  at_foot <- cbind(rain_start = 18L, rain_end = 25L, flow_start = 21L, flow_end = 55L)
  expect_equal(unname(.extend_foot(at_foot, flow, 500L)[1, "flow_start"]), 21L)
  # bounded by the previous event's window, and by max_steps
  two <- rbind(cbind(rain_start = 1L, rain_end = 3L, flow_start = 2L, flow_end = 24L),
               cbind(rain_start = 18L, rain_end = 25L, flow_start = 28L, flow_end = 55L))
  expect_gt(.extend_foot(two, flow, 500L)[2, "flow_start"], 24L)
  expect_equal(unname(.extend_foot(rows, flow, 3L)[1, "flow_start"]), 25L)
})

# ---- Flow windows that run down the recession ------------------------------------------------

test_that("a flow window that ends high on the recession is extended down it", {
  # A rise from 1 to 11 and a slow recession, with the published window ending at 5.
  flow <- c(rep(1, 20), 1 + 10 * sin(seq(0, pi / 2, length.out = 10))^2,
            11 * exp(-seq(1, 80) / 25) + 0.5, rep(0.5, 20))
  rows <- cbind(rain_start = 18L, rain_end = 25L, flow_start = 21L, flow_end = 45L)
  out <- .extend_recession(rows, flow, 0.1, 500L)
  start <- flow[21]
  peak <- max(flow[21:45])
  expect_gt(out[1, "flow_end"], 45L)
  expect_lte(flow[out[1, "flow_end"]], start + 0.1 * (peak - start))
  expect_gt(flow[45], start + 0.1 * (peak - start))
  expect_equal(unname(out[1, "flow_start"]), 21L)
})

test_that("a window already near its start level, or bounded by the next event, is not moved far", {
  flow <- c(rep(1, 10), 1 + 8 * sin(seq(0, pi, length.out = 30))^2, rep(1, 10))
  rows <- cbind(rain_start = 8L, rain_end = 20L, flow_start = 11L, flow_end = 40L)
  expect_equal(unname(.extend_recession(rows, flow, 0.1, 500L)[1, "flow_end"]), 40L)
  # a second event begins at step 60, so the first window cannot run past step 59
  flow2 <- c(11 * exp(-seq(0, 100) / 60) + 1)
  two <- rbind(cbind(rain_start = 1L, rain_end = 5L, flow_start = 2L, flow_end = 20L),
               cbind(rain_start = 59L, rain_end = 62L, flow_start = 60L, flow_end = 90L))
  out <- .extend_recession(two, flow2, 0.1, 500L)
  expect_lt(out[1, "flow_end"], 59L)
})

# ---- How wet each rain window is -----------------------------------------------------------

test_that("rain_wet_h and rain_gap_h count wet hours and the longest dry run in each window", {
  rain <- c(0, 0, 2, 2, 0, 0, 0, 0, 1, 0.05, 2, 0, 0)
  rows <- cbind(rain_start = 3L, rain_end = 11L, flow_start = 4L, flow_end = 13L)
  w <- .rain_wetness(rows, rain, dt = 1, rain_min = 0.2)
  expect_equal(w$wet_h, 4)          # steps 3, 4, 9 and 11
  expect_equal(w$gap_h, 4)          # steps 5 to 8
  w2 <- .rain_wetness(rows, rain, dt = 2, rain_min = 0.2)   # intensity is rain / dt
  expect_equal(w2$wet_h, 8)         # four wet steps of 2 h: 2 mm in 2 h is 1 mm/h; 0.05 mm is dry
  expect_equal(w2$gap_h, 8)
})

test_that("rain bursts join across short dry gaps and split across long ones", {
  w <- c(FALSE, TRUE, TRUE, FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, TRUE, TRUE)
  b <- .rain_bursts(w, 2L)
  expect_equal(b$from, c(2, 10))
  expect_equal(b$to, c(5, 11))
  expect_equal(nrow(.rain_bursts(w, 10L)), 1L)
  expect_equal(.rain_bursts(rep(FALSE, 4), 2L)$to, 4L)
})

# ---- Cutting a rain window down to its main burst ----------------------------------------------

test_that(".trim_rain_gaps keeps the burst with the most rain, from its first to its last wet step", {
  #        1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16
  rain <- c(0, 1, 1, 0, 0, 0, 0, 0, 0, 5, 6, 0, 0.05, 0, 2, 0)
  rows <- cbind(rain_start = 1L, rain_end = 16L, flow_start = 2L, flow_end = 16L)
  out <- .trim_rain_gaps(rows, rain, dt = 1, rain_min = 0.2, max_gap_h = 2)
  expect_equal(unname(out[1, c("rain_start", "rain_end")]), c(10L, 11L))
  # three dry steps (12 to 14) are allowed, so step 15 joins the burst at 10 and 11
  mid <- .trim_rain_gaps(rows, rain, dt = 1, rain_min = 0.2, max_gap_h = 3)
  expect_equal(unname(mid[1, c("rain_start", "rain_end")]), c(10L, 15L))
  # six dry steps (4 to 9) are allowed, so steps 2 and 3 join as well
  wide <- .trim_rain_gaps(rows, rain, dt = 1, rain_min = 0.2, max_gap_h = 6)
  expect_equal(unname(wide[1, c("rain_start", "rain_end")]), c(2L, 15L))
  # no wet step at all: left alone
  dry <- .trim_rain_gaps(rows, rep(0, 16), dt = 1, rain_min = 0.2, max_gap_h = 3)
  expect_equal(unname(dry[1, c("rain_start", "rain_end")]), c(1L, 16L))
})

# ---- Rain that never quite stops --------------------------------------------------------------

# Two storms, three hours each, with 0.3 mm/h of drizzle for the 40 hours between them, on a
# slowly receding baseflow. The
# drizzle is steady and longer than the averaging window, so its fluctuations are zero and
# DMCA-ESR cuts there, but it is above rain_min (0.2), so neither side has a dry step at the cut.
drizzle_between_storms <- function() {
  rain <- numeric(400)
  rain[100:102] <- c(4, 8, 4)
  rain[103:142] <- 0.3
  rain[143:145] <- c(5, 10, 5)
  list(rain = rain, flow = 0.5 * exp(-seq_len(400) / 3000) + respond(rain, triangle(6)))
}

# Guards: a flood whose rain eases but never stops is found (it used to be dropped)
test_that("rain events that touch are joined, not dropped", {
  d <- drizzle_between_storms()
  for (engine in c("auto", "r")) {
    old <- options(reach.forcing.engine = engine)
    published <- find_events(d$rain, d$flow, dt = 1, max_response_h = 30, join_rain = FALSE)
    joined <- find_events(d$rain, d$flow, dt = 1, max_response_h = 30)
    options(old)
    expect_equal(nrow(published), 0, label = engine)
    expect_equal(nrow(joined), 1, label = engine)
    expect_equal(c(joined$rain_start, joined$rain_end), c(100, 145), label = engine)
    # 16 mm, then 40 hours of 0.3 mm, then 20 mm
    expect_equal(joined$rain_mm, 16 + 12 + 20, label = engine)
    # The larger storm is centred on step 144, and the response peaks 6 steps after its rain
    expect_equal(joined$peak_row, 150, label = engine)
    expect_true(attr(joined, "join_rain"), label = engine)
  }
  expect_error(find_events(d$rain, d$flow, join_rain = NA), "join_rain")
})

# Guards: only events that meet with rain above rain_min on both sides are joined
test_that(".touching_rain joins only across falling rain", {
  rain <- c(0, 2, 2, 2, 2, 0, 3, 0.1, 3, 0)
  # Steps 2-3 meet 4-5 in rain; 7 and 9 are apart by a step below rain_min
  expect_equal(.touching_rain(rain, c(2L, 4L, 7L, 9L), c(3L, 5L, 7L, 9L), 0.2), c(1, 1, 2, 3))
  # Steps 7 and 8 meet, but step 8 is below rain_min
  expect_equal(.touching_rain(rain, c(7L, 8L), c(7L, 9L), 0.2), c(1, 2))
  # An event that starts after it ends joins nothing
  expect_equal(.touching_rain(rain, c(2L, 4L), c(3L, 3L), 0.2), c(1, 2))
  expect_equal(.touching_rain(rain, 2L, 3L, 0.2), 1)
})

# Guards: an event still rising as the next begins to respond becomes part of it
test_that(".rising_into joins an event to the one it runs into", {
  # Flow rises to step 9 (negative fluctuations) and falls after it. The second event starts at
  # step 6 and, with a response time of 2, begins to respond at step 8.
  ff <- c(rep(-1, 9), rep(1, 6))
  into <- function(ff, quiet = TRUE) .rising_into(ff, 15L, c(2L, 6L), c(3L, 7L), c(quiet, TRUE), 2)
  expect_equal(into(ff), c(2L, NA))
  # Not joined when the flow has turned by step 5, or when the first event ended on quiet flow
  expect_equal(into(c(rep(-1, 4), rep(1, 11))), c(NA_integer_, NA))
  expect_equal(into(ff, quiet = FALSE), c(NA_integer_, NA))
})

# Daily rain through a kernel, on a slowly receding baseflow
daily_river <- function(rain, kernel) {
  list(rain = rain, flow = 0.5 * exp(-seq_along(rain) / 3000) + respond(rain, kernel))
}
events_in_both <- function(d, ...) {
  lapply(c(core = "auto", reference = "r"), function(engine) {
    old <- options(reach.forcing.engine = engine)
    on.exit(options(old))
    find_events(d$rain, d$flow, dt = 24, ...)
  })
}

# Guards: a flood that rises on the day of its rain has its peak inside its flow window
test_that("a flood that rises on the same step as its rain is found", {
  # Two thirds of the rain arrives on its own day, so each flood peaks on the day of its storm and
  # its foot is the day before. The storm on day 150 has two more wet days after it.
  rain <- numeric(300)
  storms <- c(50, 100, 150, 200, 250)
  rain[storms] <- c(20, 30, 25, 15, 40)
  rain[151:152] <- c(12, 6)
  d <- daily_river(rain, c(4, 1, 1) / 6)
  for (ev in events_in_both(d)) {
    expect_equal(ev$peak_row, storms)
    expect_equal(ev$flow_start, storms - 1)
    expect_equal(ev$rain_start, storms)
    expect_equal(ev$rain_mm, c(20, 30, 43, 15, 40))
    expect_true(attr(ev, "same_step"))
  }
  for (ev in events_in_both(d, same_step = FALSE)) {
    # The published method keeps only the storm with wet days after its peak, if any
    expect_false(any(setdiff(storms, 150) %in% ev$peak_row))
  }
  expect_error(find_events(d$rain, d$flow, dt = 24, same_step = NA), "same_step")
})

# Guards: a flood followed by steady rain that hides its own signal is not dropped
test_that("an event still rising into the next one joins it", {
  # Rain of 10 mm a day for three days has no fluctuation, so the first event ends there. Its last
  # rain, 2 mm on day 54, is still raising the flow when that steady rain, from day 56, begins to
  # respond. The flood of day 51 (half of the 20 mm the day before) went with it.
  rain <- numeric(300)
  rain[c(100, 150, 200, 250)] <- c(20, 30, 25, 15)
  rain[50:59] <- c(20, 0, 2, 0, 2, 0, 10, 10, 10, 25)
  d <- daily_river(rain, c(0.2, 0.5, 0.2, 0.1))
  for (ev in events_in_both(d, independent = FALSE)) {
    expect_equal(attr(ev, "response")$response_steps, 1)
    expect_equal(c(ev$rain_start[1], ev$rain_end[1]), c(50, 59))
    expect_equal(ev$rain_mm[1], 20 + 2 + 2 + 30 + 25)
    expect_true(ev$flow_start[1] <= 51)
  }
  for (ev in events_in_both(d, independent = FALSE, join_rain = FALSE)) {
    expect_gt(ev$flow_start[1], 51)
  }
})

# Guards: joining loses nothing the published method finds, and both engines join alike
test_that("every published event keeps its rain when rain events are joined", {
  set.seed(4)
  n <- 20000
  wet <- stats::filter(stats::rnorm(n), 0.9, method = "recursive")
  rain <- round(pmax(as.numeric(wet) - 1, 0) * 0.6, 2)
  flow <- 1 + respond(rain, triangle(5))
  windows <- c("rain_start", "rain_end", "flow_start", "flow_end")
  run <- function(changed) {
    find_events(rain, flow, max_response_h = 40, independent = FALSE, recession = NULL,
                foot = FALSE, join_rain = changed, same_step = changed)[windows]
  }
  published <- run(FALSE)
  joined <- run(TRUE)
  expect_gt(nrow(joined), nrow(published))
  held <- vapply(seq_len(nrow(published)), function(i) {
    any(joined$rain_start <= published$rain_start[i] & joined$rain_end >= published$rain_end[i])
  }, logical(1))
  expect_true(all(held))
  old <- options(reach.forcing.engine = "r")
  on.exit(options(old), add = TRUE)
  expect_identical(as.matrix(run(TRUE)), as.matrix(joined))
  expect_identical(as.matrix(run(FALSE)), as.matrix(published))
})

# Guards: the C core and the R reference find the same events and totals, on a record with gaps,
# where rounding in the running sums decides which steps are quiet
test_that("the C core matches the R reference event for event", {
  d <- river(8760, 9)
  d$flow[c(500:700, 6000:6100)] <- NA
  d$rain[3000:3010] <- NA
  run <- function() find_events(d$rain, d$flow, dt = 1, area_km2 = 20)
  core <- run()
  old <- options(reach.forcing.engine = "r")
  on.exit(options(old), add = TRUE)
  reference <- run()
  expect_gt(nrow(core), 10)
  positions <- c("rain_start", "rain_end", "flow_start", "flow_end", "peak_row")
  expect_identical(as.matrix(core[positions]), as.matrix(reference[positions]))
  numbers <- c("rain_mm", "peak_flow", "flow_mm", "quickflow_mm", "runoff_ratio")
  expect_equal(core[numbers], reference[numbers], tolerance = 1e-12)
  expect_equal(attr(core, "baseflow"), attr(reference, "baseflow"), tolerance = 1e-12)
})

# Guards: the published windows, totals and baseflow line of the golden files (see
# inst/golden/README.md), in both engines: positions exactly, numbers to rounding
test_that("both engines reproduce the golden files", {
  golden <- function(name) {
    utils::read.csv(system.file("golden", name, package = "reach.forcing", mustWork = TRUE))
  }
  cases <- golden("events_cases.csv")
  for (i in seq_len(nrow(cases))) {
    ec <- cases[i, ]
    series <- golden(paste0(ec$case, "_events_series.csv"))
    want <- golden(paste0(ec$case, "_events_expected.csv"))
    rho <- golden(paste0(ec$case, "_events_rho.csv"))$rho
    base <- golden(paste0(ec$case, "_events_baseflow.csv"))$baseflow_m3s
    for (engine in c("auto", "r")) {
      old <- options(reach.forcing.engine = engine)
      ev <- find_events(series$rain_mm, series$flow_m3s, dt = ec$dt, rain_min = ec$rain_min,
                        max_response_h = ec$h_max * ec$dt, area_km2 = ec$area_km2,
                        independent = FALSE, recession = NULL, foot = FALSE,
                        join_rain = FALSE, same_step = FALSE, fill_gap_h = 0)
      options(old)
      label <- paste(ec$case, engine)
      for (p in c("rain_start", "rain_end", "flow_start", "flow_end", "peak_row")) {
        expect_identical(as.numeric(ev[[p]]) - 1, as.numeric(want[[p]]), label = label)
      }
      expect_equal(attr(ev, "response")$curve$rho, rho, tolerance = 1e-10, label = label)
      expect_equal(attr(ev, "baseflow"), base, tolerance = 1e-10, label = label)
      # The files give a quick flow of 0 where a window starts or ends on missing flow, as the core
      # does; find_events() says it is missing.
      adrift <- is.na(series$flow_m3s[want$flow_start + 1]) |
        is.na(series$flow_m3s[want$flow_end + 1])
      want[adrift, c("quickflow_mm", "runoff_ratio")] <- NA
      for (col in c("rain_mm", "peak_flow", "flow_mm", "quickflow_mm", "runoff_ratio")) {
        expect_equal(ev[[col]], want[[col]], tolerance = 1e-10, label = paste(label, col))
      }
    }
  }
})

# ---- Gaps ----------------------------------------------------------------------------------

# Guards: short gaps are filled by a straight line, long ones and those at the ends are not
test_that(".fill_short_gaps fills only short gaps inside the record", {
  x <- c(NA, 2, NA, NA, 8, NA, NA, NA, 4, NA)
  expect_equal(.fill_short_gaps(x, 2), c(NA, 2, 4, 6, 8, NA, NA, NA, 4, NA))
  expect_equal(.fill_short_gaps(x, 3)[6:8], c(7, 6, 5))
  expect_identical(.fill_short_gaps(x, 0), x)
})

# Guards: missing flow counted as zero, so a single missing step ended a flood early
test_that("a missing step on the recession does not end the event", {
  d <- river(24 * 200, 7)
  whole <- find_events(d$rain, d$flow, dt = 1, area_km2 = 20)
  windows <- c("rain_start", "rain_end", "flow_start", "flow_end", "peak_row")
  e <- which.max(whole$peak_flow)
  peak <- whole$peak_row[e]
  biggest <- function(step, ...) {
    flow <- d$flow
    flow[step] <- NA
    ev <- find_events(d$rain, flow, dt = 1, area_km2 = 20, ...)
    ev[ev$peak_row == peak, ]
  }
  for (engine in c("auto", "r")) {
    old <- options(reach.forcing.engine = engine)
    for (step in peak + 1:3) {
      gap <- biggest(step)
      expect_equal(unlist(gap[windows]), unlist(whole[e, windows]))
      # The line across one step is near the curve.
      expect_equal(gap$quickflow_mm, whole$quickflow_mm[e], tolerance = 0.01)
      expect_equal(gap$flow_missing, 1 / (whole$flow_end[e] - whole$flow_start[e] + 1))
      # The published method ends the event at the gap.
      expect_identical(biggest(step, fill_gap_h = 0)$flow_end, step - 1L)
    }
    options(old)
  }
})

# Guards: a missing step between two peaks was read as the flow falling away between them
test_that("missing flow between two peaks does not make them two floods", {
  rows <- rbind(c(1L, 10L, 1L, 40L), c(35L, 50L, 41L, 90L))
  colnames(rows) <- c("rain_start", "rain_end", "flow_start", "flow_end")
  # Two peaks of 10 thirty steps apart, the flow no lower than 9: above two thirds, so one flood.
  flow <- rep(9, 90)
  flow[c(30, 60)] <- 10
  expect_identical(nrow(.independent_rows(rows, flow, 1, 5, 3, 2 / 3)), 1L)
  flow[45] <- NA
  expect_identical(nrow(.independent_rows(rows, flow, 1, 5, 3, 2 / 3)), 1L)
  # A measured 6 is below two thirds of 10: two floods.
  flow[46] <- 6
  expect_identical(nrow(.independent_rows(rows, flow, 1, 5, 3, 2 / 3)), 2L)
})

# Guards: an event whose window ends in a gap was given a quick flow of 0 mm
test_that("quick flow is missing without the flow at an end of the window", {
  rows <- cbind(rain_start = 2L, rain_end = 3L, flow_start = 2L, flow_end = 6L)
  flow <- c(1, 1, 5, 3, 2, 1, 1)
  rain <- c(0, 4, 4, 0, 0, 0, 0)
  table_of <- function(flow) {
    .event_table(rows, rain, flow, NULL, 1, 3.6, list(response_h = 1), 0.2)
  }
  # 3.6 km2 at an hourly step: 1 m3/s is 1 mm. Above a line at 1: 4 + 2 + 1 = 7 mm of 8 mm of rain.
  expect_equal(table_of(flow)$quickflow_mm, 7)
  expect_equal(table_of(flow)$runoff_ratio, 7 / 8)
  flow[6] <- NA
  for (engine in c("auto", "r")) {
    old <- options(reach.forcing.engine = engine)
    gap <- table_of(flow)
    options(old)
    expect_true(is.na(gap$quickflow_mm) && is.na(gap$runoff_ratio))
    expect_equal(gap$peak_flow, 5)
  }
})
