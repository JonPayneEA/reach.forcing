# Tests for screen_events().

screen_data <- function(base = 0, n = 24 * 150) {
  d <- river(n, 21)
  flow <- d$flow + base
  list(flow = flow, events = find_events(d$rain, flow, dt = 1, area_km2 = 20))
}

# Guards: a high, steady baseflow makes rises small relative to it, and the screen catches that
test_that("small rises over a high baseflow are screened out", {
  low <- screen_data()
  high <- screen_data(base = 100)
  a <- screen_events(low$events, low$flow, min_rise = 0.2)
  b <- screen_events(high$events, high$flow, min_rise = 0.2)
  expect_true(all(c("rise_ratio", "flags", "use") %in% names(b)))
  expect_gt(mean(grepl("small_rise", b$flags)), mean(grepl("small_rise", a$flags)))
  expect_true(all(!b$use[grepl("small_rise", b$flags)]))
  # The rise is measured above the baseflow line, so a constant offset leaves quick flow alone.
  expect_equal(b$rise_ratio, (b$peak_flow - attr(b, "baseflow")[b$peak_row]) /
                 attr(b, "baseflow")[b$peak_row])
})

# Guards: quick flow above rain, gaps and peaks above the rating are flagged as documented
test_that("each flag is raised and only the excluded ones drop an event", {
  d <- screen_data()
  ev <- d$events
  ev$runoff_ratio[1] <- 1.5
  flow <- d$flow
  flow[seq.int(ev$flow_start[2], ev$flow_end[2])] <- NA
  top <- max(ev$peak_flow)
  s <- screen_events(ev, flow, min_rise = 0, highest_gauged_m3s = top * 0.99)
  expect_match(s$flags[1], "quickflow_above_rain")
  expect_false(s$use[1])
  expect_match(s$flags[2], "gaps")
  expect_false(s$use[2])
  biggest <- which.max(ev$peak_flow)
  expect_match(s$flags[biggest], "above_gauging")
  expect_true(s$use[biggest] || grepl("quickflow|gaps", s$flags[biggest]))
  strict <- screen_events(ev, flow, min_rise = 0, highest_gauged_m3s = top * 0.99,
                          exclude = c("above_gauging"))
  expect_false(strict$use[biggest])
  expect_true(strict$use[1])
  expect_error(screen_events(ev, flow, exclude = "nonsense"), "exclude")
  expect_error(screen_events(as.data.frame(ev[, 1:3]), flow), "find_events")
  none <- screen_events(ev[0, ], d$flow)
  expect_equal(nrow(none), 0)
})

# ---- Quality flags -----------------------------------------------------------------------

flag_fixture <- function() {
  d <- river(24 * 120, 4)
  list(flow = d$flow, n = length(d$flow),
       events = find_events(d$rain, d$flow, dt = 1, area_km2 = 20))
}

test_that("a flagged peak sets the event aside, and nothing is flagged without codes", {
  f <- flag_fixture()
  q <- rep("Good", f$n)
  q[f$events$peak_row[1]] <- "Estimated"
  s <- screen_events(f$events, f$flow, min_rise = 0, quality = q)
  expect_match(s$flags[1], "flagged_peak")
  expect_false(s$use[1])
  expect_true(all(s$use[-1]))
  plain <- screen_events(f$events, f$flow, min_rise = 0)
  expect_false(any(grepl("flagged", plain$flags)))
  expect_false("flagged_rise_share" %in% names(plain))
})

test_that("a flagged rise is set aside, a flagged recession is not", {
  f <- flag_fixture()
  e <- f$events
  rise <- rep("Good", f$n)
  i <- seq.int(e$flow_start[2], e$peak_row[2] - 1L)
  rise[i] <- "Suspect"
  s <- screen_events(e, f$flow, min_rise = 0, quality = rise)
  expect_match(s$flags[2], "flagged_rise")
  expect_false(grepl("flagged_peak", s$flags[2]))
  expect_false(s$use[2])
  tail_only <- rep("Good", f$n)
  after <- seq.int(e$peak_row[3] + 1L, e$flow_end[3])
  tail_only[after] <- "Estimated"
  s2 <- screen_events(e, f$flow, min_rise = 0, quality = tail_only)
  expect_false(grepl("flagged", s2$flags[3]))
  expect_true(s2$use[3])
})

test_that("good_codes and max_flagged_rise decide what counts", {
  f <- flag_fixture()
  e <- f$events
  q <- rep("1", f$n)
  q[e$peak_row[1]] <- "2"
  expect_match(screen_events(e, f$flow, min_rise = 0, quality = q)$flags[1], "flagged_peak")
  # With "2" named good, the same record raises nothing.
  s <- screen_events(e, f$flow, min_rise = 0, quality = q, good_codes = c("1", "2"))
  expect_false(any(grepl("flagged", s$flags)))
  # A looser rise limit lets a mostly flagged rise through.
  rise <- rep("Good", f$n)
  rise[seq.int(e$flow_start[2], e$peak_row[2] - 1L)] <- "Suspect"
  loose <- screen_events(e, f$flow, min_rise = 0, quality = rise, max_flagged_rise = 1)
  expect_false(grepl("flagged_rise", loose$flags[2]))
  expect_error(screen_events(e, f$flow, quality = rep("Good", 3)), "one code a step")
  expect_error(screen_events(e, f$flow, quality = q, max_flagged_rise = 2), "between 0 and 1")
})

