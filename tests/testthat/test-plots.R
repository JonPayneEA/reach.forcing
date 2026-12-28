# Tests for the plots of events, the flow's quality codes and the water balance: plot(),
# autoplot() and the descriptions both draw.

visuals_events <- function() {
  set.seed(9)
  n <- 24 * 200
  rain <- ifelse(stats::runif(n) < 0.05, stats::rexp(n, 0.3), 0)
  flow <- as.numeric(stats::filter(rain, 0.96, method = "recursive")) / 8 + 0.2
  time <- seq(as.POSIXct("2021-01-01", tz = "UTC"), by = 3600, length.out = n)
  list(rain = rain, flow = flow,
       events = find_events(rain, flow, time, dt = 1, area_km2 = 15))
}

# Scored as reach.hydro::event_scores() scores a model: every peak out by `ratio`, `late` hours late.
scored_events <- function(events, ratio, late = 0) {
  events$observed_peak <- events$peak_flow
  events$simulated_peak <- ratio * events$peak_flow
  events$timing_error_h <- late
  events
}

# ---- Events ------------------------------------------------------------------------------

test_that("as_events() marks a table once, and refuses anything else", {
  d <- data.frame(rain_mm = 1)
  expect_s3_class(as_events(d), c("pdm_events", "data.frame"), exact = TRUE)
  expect_identical(as_events(as_events(d)), as_events(d))
  expect_error(as_events(list(1)), "must be a data frame")
  screened <- screen_events(visuals_events()$events, visuals_events()$flow)
  expect_s3_class(screened, "pdm_events")
})

# Guards: the balance plot puts each event's rain against its quick flow, draws the limit line
# and counts the events above it; screened events are hollow
test_that("the balance description holds rain, quick flow and the limit", {
  d <- visuals_events()
  ev <- screen_events(d$events, d$flow)
  ev$quickflow_mm[1] <- ev$rain_mm[1] * 3
  ev$runoff_ratio[1] <- 3
  spec <- .events_spec(ev, "balance", 1)
  expect_equal(spec$log, "xy")
  expect_match(spec$subtitle, "1 above a runoff ratio of 1")
  limit <- spec$series[spec$series$label == "Runoff ratio 1 (limit)", ]
  expect_equal(limit$y, limit$x)
  if (any(!ev$use)) expect_true("open" %in% spec$series$geom)
  expect_error(.events_spec(ev[, c("event", "peak_row")], "balance", 1), "needs rain_mm")
})

# Guards: peaks and timing need scored events, count the peaks within 20%, and colour by
# window when the table says which window each event is in
test_that("peak and timing descriptions use scored events", {
  d <- visuals_events()
  expect_error(.events_spec(d$events, "peaks", 1), "event_scores")
  scored <- scored_events(d$events, 1.1, late = 2)
  # 10% high: all within 20%, and the median error is +10%.
  peaks <- .events_spec(scored, "peaks", 1)
  expect_equal(peaks$subtitle, sprintf("%d of %d peaks within 20%%; median error +10%%",
                                       nrow(scored), nrow(scored)))
  scored$period <- rep(c("calibration", "validation"), length.out = nrow(scored))
  windows <- .events_spec(scored, "timing", 1)
  expect_setequal(unique(windows$series$label), c("Calibration", "Validation"))
  expect_match(windows$subtitle, "Median +2.0 h", fixed = TRUE)
})

test_that("event plots draw in both engines", {
  d <- visuals_events()
  scored <- scored_events(screen_events(d$events, d$flow), 0.95)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  for (type in c("balance", "peaks", "timing")) {
    expect_identical(plot(scored, type = type), scored)
    expect_silent(ggplot2::ggplot_build(ggplot2::autoplot(scored, type = type)))
  }
})

# ---- Flags and the reasons a flood was set aside -----------------------------------------

flags_fixture <- function() {
  n <- 24 * 365 * 2
  time <- seq(as.POSIXct("2019-10-01", tz = "UTC"), by = "hour", length.out = n)
  d <- river(n, seed = 4)
  flow <- d$flow
  events <- find_events(d$rain, flow, time, dt = 1, area_km2 = 20)
  code <- rep("Good", n)
  code[events$peak_row[c(1, 4)]] <- "Estimated"
  code[seq.int(events$flow_start[2], events$peak_row[2] - 1L)] <- "Suspect"
  flow[events$flow_start[7] + 0:6] <- NA
  code[is.na(flow)] <- "Missing"
  events <- screen_events(find_events(d$rain, flow, time, dt = 1, area_km2 = 20), flow,
                          quality = code)
  list(time = time, flow = flow, code = code, events = events)
}

