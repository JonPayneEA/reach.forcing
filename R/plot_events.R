# ============================================================
# Tool:         plot_events
# Description:  Plots of an event table: rain against quick flow, peaks and timing
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-28
# Tier:         1
# Inputs:       Events from find_events() or screen_events(), scored or not
# Outputs:      Plots in the Flode chart style, in base R (plot) and ggplot2 (autoplot)
# Dependencies: reach.viz; ggplot2; stats
# ============================================================

#' Plot a table of events
#'
#' Event tables draw three standard plots. They come from [find_events()] and [screen_events()], and
#' from `event_scores()` and `calibration_checks()` in `reach.hydro`, which score a model on each
#' event:
#'
#' | `type` | Shows | Needs |
#' |---|---|---|
#' | `balance` | each event's rain against its quick flow, runoff-ratio lines | `find_events()` |
#' | `peaks` | simulated against observed peak, with 1:1 and a 20% band | `event_scores()` |
#' | `timing` | the timing error of each peak against its size | `event_scores()` |
#'
#' **The balance plot** is a check on the data before it is a check on the model. An event
#' can shed no more quick flow than the rain that fell, so a point above the runoff-ratio line
#' of `max_ratio` means the rain record missed that storm, the area is wrong, or the flow is.
#' Points far below the rest mark rain the gauges recorded but the river did not feel. Screened
#' events ([screen_events()]) are drawn hollow, in the colour of the reason that set them aside
#' (a flagged peak, a flagged rise, gaps, quick flow above rain or a small rise; see
#' [event_flag_colours()]). When the table has a `period` column, as from `calibration_checks()`,
#' the others are coloured by window.
#'
#' @param x,object An event table.
#' @param type One of the plots above.
#' @param max_ratio Runoff ratio drawn as the limit on the balance plot.
#' @param ... Not used.
#' @return `plot()`: `x`, invisibly. `autoplot()`: a ggplot.
#' @examples
#' set.seed(2)
#' n <- 24 * 200
#' time <- seq(as.POSIXct("2021-01-01", tz = "UTC"), by = "hour", length.out = n)
#' rain <- ifelse(stats::runif(n) < 0.03, stats::rexp(n, 0.3), 0)
#' flow <- 0.2 + as.numeric(stats::filter(rain, 0.96, method = "recursive")) / 8
#' events <- find_events(rain, flow, time, dt = 1, area_km2 = 15)
#' plot(events)
#' # Scored against a model that gives every peak 10% low and an hour late.
#' events$observed_peak <- events$peak_flow
#' events$simulated_peak <- 0.9 * events$peak_flow
#' events$timing_error_h <- 1
#' plot(events, type = "peaks")
#' @seealso [find_events()], [screen_events()], [event_flag_colours()]
#' @export
plot.pdm_events <- function(x, type = c("balance", "peaks", "timing"), max_ratio = 1, ...) {
  .draw_base(.events_spec(x, match.arg(type), max_ratio))
  invisible(x)
}

#' @rdname plot.pdm_events
#' @exportS3Method ggplot2::autoplot
autoplot.pdm_events <- function(object, type = c("balance", "peaks", "timing"), max_ratio = 1,
                                ...) {
  .draw_gg(.events_spec(object, match.arg(type), max_ratio))
}

.events_spec <- function(x, type, max_ratio) {
  need <- switch(type, balance = c("rain_mm", "quickflow_mm"),
                 peaks = c("observed_peak", "simulated_peak"),
                 timing = c("observed_peak", "timing_error_h"))
  .check(all(need %in% names(x)), paste0(
    "A ", type, " plot needs ", paste(need, collapse = " and "), ": ",
    if (type == "balance") "events from find_events()" else "events scored by event_scores()"
  ))
  groups <- .event_groups(x)
  switch(type,
    balance = .spec_balance(x, groups, max_ratio),
    peaks = .spec_peaks(x, groups),
    timing = .spec_timing(x, groups)
  )
}

# Which group each event is drawn in: its window when known, hollow when screened out, and then
# by the first reason that set it aside when the table says why (flags).
.screen_reasons <- c(flagged_peak = "Flagged peak", flagged_rise = "Flagged rise",
                     flagged_rain = "Flagged rain", missing_rain = "Missing rain",
                     gaps = "Gaps in the flow", quickflow_above_rain = "Quick flow above rain",
                     small_rise = "Small rise")