test_that("a flagged step in an event's rain window sets the event aside", {
  f <- flag_fixture()
  e <- f$events
  rain_q <- rep("Good", f$n)
  rain_q[e$rain_start[2]] <- "Estimated"
  s <- screen_events(e, f$flow, min_rise = 0, rain_quality = rain_q)
  expect_match(s$flags[2], "flagged_rain")
  expect_false(s$use[2])
  expect_true(all(s$use[-2]))
  expect_gt(s$flagged_rain_share[2], 0)
  # Flagged rain outside every rain window leaves the events alone.
  outside <- rep("Good", f$n)
  gap <- setdiff(seq_len(f$n), unlist(Map(seq.int, e$rain_start, e$rain_end)))
  outside[gap[1]] <- "Suspect"
  s2 <- screen_events(e, f$flow, min_rise = 0, rain_quality = outside)
  expect_false(any(grepl("flagged_rain", s2$flags)))
  # A looser share lets a mostly good window through; nothing is raised without codes.
  loose <- screen_events(e, f$flow, min_rise = 0, rain_quality = rain_q, max_flagged_rain = 1)
  expect_false(any(grepl("flagged_rain", loose$flags)))
  expect_false("flagged_rain_share" %in% names(screen_events(e, f$flow, min_rise = 0)))
  expect_error(screen_events(e, f$flow, rain_quality = rep("Good", 3)), "one code a step")
  expect_error(screen_events(e, f$flow, rain_quality = rain_q, max_flagged_rain = -1),
               "between 0 and 1")
})

test_that("the rain codes have their own good set, separate from the flow's", {
  f <- flag_fixture()
  e <- f$events
  rain_q <- rep("Good", f$n)
  rain_q[e$rain_start[2]] <- "Estimated"
  # "Estimated" counted as good rain leaves the event in, whatever the flow's good set says.
  ok <- screen_events(e, f$flow, min_rise = 0, rain_quality = rain_q,
                      good_codes = "Good", rain_good_codes = c("Good", "Estimated"))
  expect_false(any(grepl("flagged_rain", ok$flags)))
  # The flow's good set no longer decides the rain: "Estimated" is good for flow only.
  flow_set <- screen_events(e, f$flow, min_rise = 0, rain_quality = rain_q,
                            good_codes = c("Good", "Estimated"), rain_good_codes = "Good")
  expect_match(flow_set$flags[2], "flagged_rain")
  # Left NULL, the rain uses the flow's set, as before.
  same <- screen_events(e, f$flow, min_rise = 0, rain_quality = rain_q,
                        good_codes = c("Good", "Estimated"))
  expect_false(any(grepl("flagged_rain", same$flags)))
  expect_error(screen_events(e, f$flow, rain_quality = rain_q, rain_good_codes = 1),
               "rain_good_codes must be text")
})

# ---- Missing rain and flow -----------------------------------------------------------------

# Guards: missing rain counts as zero, so the event had too little rain and nothing said so
test_that("an event with missing rain is left out", {
  d <- river(24 * 120, 4)
  whole <- find_events(d$rain, d$flow, dt = 1, area_km2 = 20)
  e <- which(whole$rain_end - whole$rain_start >= 3 & seq_len(nrow(whole)) > 1)[1]
  rain <- d$rain
  # The step after the event's first wet one: the window still starts and ends in the same place.
  rain[whole$rain_start[e] + 1L] <- NA
  ev <- find_events(rain, d$flow, dt = 1, area_km2 = 20)
  k <- which(ev$rain_start == whole$rain_start[e])
  expect_equal(ev$rain_missing[k], 1 / (ev$rain_end[k] - ev$rain_start[k] + 1))
  expect_true(all(ev$rain_missing[-k] == 0))
  s <- screen_events(ev, d$flow, min_rise = 0)
  expect_match(s$flags[k], "missing_rain")
  expect_false(s$use[k])
  expect_false(any(grepl("missing_rain", s$flags[-k])))
  expect_false(any(grepl("missing_rain", screen_events(ev, d$flow, max_missing_rain = 1)$flags)))
  expect_true(screen_events(ev, d$flow, min_rise = 0, exclude = "gaps")$use[k])
  expect_error(screen_events(ev, d$flow, max_missing_rain = 2), "max_missing_rain")
})

# Guards: a window ending in a long gap has no baseflow line, however short the gap's share
test_that("an event is left out when the flow is missing at an end of its window", {
  d <- river(24 * 120, 4)
  ev <- find_events(d$rain, d$flow, dt = 1, area_km2 = 20)
  flow <- d$flow
  flow[ev$flow_end[2]] <- NA
  # One step is under a tenth of the window. Filled when the events were found, it is no fault...
  expect_lt(1 / (ev$flow_end[2] - ev$flow_start[2] + 1), 0.1)
  expect_false(grepl("gaps", screen_events(ev, flow, min_rise = 0)$flags[2]))
  # ...but with nothing filled the event is left out.
  attr(ev, "fill_gap_h") <- 0
  s <- screen_events(ev, flow, min_rise = 0)
  expect_match(s$flags[2], "gaps")
  expect_false(s$use[2])
})