test_that("a flood set aside for flagged rain is drawn in its own colour", {
  f <- flags_fixture()
  ev <- f$events
  i <- which(!ev$use)[1]
  ev$flags[i] <- "flagged_rain"
  g <- .event_groups(ev)
  expect_identical(g$label[i], "Flagged rain")
  expect_identical(g$colour[i], event_flag_colours()[["flagged_rain"]])
})

test_that("set-aside floods are told apart by reason, hollow, in the reason's colour", {
  f <- flags_fixture()
  g <- .event_groups(f$events)
  out <- !f$events$use
  expect_true(all(g$geom[out] == "open"))
  expect_true(all(g$geom[!out] == "point"))
  expect_true("Flagged peak" %in% g$label)
  expect_true("Flagged rise" %in% g$label)
  expect_identical(unique(g$colour[g$label == "Flagged peak"]), event_flag_colours()[["flagged_peak"]])
  expect_identical(unique(g$colour[g$label == "Flagged rise"]), event_flag_colours()[["flagged_rise"]])
  # A table with no flags column keeps the single hollow group.
  plain <- f$events[, setdiff(names(f$events), "flags")]
  expect_true(all(.event_groups(plain)$label[!plain$use] == "Screened out"))
  expect_s3_class(ggplot2::autoplot(f$events, "balance"), "ggplot")
})

test_that("flow_quality draws the band, year and record plots", {
  f <- flags_fixture()
  fq <- flow_quality(f$time, f$flow, f$code)
  expect_true(is.data.frame(fq$record))
  expect_identical(sum(fq$record$missing), 7L)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  for (type in c("band", "year", "record")) {
    expect_s3_class(ggplot2::autoplot(fq, type), "ggplot")
    expect_invisible(plot(fq, type = type))
  }
  spec <- .flags_spec(fq, "record", f$events, 1L, NULL, NULL, 48)
  expect_setequal(spec$bands$label, c("Flood window", "Rise to the peak"))
  expect_true(all(c("Flow", "Flagged step") %in% spec$series$label))
  expect_match(spec$subtitle, "of the rise flagged or missing")
  gap <- .flags_spec(fq, "record", NULL, NULL, "2019-10-01", "2019-12-01", 48)
  expect_null(gap$bands)
})

test_that("the flow quality plots refuse what they cannot draw", {
  f <- flags_fixture()
  fq <- flow_quality(f$time, f$flow, f$code)
  expect_error(ggplot2::autoplot(fq, "record", events = f$events, event = 99999L), "row of one event")
  expect_error(ggplot2::autoplot(fq, "record", events = data.frame(a = 1), event = 1L), "from find_events")
  expect_error(ggplot2::autoplot(fq, "record", from = "2030-01-01", to = "2030-02-01"), "no record")
  none <- flow_quality(f$time, f$flow, NULL)
  expect_error(ggplot2::autoplot(none, "band"), "nothing to plot")
})

# ---- The water balance -------------------------------------------------------------------

# Guards: the plots draw in both engines, with the limits and Fu's curve on the Budyko plot
test_that("water balance plots draw in both engines", {
  time <- seq(as.Date("2010-10-01"), as.Date("2014-09-30"), by = "day")
  forcing <- data.frame(time = time, rain = 3, pet = 1.4)
  # A flow of 1.5 mm a day from 20 km2: half the rain, in m3/s.
  wb <- water_balance(forcing, rep(1.5 * 20 / 86.4, length(time)), 20)
  spec <- .balance_spec(wb, "budyko")
  limits <- spec$series[spec$series$label == "Limits: water and energy", ]
  expect_equal(limits$y, c(0, 1, 1))
  years <- spec$series[spec$series$label %in% c("Water years", "Flagged years"), ]
  expect_equal(years$y, rep(0.5, 4))
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  for (type in c("budyko", "years", "double_mass")) {
    expect_identical(plot(wb, type = type), wb)
    expect_silent(ggplot2::ggplot_build(ggplot2::autoplot(wb, type = type)))
  }
})