.event_groups <- function(x) {
  used <- if ("use" %in% names(x)) x$use %in% TRUE else rep(TRUE, nrow(x))
  window <- if ("period" %in% names(x)) x$period else rep("events", nrow(x))
  colour <- c(calibration = .colour("observed"), validation = unname(reach.viz::flood_palette()["orange"]),
              wettest = .colour("alternative"), outside = .colour("reference"),
              events = .colour("observed"))
  label <- ifelse(used, ifelse(window == "events", "Events",
                               paste(toupper(substring(window, 1, 1)), substring(window, 2),
                                     sep = "")), "Screened out")
  out_colour <- ifelse(used, unname(colour[window]), .colour("reference"))
  if ("flags" %in% names(x)) {
    for (i in which(!used)) {
      raised <- strsplit(x$flags[i], "; ", fixed = TRUE)[[1]]
      first <- names(.screen_reasons)[names(.screen_reasons) %in% raised][1]
      if (!is.na(first)) {
        label[i] <- unname(.screen_reasons[first])
        out_colour[i] <- .set_aside_colour(first)
      }
    }
  }
  data.frame(label = label, colour = out_colour, geom = ifelse(used, "point", "open"))
}

# Points in groups, one layer per group, in a fixed order.
.event_points <- function(xv, yv, groups) {
  order <- c("Events", "Calibration", "Validation", "Wettest", "Outside", unname(.screen_reasons),
             "Screened out")
  present <- intersect(order, unique(groups$label))
  do.call(rbind, lapply(rev(present), function(g) {
    k <- groups$label == g
    .layer(xv[k], yv[k], g, groups$colour[k][1], geom = groups$geom[k][1], lwd = 2.2)
  }))
}

.spec_balance <- function(x, groups, max_ratio) {
  ok <- is.finite(x$rain_mm) & x$rain_mm > 0 & is.finite(x$quickflow_mm) & x$quickflow_mm > 0
  .check(any(ok), "No event has both rain and quick flow to plot")
  pts <- .event_points(x$rain_mm[ok], x$quickflow_mm[ok], groups[ok, ])
  line <- range(pts$x)
  ratios <- unique(c(max_ratio, 0.5, 0.1))
  guides <- do.call(rbind, lapply(ratios, function(r) {
    limit <- r == max_ratio
    .layer(line, line * r,
           if (limit) sprintf("Runoff ratio %g (limit)", r) else paste0(".ratio ", r),
           if (limit) .colour("threshold") else .colour("rule"),
           lty = if (limit) 2 else 1, lwd = 1.2)
  }))
  above <- sum(x$runoff_ratio[ok] > max_ratio, na.rm = TRUE)
  list(series = rbind(guides, pts), log = "xy", xlab = "Event rain (mm)",
       ylab = "Event quick flow (mm)", title = "Event rain and quick flow",
       subtitle = sprintf(paste("%d events, %d above a runoff ratio of %g%s.",
                                "Grey lines: ratios 0.5 and 0.1"),
                          sum(ok), above, max_ratio,
                          if (sum(!ok)) sprintf("; %d without rain or quick flow", sum(!ok)) else
                            ""))
}

.spec_peaks <- function(x, groups) {
  ok <- is.finite(x$observed_peak) & is.finite(x$simulated_peak)
  pts <- .event_points(x$observed_peak[ok], x$simulated_peak[ok], groups[ok, ])
  top <- max(c(pts$x, pts$y)) * 1.05
  band <- rbind(.layer(c(0, top), c(0, top), "1:1", .colour("reference"), lwd = 1.2),
                .layer(c(0, top, NA, 0, top), c(0, top * 1.2, NA, 0, top * 0.8),
                       "Within 20%", .colour("reference"), lty = 2, lwd = 1))
  ratio <- x$simulated_peak[ok] / x$observed_peak[ok]
  within <- abs(ratio - 1) <= 0.2
  list(series = rbind(band, pts), log = "", ylim = c(0, top),
       xlab = "Observed peak (m3/s)", ylab = "Simulated peak (m3/s)", title = "Event peaks",
       subtitle = sprintf("%d of %d peaks within 20%%; median error %+.0f%%", sum(within),
                          sum(ok), 100 * stats::median(ratio - 1)))
}

.spec_timing <- function(x, groups) {
  ok <- is.finite(x$observed_peak) & is.finite(x$timing_error_h)
  list(series = .event_points(x$observed_peak[ok], x$timing_error_h[ok], groups[ok, ]),
       hlines = data.frame(panel = 1L, y = 0, label = "", colour = .colour("reference")),
       log = "", xlab = "Observed peak (m3/s)", ylab = "Simulated peak late by (h)",
       title = "Event timing",
       subtitle = sprintf("Median %+.1f h; positive is late",
                          stats::median(x$timing_error_h[ok])))
}
