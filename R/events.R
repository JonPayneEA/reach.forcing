# ============================================================
# Tool:         events
# Description:  Rainfall-runoff events and catchment response time from the records alone
#               (DMCA-ESR, Giani et al. 2021, 2022)
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       rain (mm per step) and flow (any units; m3/s with an area for volumes)
# Outputs:      response time; a table of events
# Dependencies: stats; the C core in src/events_core.c
# ============================================================

#' Catchment response time from rain and flow records
#'
#' Estimates a catchment's response time, the average lag between the centre of mass of rain
#' and the centre of mass of the flow it produces, from the records alone, by detrending
#' moving-average cross-correlation analysis (DMCA; Giani et al., 2021). No model and no
#' baseflow separation are needed.
#'
#' Rain and flow are each accumulated, and each cumulative series has its centred moving
#' average of window `2h + 1` steps subtracted, leaving its fluctuations. The correlation
#' between the two fluctuation series is computed for every half-window `h`; the response time
#' is the `h` at which it is most negative. Rain and flow may be in any units: the correlation
#' does not depend on scale.
#'
#' The data must resolve the delay: with daily data, a catchment that responds within a day
#' shows a response time of one step or less. A minimum at the largest window searched means
#' the search was too short, and a warning says so.
#'
#' @param rain Rain per step (mm). Missing values count as zero.
#' @param flow Flow per step, in any units. Missing values count as zero in the cumulative
#'   series, as in the published method, so long gaps distort the estimate.
#' @param dt Time step, hours.
#' @param max_response_h Longest response time searched, hours. The default, 150 hours,
#'   follows the published example for hourly data.
#'
#' @return A list: `response_h` (hours), `response_steps`, `window` (the moving-average
#'   window, `2 * response_steps + 1`, in steps) and `curve`, a data frame of `response_h`
#'   and `rho`, the DMCA correlation at each half-window searched.
#' @references Giani, G., Rico-Ramirez, M. A. and Woods, R. A. (2021). A practical, objective,
#'   and robust technique to directly estimate catchment response time. Water Resources
#'   Research, 57, e2020WR028201. doi:10.1029/2020WR028201
#' @examples
#' set.seed(1)
#' rain <- ifelse(runif(3000) < 0.05, rexp(3000, 0.5), 0)
#' # Flow is the rain delayed by 10 steps and smoothed.
#' flow <- stats::filter(c(rep(0, 10), rain[1:2990]), rep(1 / 5, 5), sides = 1)
#' flow[is.na(flow)] <- 0
#' response_time_dmca(rain, flow)$response_h
#' @seealso [find_events()], `reach.hydro::pdm_response_time()` for a model's own response
#' @export
response_time_dmca <- function(rain, flow, dt = 1, max_response_h = 150) {
  h_max <- .dmca_h_max(rain, flow, dt, max_response_h)
  # The C core (rf_dmca_rho), unless options(reach.forcing.engine = "r") asks for the R reference.
  rho <- if (.engine_wanted()) {
    dmca_rho(as.double(rain), as.double(flow), as.integer(h_max))
  } else {
    .dmca_rho_r(cumsum(.zero_missing(rain)), cumsum(.zero_missing(flow)), h_max)
  }
  .dmca_response(rho, dt)
}

# Checks the shared arguments of the response-time search and returns the largest half-window.
.dmca_h_max <- function(rain, flow, dt, max_response_h) {
  .check(is.numeric(rain) && is.numeric(flow) && length(rain) == length(flow),
         "rain and flow must be numeric vectors of the same length")
  .check(.scalar(dt, 0, strict = TRUE), "dt must be a positive number of hours")
  .check(.scalar(max_response_h, dt), "max_response_h must be at least one time step")
  h_max <- min(floor(max_response_h / dt), floor((length(rain) - 2) / 2))
  .check(h_max >= 1, "The record is too short to search for a response time")
  as.integer(h_max)
}

# The response time from a correlation curve: the half-window with the most negative value.
.dmca_response <- function(rho, dt) {
  .check(any(is.finite(rho)), "Rain or flow does not vary; no response time can be found")
  steps <- which.min(rho)
  h_max <- length(rho)
  if (steps == h_max && h_max > 1) {
    warning("The response time is at the longest searched (", h_max * dt, " h); ",
            "raise max_response_h", call. = FALSE)
  }
  list(response_h = steps * dt, response_steps = steps, window = 2L * steps + 1L,
       curve = data.frame(response_h = seq_len(h_max) * dt, rho = rho))
}

#' Rainfall-runoff events from rain and flow records
#'
#' Finds rainfall-runoff events in continuous records objectively, with the DMCA-based event
#' separation routine (DMCA-ESR) of Giani et al. (2022). It needs no baseflow separation and
#' one setting, `rain_min`, and applies at any time step that resolves the delay between rain
#' and flow. Each event has a rain window and a flow window; a baseflow line joining the flow
#' windows' ends gives each event's quick flow afterwards.
#'
#' The routine, in brief:
#' 1. Estimate the response time with [response_time_dmca()], and take the rain and flow
#'    fluctuations at its window. Rain fluctuations smaller than the largest that `rain_min`
#'    alone could cause are set to zero.
#' 2. An event's core is a run of steps where both fluctuations are non-zero; two steps where
#'    either is zero end it.
#' 3. Move the core's ends outwards to where the rain starts and stops (rain at or below
#'    `rain_min` delimits it), then to where the flow starts to rise and finishes receding
#'    (from the signs of the flow fluctuations, which are negative before the centre of mass
#'    and positive after it).
#' 4. Join rain events that touch with rain still falling, and an event still rising into the next,
#'    unless `join_rain = FALSE`.
#' 5. Discard events with no dry spell around their rain, or whose flow window does not start
#'    before the flow's centre of mass and end after it; merge events that overlap.
#'
#' This is an independent implementation from the published description and its reference
#' code. Three details differ. Rain events are joined (see `join_rain`), and flow that rises within
#' the step its rain falls in has its flow window start there (see `same_step`). And overlapping
#' events merge into one spanning all of them, where the reference code takes the end of the last.
#' Rain windows that would run off either end of the record are discarded.
#'
#' It was checked against the authors' reference code
#' (\url{https://github.com/giuliagiani/DMCA-ESR}), run in Octave, on three synthetic records:
#' two years of hourly data from a fast and a slow catchment, and ten years of daily data. The
#' response times and all 663 event windows were identical, with the published behaviour that
#' `join_rain = FALSE` and `same_step = FALSE` keep. None of those records had overlapping events, so the merging above
#' was not exercised.
#'
#' The work is done by the C core (`rf_find_events()` and `rf_event_summary()` in
#' `src/events_core.h`), which other languages can call directly; `options(reach.forcing.engine = "r")`
#' runs the R reference implementation instead.
#'
#' @param rain Rain per step (mm). Missing values count as zero, so an event with any has too little
#'   rain: `rain_missing` gives their share, and [screen_events()] leaves the event out.
#' @param flow Flow per step, m3/s (or any units if `area_km2` is not given). Short gaps are filled
#'   (see `fill_gap_h`); in a longer one the flow stays missing.
#' @param time Optional times of the steps, carried into the result.
#' @param dt Time step, hours.
#' @param rain_min Smallest rain intensity that counts at this time step, mm/h. By default
#'   0.2 mm/h at an hourly step, scaled by `dt^-0.5` (0.04 mm/h for daily data, 0.4 mm/h for
#'   15-minute data), following the guidance of Giani et al. (2022) for British catchments.
#'   They found results insensitive between about 0.1 and 1 mm/h at hourly scale.
#' @param max_response_h Passed to [response_time_dmca()].
#' @param area_km2 Optional catchment area, km2. With it, flow volumes are in mm and each event
#'   has a runoff ratio.
#' @param independent Merge the events of one flood into one. At short time steps a long flood
#'   fed by several bursts of rain is cut into an event per burst, each a slice of the same
#'   hydrograph, so a list of the largest events counts one flood many times. With
#'   `independent = TRUE`, neighbouring events are one flood unless their peaks are independent
#'   by the rule used for UK peaks-over-threshold series: at least `separation` response times
#'   apart, with the flow between them falling below `trough` times the smaller peak; events
#'   whose flow windows overlap are always one flood. Merged events span all their parts, and
#'   their rain, peak and volumes are worked out afresh. This is the default. `FALSE` gives
#'   an event per burst of rain.
#' @param join_rain Join rain events that touch while rain is still falling above `rain_min`.
#'   DMCA-ESR can cut one long spell of rain into two events with no dry step between them, and
#'   then drops both, because an event must have a dry step on each side; the flood they caused is
#'   lost. With `TRUE` (the default) the two are one event before that rule is applied. So are an
#'   event and the next when its flow is still rising as the next begins to respond: the published
#'   method drops the first, with its rain and any flood within it. `FALSE` follows the published
#'   method. For its events unchanged, also set `same_step = FALSE`, `independent = FALSE`,
#'   `recession = NULL`, `foot = FALSE` and `fill_gap_h = 0`.
#' @param same_step Start the flow window at the foot of the rise when the flow rises within the
#'   step its rain starts in, as it often does in daily data. That foot is one step before the
#'   rain. DMCA-ESR looks for a rise only from the rain's first step on, so it starts such a window
#'   at the next rise, after the peak, or drops the event. With `TRUE` (the default) the peak is
#'   inside the window. `FALSE` follows the published method.
#' @param recession How far down its recession a flow window must run, as the share of the rise
#'   (peak minus the flow at the window's start) the flow must have fallen to. DMCA-ESR ends a
#'   flow window where the sign of the flow fluctuation turns, which on a slow recession can be
#'   while the flow is still well above where it started: the baseflow line then climbs to the
#'   window's end, and the quick flow, the runoff ratio and the scored window are all too short.
#'   A window that ends above `start + recession * (peak - start)` is extended while the flow keeps
#'   falling, up to the flow at that level, the next event or `max_response_h`, and stopping where
#'   the flow rises again by more than 5 per cent. The default is 0.1. `NULL` leaves the published
#'   windows as they are.
#' @param foot Move each flow window's start back to the foot of its rise. DMCA-ESR can start a
#'   window well up the rising limb, so the baseflow line begins on the rise and cuts under the
#'   peak, and the rise falls outside the event. With `TRUE` (the default) the start walks back
#'   while the flow keeps falling going back, to the lowest flow before it climbs again (a climb of
#'   more than 5 per cent over the lowest so far ends the walk), without running into the previous
#'   event or back by more than `max_response_h`. `FALSE` leaves the published windows as they are.
#' @param max_rain_gap_h Cut each event's rain window down to its main burst. A merged flood's
#'   rain window runs from its first burst to its last, so it can hold long dry spells, or a trickle
#'   of rain that did not drive the flow. With a number of hours here, the window's bursts (runs of
#'   steps above `rain_min`, joined across dry gaps of this many hours or fewer) are found and only
#'   the one with the most rain is kept, from its first to its last wet step. Rain in the other
#'   bursts is no longer counted against the event, so its `rain_mm` falls and its runoff ratio
#'   rises: `rain_trimmed_mm` says by how much. Useful values are near the response time. `NULL`,
#'   the default, leaves the windows as DMCA-ESR and the merge made them.
#' @param separation,trough The independence rule: the least gap between peaks, in response
#'   times, and the share of the smaller peak the flow must fall below between them. Missing flow is
#'   no evidence of a fall.
#' @param fill_gap_h Longest gap in the flow, in hours, filled by a straight line between the flows
#'   either side before the events are found and their volumes added up. The published method counts
#'   missing flow as zero, so one missing step can end a flood early. The default is 3 hours. A
#'   filled step is never above the measured flow either side of it, so it is never the peak. The
#'   baseflow line stays missing there, and [screen_events()] still counts it as a gap. 0 fills
#'   nothing, as the published method.
#'
#' @return A data frame with one row per event: `event`, the first and last rows of its rain
#'   window (`rain_start`, `rain_end`) and flow window (`flow_start`, `flow_end`), their times
#'   when `time` is given, `rain_wet_h` (hours in the rain window with rain above `rain_min`) and
#'   `rain_gap_h` (its longest dry run), `rain_trimmed_mm` (rain cut from the window by
#'   `max_rain_gap_h`, 0 without it), `rain_mm`, `peak_row` and `peak_flow` (the largest flow in the flow
#'   window), and with `area_km2`, `flow_mm` and `quickflow_mm` (flow above the baseflow line)
#'   and `runoff_ratio` (quick flow over rain). Both are missing where the flow is missing at either
#'   end of the flow window, since the baseflow line starts and ends there. `rain_missing` and
#'   `flow_missing` are the shares of each window with no measurement. Attributes: `response` (from
#'   [response_time_dmca()]), `rain_min`, `dt` and `baseflow`, the baseflow line.
#' @references Giani, G., Tarasova, L., Woods, R. A. and Rico-Ramirez, M. A. (2022). An
#'   objective time-series-analysis method for rainfall-runoff event identification. Water
#'   Resources Research, 58, e2021WR031283. doi:10.1029/2021WR031283
#' @examples
#' # A made-up catchment: rain passed through a unit hydrograph over a steady baseflow
#' set.seed(1)
#' rain <- ifelse(runif(5000) < 0.03, rexp(5000, 0.3), 0)
#' shape <- dgamma(0:47, 3, 0.4)
#' quick <- stats::filter(c(rep(0, 47), rain), 0.4 * shape / sum(shape), sides = 1)[-(1:47)]
#' flow <- 0.5 + quick * 20 / 3.6 # mm an hour over 20 km2, in m3/s
#' time <- as.POSIXct("2024-01-01", tz = "UTC") + 3600 * (seq_along(rain) - 1)
#' events <- find_events(rain, flow, time, dt = 1, area_km2 = 20)
#' attr(events, "response")$response_h
#' head(events[, c("rain_start_time", "flow_end_time", "rain_mm", "runoff_ratio")])
#' @seealso [screen_events()], [water_balance()], [response_time_dmca()];
#'   `reach.hydro::event_scores()` scores a model on each event
#' @export
find_events <- function(rain, flow, time = NULL, dt = 1, rain_min = NULL,
                        max_response_h = 150, area_km2 = NULL, independent = TRUE,
                        separation = 3, trough = 2 / 3, recession = 0.1,
                        max_rain_gap_h = NULL, foot = TRUE, join_rain = TRUE,
                        same_step = TRUE, fill_gap_h = 3) {
  rain_min <- rain_min %||% (0.2 * dt^-0.5)
  .check(.scalar(rain_min, 0, strict = TRUE), "rain_min must be a positive intensity, mm/h")
  .check(is.null(time) || length(time) == length(rain), "time must match rain in length")
  .check(is.null(area_km2) || .scalar(area_km2, 0, strict = TRUE),
         "area_km2 must be a positive number, or NULL")
  .check(isTRUE(independent) || isFALSE(independent), "independent must be TRUE or FALSE")
  .check(.scalar(separation, 0), "separation must be a nonnegative number of response times")
  .check(.scalar(trough, 0, 1), "trough must lie between 0 and 1")
  .check(is.null(max_rain_gap_h) || .scalar(max_rain_gap_h, 0),
         "max_rain_gap_h must be a nonnegative number of hours, or NULL")
  .check(isTRUE(foot) || isFALSE(foot), "foot must be TRUE or FALSE")
  .check(isTRUE(join_rain) || isFALSE(join_rain), "join_rain must be TRUE or FALSE")
  .check(isTRUE(same_step) || isFALSE(same_step), "same_step must be TRUE or FALSE")
  .check(is.null(recession) || .scalar(recession, 0, 1),
         "recession must lie between 0 and 1, or be NULL for the published flow windows")
  .check(.scalar(fill_gap_h, 0), "fill_gap_h must be a nonnegative number of hours")
  h_max <- .dmca_h_max(rain, flow, dt, max_response_h)
  measured <- is.finite(flow)
  flow <- .fill_short_gaps(flow, floor(fill_gap_h / dt + 1e-9))
  columns <- c("rain_start", "rain_end", "flow_start", "flow_end")
  if (.engine_wanted()) {
    found <- tryCatch(
      find_events_engine(as.double(rain), as.double(flow), dt, rain_min, h_max, join_rain,
                         same_step),
      error = function(e) {
        # The core refuses a record whose rain or flow does not vary; say so as R does.
        .check(FALSE, conditionMessage(e))
      }
    )
    response <- .dmca_response(found$rho, dt)
    rows <- matrix(as.integer(found$events), ncol = 4, dimnames = list(NULL, columns))
  } else {
    response <- response_time_dmca(rain, flow, dt, max_response_h)
    intensity <- .zero_missing(rain) / dt
    h <- response$response_steps
    fl <- .event_fluctuations(intensity, flow, h, rain_min)
    rows <- .dmca_esr(intensity, fl$rain, fl$flow, h, rain_min, join_rain, same_step)
  }
  if (independent) {
    rows <- .independent_rows(rows, flow, dt, response$response_h, separation, trough)
  }
  if (!is.null(recession) && nrow(rows)) {
    rows <- .extend_recession(rows, flow, recession, ceiling(max_response_h / dt))
  }
  if (foot && nrow(rows)) {
    rows <- .extend_foot(rows, flow, ceiling(max_response_h / dt))
  }
  trimmed_mm <- rep(0, nrow(rows))
  if (!is.null(max_rain_gap_h) && nrow(rows)) {
    before <- rows
    rows <- .trim_rain_gaps(rows, rain, dt, rain_min, max_rain_gap_h)
    trimmed_mm <- vapply(seq_len(nrow(rows)), function(e) {
      sum(.zero_missing(rain[before[e, "rain_start"]:before[e, "rain_end"]])) -
        sum(.zero_missing(rain[rows[e, "rain_start"]:rows[e, "rain_end"]]))
    }, numeric(1))
  }
  out <- .event_table(rows, rain, flow, time, dt, area_km2, response, rain_min)
  out$rain_trimmed_mm <- trimmed_mm
  share <- function(missing, a, b) {
    vapply(seq_len(nrow(out)), function(e) mean(missing[a[e]:b[e]]), numeric(1))
  }
  out$rain_missing <- share(!is.finite(rain), out$rain_start, out$rain_end)
  out$flow_missing <- share(!measured, out$flow_start, out$flow_end)
  attr(out, "baseflow")[!measured] <- NA_real_
  attr(out, "independent") <- independent
  attr(out, "max_rain_gap_h") <- max_rain_gap_h
  attr(out, "recession") <- recession
  attr(out, "join_rain") <- join_rain
  attr(out, "same_step") <- same_step
  attr(out, "fill_gap_h") <- fill_gap_h
  out
}

# The flow with each gap of `max_steps` or fewer filled by a straight line between the flows either
# side. Longer gaps, and those at either end of the record, are left.
.fill_short_gaps <- function(flow, max_steps) {
  runs <- rle(!is.finite(flow))
  last <- cumsum(runs$lengths)
  first <- last - runs$lengths + 1L
  short <- which(runs$values & runs$lengths <= max_steps & first > 1L & last < length(flow))
  for (g in short) {
    a <- first[g] - 1L
    b <- last[g] + 1L
    flow[first[g]:last[g]] <- flow[a] + (flow[b] - flow[a]) * seq_len(b - a - 1L) / (b - a)
  }
  flow
}

# Merges events that belong to one flood. Taking the events in time order, each is joined to the
# flood before it unless its peak is independent of that flood's: at least `separation` response
# times later, with the flow between the two peaks falling below `trough` times the smaller one
# (the rule of UK peaks-over-threshold series). Events whose flow windows overlap the flood's are
# always joined. Missing flow between the peaks is no evidence of a fall. A merged flood spans all
# its parts. Returns rows in the form of .dmca_esr().
.independent_rows <- function(rows, flow, dt, response_h, separation, trough) {
  if (nrow(rows) < 2L) return(rows)
  rows <- rows[order(rows[, "flow_start"], rows[, "flow_end"]), , drop = FALSE]
  q <- flow
  q[!is.finite(q)] <- -Inf
  peak_of <- function(a, b) a - 1L + which.max(q[a:b])
  gap <- max(separation * response_h, dt) / dt
  out <- rows[1L, , drop = FALSE]
  peak <- peak_of(rows[1L, "flow_start"], rows[1L, "flow_end"])
  for (e in seq_len(nrow(rows))[-1L]) {
    k <- nrow(out)
    p <- peak_of(rows[e, "flow_start"], rows[e, "flow_end"])
    between <- q[min(peak, p):max(peak, p)]
    smaller <- min(q[peak], q[p])
    independent <- rows[e, "flow_start"] > out[k, "flow_end"] && abs(p - peak) >= gap &&
      any(is.finite(between) & between < trough * smaller)
    if (independent) {
      out <- rbind(out, rows[e, , drop = FALSE])
      peak <- p
    } else {
      out[k, "rain_start"] <- min(out[k, "rain_start"], rows[e, "rain_start"])
      out[k, "rain_end"] <- max(out[k, "rain_end"], rows[e, "rain_end"])
      out[k, "flow_end"] <- max(out[k, "flow_end"], rows[e, "flow_end"])
      if (q[p] > q[peak]) peak <- p
    }
  }
  rownames(out) <- NULL
  out
}

# Cuts a rain window down to its main burst. The bursts are runs of wet steps (above `rain_min`)
# joined across dry gaps of `max_gap_h` or less, so the bursts of one window are separated by
# longer gaps. The burst with the most rain is kept, from its first to its last wet step, and the
# rest of the window is dropped. A window with one burst only loses its dry ends, and one with no
# wet step is left alone. Rain in the dropped bursts is no longer counted against the event.
.trim_rain_gaps <- function(rows, rain, dt, rain_min, max_gap_h) {
  r <- .zero_missing(rain)
  wet <- r / dt > rain_min
  max_gap <- floor(max_gap_h / dt)
  for (e in seq_len(nrow(rows))) {
    a <- rows[e, "rain_start"]
    b <- rows[e, "rain_end"]
    w <- wet[a:b]
    if (!any(w)) next
    bursts <- .rain_bursts(w, max_gap)
    depth <- vapply(seq_len(nrow(bursts)), function(k) {
      sum(r[(a - 1L + bursts$from[k]):(a - 1L + bursts$to[k])])
    }, numeric(1))
    keep <- which.max(depth)
    rows[e, "rain_start"] <- a - 1L + bursts$from[keep]
    rows[e, "rain_end"] <- a - 1L + bursts$to[keep]
  }
  rows
}

# Lets each flow window run on down its recession. DMCA-ESR ends a flow window where the sign of
# the flow fluctuation turns, which on a slow recession can be while the flow is still far above
# where it started, so the baseflow line climbs to the window's end and the quick flow is
# understated. Here a window whose last flow is above `start + recession * (peak - start)` is
# extended while the flow keeps falling, to the first step at or below that level or, failing
# that, to the lowest flow before it rises again (a rise of more than 5 per cent over the lowest
# so far ends the walk, and small wobbles are tolerated). It never runs into the next event's
# windows, nor on for more than `max_steps`. A window already at that level is left alone.
.extend_recession <- function(rows, flow, recession, max_steps) {
  rows <- rows[order(rows[, "flow_start"]), , drop = FALSE]
  n <- length(flow)
  q <- flow
  q[!is.finite(q)] <- NA_real_
  k <- nrow(rows)
  for (e in seq_len(k)) {
    a <- rows[e, "flow_start"]
    b <- rows[e, "flow_end"]
    span <- q[a:b]
    if (all(is.na(span))) next
    peak <- max(span, na.rm = TRUE)
    target <- q[a] + recession * (peak - q[a])
    if (is.na(q[b]) || is.na(target) || q[b] <= target) next
    limit <- if (e < k) min(rows[e + 1L, c("rain_start", "flow_start")]) - 1L else n
    limit <- min(limit, b + max_steps, n)
    low <- q[b]
    best <- b
    j <- b
    while (j < limit) {
      j <- j + 1L
      if (is.na(q[j])) break
      if (q[j] <= low) {
        low <- q[j]
        best <- j
        if (low <= target) break
      } else if (q[j] > 1.05 * low) {
        break
      }
    }
    rows[e, "flow_end"] <- best
  }
  rows
}

# Moves each flow window's start back to the foot of its rise. DMCA-ESR starts a flow window
# where the flow fluctuation turns positive, which can be well up the rising limb, so the baseflow
# line begins on the rise, cuts under the peak, and the rise itself falls outside the event (and
# can trip the small-rise screen). Here the start walks back while the flow keeps falling going
# back, to the lowest flow before it climbs again (a climb of more than 5 per cent over the lowest
# so far ends the walk, and small wobbles are tolerated). It never runs into the previous event's
# windows, nor back by more than `max_steps`. A window already at a foot is left alone.
.extend_foot <- function(rows, flow, max_steps) {
  rows <- rows[order(rows[, "flow_start"]), , drop = FALSE]
  q <- flow
  q[!is.finite(q)] <- NA_real_
  for (e in seq_len(nrow(rows))) {
    a <- rows[e, "flow_start"]
    if (is.na(q[a])) next
    limit <- if (e > 1L) max(rows[e - 1L, c("flow_end", "rain_end")]) + 1L else 1L
    limit <- max(limit, a - max_steps, 1L)
    low <- q[a]
    best <- a
    j <- a
    while (j > limit) {
      j <- j - 1L
      if (is.na(q[j])) break
      if (q[j] < low) {
        low <- q[j]
        best <- j
      } else if (q[j] > 1.05 * low) {
        break
      }
    }
    rows[e, "flow_start"] <- best
  }
  rows
}

# The DMCA correlation for half-windows 1..h_max, in R: the reference for the compiled
# rf_dmca_rho() in the C core (src/events_core.c). Only steps with a full window are scored.
.dmca_rho_r <- function(cum_rain, cum_flow, h_max) {
  n <- length(cum_rain)
  vapply(seq_len(h_max), function(h) {
    keep <- (h + 1L):(n - h)
    fr <- (cum_rain - .moving_mean(cum_rain, h))[keep]
    fq <- (cum_flow - .moving_mean(cum_flow, h))[keep]
    sum(fr * fq) / sqrt(sum(fr^2) * sum(fq^2))
  }, numeric(1))
}

# Missing values as zeros, as the cumulative series of the published method treat them.
.zero_missing <- function(x) {
  x[!is.finite(x)] <- 0
  x
}

# Centred moving average with a window of 2h + 1, shrinking at the ends as MATLAB's movmean
# does, from cumulative sums so each window costs one pass.
.moving_mean <- function(x, h) {
  n <- length(x)
  sums <- c(0, cumsum(x))
  i <- seq_len(n)
  lo <- pmax(1L, i - h)
  hi <- pmin(n, i + h)
  (sums[hi + 1L] - sums[lo]) / (hi - lo + 1L)
}

# Rain and flow fluctuations at the response-time window. Rain fluctuations no larger than
# rain_min could cause, (rain_min / L) (L - 1) / 2 with L = 2h + 1 (Eq. 1 of Giani et al.,
# 2022), are zeroed; flow fluctuations are zeroed only below rounding.
.event_fluctuations <- function(intensity, flow, h, rain_min) {
  cum_rain <- cumsum(intensity)
  cum_flow <- cumsum(.zero_missing(flow))
  rain <- cum_rain - .moving_mean(cum_rain, h)
  flow_fl <- cum_flow - .moving_mean(cum_flow, h)
  window <- 2 * h + 1
  rain[abs(rain) < rain_min / window * (window - 1) / 2] <- 0
  flow_fl[abs(flow_fl) < cum_flow[length(cum_flow)] / 1e15] <- 0
  list(rain = rain, flow = flow_fl)
}

# The ten steps of DMCA-ESR on row numbers. Returns a matrix of rain_start, rain_end,
# flow_start and flow_end, one row per event.
.dmca_esr <- function(rain, fr, ff, h, rain_min, join_rain = TRUE, same_step = TRUE) {
  n <- length(rain)
  cores <- .event_cores(fr * ff)
  bc <- cores$begin
  ec <- cores$end
  k <- length(bc)
  none <- matrix(integer(0), 0, 4, dimnames = list(NULL, c("rain_start", "rain_end",
                                                           "flow_start", "flow_end")))
  if (!k) return(none)
  # A core ends (or starts) on zero rain fluctuations when the two steps after (before) it
  # have them; otherwise it ends on zero flow fluctuations.
  rain_quiet_after <- vapply(ec, function(e) e + 2L < n && all(fr[e + 1:2] == 0), logical(1))
  rain_quiet_before <- vapply(bc, function(b) b > 2L && all(fr[b - 2:1] == 0), logical(1))
  er <- .rain_ends(rain, bc, ec, rain_quiet_after, rain_min)
  br <- .rain_starts(rain, bc, er, rain_quiet_before, rain_min)
  if (join_rain) {
    group <- .touching_rain(rain, br, er, rain_min)
    first <- !duplicated(group)
    last <- !duplicated(group, fromLast = TRUE)
    bc <- bc[first]
    br <- br[first]
    rain_quiet_before <- rain_quiet_before[first]
    ec <- ec[last]
    er <- er[last]
    rain_quiet_after <- rain_quiet_after[last]
  }
  # Step 6: a rain event must start no later than it ends, and be bounded by dry steps.
  ok <- br <= er & br > 1L & er < n
  ok[ok] <- rain[br[ok] - 1L] <= rain_min & rain[er[ok] + 1L] <= rain_min
  br[!ok] <- NA_integer_
  er[!ok] <- NA_integer_
  if (join_rain) {
    into <- .rising_into(ff, n, br, er, rain_quiet_after, h)
    from <- which(!is.na(into))
    ec[from] <- ec[into[from]]
    er[from] <- er[into[from]]
    rain_quiet_after[from] <- rain_quiet_after[into[from]]
    br[into[from]] <- NA_integer_
    er[into[from]] <- NA_integer_
  }
  ef <- .flow_ends(ff, n, bc, ec, br, er, rain_quiet_after, h)
  bf <- .flow_starts(ff, bc, br, ef, rain_quiet_before)
  with_rain <- which(same_step & rain_quiet_before & .rises_with_rain(ff, br) & !is.na(ef))
  bf[with_rain] <- br[with_rain] - 1L
  # Step 9: a flow window must end after it starts, start on a rising (negative) fluctuation
  # and end on a falling (positive) one, and not lead its rain, but for a rise within the rain's
  # first step, which is one step ahead of it.
  ok <- !is.na(br) & !is.na(bf) & !is.na(ef) & bf <= n & ef <= n
  earliest <- br
  earliest[with_rain] <- br[with_rain] - 1L
  ok[ok] <- ef[ok] > bf[ok] & ff[bf[ok]] <= 0 & ff[ef[ok]] >= 0 & bf[ok] >= earliest[ok] &
    ef[ok] >= er[ok]
  if (!any(ok)) return(none)
  .merge_overlaps(cbind(rain_start = br[ok], rain_end = er[ok], flow_start = bf[ok],
                        flow_end = ef[ok]))
}

# Step 3: runs of non-zero bivariate fluctuations; two consecutive zero steps end a run (one
# can be a change of sign at the centre of mass).
.event_cores <- function(fb) {
  n <- length(fb)
  begin <- end <- integer(n %/% 2L + 1L)
  g <- 0L
  q <- 1L
  while (q + 1L <= n) {
    if (abs(fb[q]) > 0) {
      g <- g + 1L
      begin[g] <- q
      while (q + 1L < n && (abs(fb[q]) + abs(fb[q + 1L])) > 0) {
        q <- q + 1L
      }
      end[g] <- q - 1L
    }
    q <- q + 1L
  }
  list(begin = begin[seq_len(g)], end = end[seq_len(g)])
}

# Moves from step i by `by` (1 or -1) for as long as keep(i) holds; returns where it stops.
# Every edge search of DMCA-ESR is such a walk.
.walk <- function(i, by, keep) {
  while (keep(i)) i <- i + by
  i
}

# Step 4: the end of each rain event. Ended on quiet rain: back to the last wet step, or, if
# still raining, on to the last step above rain_min before the next core. Ended on quiet flow:
# back through the rain to the last step above rain_min, within the core.
.rain_ends <- function(rain, bc, ec, quiet, rain_min) {
  n <- length(rain)
  vapply(seq_along(ec), function(g) {
    e <- ec[g]
    if (!quiet[g]) return(.back_to_rain(rain, e, bc[g], rain_min))
    if (rain[e] == 0) return(.walk(e, -1L, function(i) i > 1L && rain[i] == 0))
    limit <- if (g < length(bc)) bc[g + 1L] else n
    .walk(e, 1L, function(i) i + 1L < n && rain[i] > rain_min && i < limit) - 1L
  }, integer(1))
}

# For a core that ended on quiet flow: back from e through any rain above rain_min, then through
# the light rain below it, to the last step above rain_min, not before the core's start.
.back_to_rain <- function(rain, e, core_start, rain_min) {
  e <- .walk(e, -1L, function(i) i > 1L && rain[i] > rain_min && i >= core_start)
  .walk(e, -1L, function(i) i > 1L && rain[i] < rain_min && i >= core_start)
}

# Step 5: the start of each rain event. Started from quiet rain with no rain at the core's
# start: on to the first wet step. Otherwise back to the first step above rain_min, not before
# the previous rain event's end.
.rain_starts <- function(rain, bc, er, quiet, rain_min) {
  n <- length(rain)
  vapply(seq_along(bc), function(g) {
    b <- bc[g]
    if (quiet[g] && rain[b] == 0) return(.walk(b, 1L, function(i) i + 1L < n && rain[i] == 0))
    previous <- if (g > 1L) er[g - 1L] else 0L
    .walk(b, -1L, function(i) i > 1L && rain[i] > rain_min && i > previous) + 1L
  }, integer(1))
}

# Numbers the rain events so that events that touch, with rain above rain_min on both sides of
# the join, share a number. Step 6 would drop them all: none has a dry step on both sides.
.touching_rain <- function(rain, br, er, rain_min) {
  k <- length(br)
  if (k < 2L) return(seq_len(k))
  valid <- br <= er
  b <- br[-1L]
  touches <- valid[-1L] & valid[-k] & b == er[-k] + 1L
  touches[touches] <- rain[b[touches]] > rain_min & rain[b[touches] - 1L] > rain_min
  cumsum(c(TRUE, !touches))
}

# For each event, the next event if it begins to respond while this one's flow is still rising, or
# NA. Step 9 would drop this one, since its flow window would end on the rise, and lose its rain and
# any flood within it. They become one event instead.
.rising_into <- function(ff, n, br, er, quiet, h) {
  into <- rep(NA_integer_, length(br))
  valid <- which(!is.na(br))
  for (i in seq_len(max(length(valid) - 1L, 0L))) {
    g <- valid[i]
    later <- valid[i + 1L]
    if (g %in% into || !quiet[g]) next
    limit <- br[later] + h
    if (.walk(er[g], 1L, function(k) k + 1L < n && ff[k] <= 0 && k < limit) >= limit) {
      into[g] <- later
    }
  }
  into
}

# Whether the flow rises within the step each rain event starts in: its fluctuation is already
# positive there, and negative the step before.
.rises_with_rain <- function(ff, br) {
  out <- !is.na(br) & br > 1L
  out[out] <- ff[br[out]] > 0 & ff[br[out] - 1L] < 0
  out
}

# Step 7: the end of each flow event. Core ended on quiet rain: from the rain's end, through
# any remaining rise (negative fluctuations) and then the recession (positive ones), not past
# the next rain event's start plus the response time. Core ended on quiet flow: back from the
# core's end to the last falling step.
.flow_ends <- function(ff, n, bc, ec, br, er, quiet, h) {
  valid <- which(!is.na(br) & !is.na(er))
  out <- rep(NA_integer_, length(bc))
  for (g in valid) {
    if (!quiet[g]) {
      out[g] <- .walk(ec[g], -1L, function(i) i > bc[g] && ff[i] <= 0)
      next
    }
    later <- valid[valid > g]
    limit <- if (length(later)) br[later[1L]] + h else Inf
    f <- .walk(er[g], 1L, function(i) i + 1L < n && ff[i] <= 0 && i < limit)
    out[g] <- .walk(f, 1L, function(i) i + 1L < n && ff[i] > 0 && i < limit) - 1L
  }
  out
}

# Step 8: the start of each flow event, the first rising step (negative fluctuation) from the
# rain's start, or from the core's start when the core began on quiet flow.
.flow_starts <- function(ff, bc, br, ef, quiet) {
  out <- rep(NA_integer_, length(bc))
  for (g in which(!is.na(br) & !is.na(ef))) {
    out[g] <- if (quiet[g]) {
      .walk(br[g], 1L, function(i) ff[i] > 0 && i < ef[g])
    } else {
      .walk(bc[g], 1L, function(i) i <= ef[g] && ff[i] >= 0)
    }
  }
  out
}

# Step 10: events whose rain or flow windows overlap the next event's merge into one spanning
# them all.
.merge_overlaps <- function(ev) {
  if (nrow(ev) < 2L) return(ev)
  group <- cumsum(c(TRUE, !(ev[-nrow(ev), "rain_end"] > ev[-1L, "rain_start"] |
                              ev[-nrow(ev), "flow_end"] > ev[-1L, "flow_start"])))
  cbind(rain_start = tapply(ev[, "rain_start"], group, min),
        rain_end = tapply(ev[, "rain_end"], group, max),
        flow_start = tapply(ev[, "flow_start"], group, min),
        flow_end = tapply(ev[, "flow_end"], group, max))
}

# A baseflow line joining the flow events' delimiters in turn, never above the flow (as in
# the reference code's BASEFLOW_CURVE); outside the joined span it is the flow itself.
.baseflow_line <- function(flow, starts, ends) {
  base <- flow
  knots <- as.vector(rbind(starts, ends))
  for (i in seq_len(max(0L, length(knots) - 1L))) {
    a <- knots[i]
    b <- knots[i + 1L]
    if (b - a > 1L && is.finite(flow[a]) && is.finite(flow[b])) {
      base[(a + 1L):(b - 1L)] <- flow[a] + (flow[b] - flow[a]) * seq_len(b - a - 1L) / (b - a)
    }
  }
  pmin(base, flow)
}

# One row per event with its windows, totals and peak.
.event_table <- function(rows, rain, flow, time, dt, area_km2, response, rain_min) {
  out <- data.frame(event = seq_len(nrow(rows)), rows, row.names = NULL)
  if (!is.null(time)) {
    for (w in c("rain_start", "rain_end", "flow_start", "flow_end")) {
      out[[paste0(w, "_time")]] <- time[out[[w]]]
    }
  }
  # Totals from the C core (rf_event_summary), or from the R reference.
  totals <- if (.engine_wanted()) {
    t <- event_summary_engine(as.double(rain), as.double(flow), dt, area_km2 %||% 0,
                              as.double(rows))
    list(summary = matrix(t$summary, ncol = 6), baseflow = t$baseflow)
  } else {
    .event_totals_r(rows, rain, flow, dt, area_km2)
  }
  sm <- totals$summary
  wet <- .rain_wetness(rows, rain, dt, rain_min)
  out$rain_wet_h <- wet$wet_h
  out$rain_gap_h <- wet$gap_h
  out$rain_mm <- sm[, 1]
  out$peak_row <- as.integer(sm[, 2] + 1)
  out$peak_flow <- sm[, 3]
  if (!is.null(area_km2)) {
    out$flow_mm <- sm[, 4]
    out$quickflow_mm <- sm[, 5]
    out$runoff_ratio <- sm[, 6]
    # With no flow at an end of the window there is no baseflow line, so no quick flow either.
    adrift <- !is.finite(flow[out$flow_start]) | !is.finite(flow[out$flow_end])
    out[adrift, c("quickflow_mm", "runoff_ratio")] <- NA_real_
  }
  attr(out, "response") <- response
  attr(out, "rain_min") <- rain_min
  attr(out, "dt") <- dt
  attr(out, "baseflow") <- totals$baseflow
  as_events(out)
}

# How much of each rain window is rain. `wet_h` is the hours of steps above `rain_min`, and
# `gap_h` the longest run of steps at or below it inside the window. A merged flood's window runs
# from its first burst to its last, so a long gap between bursts, or a window of mostly trickle,
# shows up here and nowhere else in the table.
.rain_wetness <- function(rows, rain, dt, rain_min) {
  wet <- .zero_missing(rain) / dt > rain_min
  res <- vapply(seq_len(nrow(rows)), function(e) {
    w <- wet[rows[e, "rain_start"]:rows[e, "rain_end"]]
    dry <- rle(!w)
    c(sum(w) * dt, if (any(dry$values)) max(dry$lengths[dry$values]) * dt else 0)
  }, numeric(2))
  list(wet_h = res[1L, ], gap_h = res[2L, ])
}

# The R reference for rf_event_summary(): per event, rain depth, the peak's 0-based row, the
# peak, and the flow and quick-flow volumes (mm) and runoff ratio (NA without an area); and
# the baseflow line.
.event_totals_r <- function(rows, rain, flow, dt, area_km2) {
  span <- function(a, b) Map(seq.int, a, b)
  rain_spans <- span(rows[, "rain_start"], rows[, "rain_end"])
  flow_spans <- span(rows[, "flow_start"], rows[, "flow_end"])
  baseflow <- .baseflow_line(flow, rows[, "flow_start"], rows[, "flow_end"])
  to_mm <- if (is.null(area_km2)) NA_real_ else 3.6 * dt / area_km2
  summary <- vapply(seq_len(nrow(rows)), function(e) {
    i <- flow_spans[[e]]
    rain_mm <- sum(.zero_missing(rain[rain_spans[[e]]]))
    peak <- if (any(is.finite(flow[i]))) i[which.max(flow[i])] else NA
    quick <- sum(flow[i] - baseflow[i], na.rm = TRUE) * to_mm
    peak_flow <- if (is.na(peak)) NA_real_ else flow[peak]
    c(rain_mm, peak - 1, peak_flow, sum(flow[i], na.rm = TRUE) * to_mm, quick, quick / rain_mm)
  }, numeric(6))
  list(summary = matrix(summary, ncol = 6, byrow = TRUE), baseflow = baseflow)
}

# The compiled core, unless options(reach.forcing.engine = "r") asks for the R reference.
.engine_wanted <- function() !identical(getOption("reach.forcing.engine", "auto"), "r")

#' Mark a data frame as a table of events
#'
#' [find_events()] and [screen_events()] return marked tables, which `plot()` and `autoplot()` draw.
#' Rebuilding one, or reading it back from a file, can lose the mark. This puts it back.
#'
#' @param x A data frame with one row for each event.
#' @return `x`, with the class `pdm_events` added.
#' @examples
#' as_events(data.frame(rain_mm = c(12, 30), quickflow_mm = c(3, 14), runoff_ratio = c(0.25, 0.47)))
#' @seealso [plot.pdm_events()]
#' @export
as_events <- function(x) {
  .check(is.data.frame(x), "x must be a data frame of events")
  class(x) <- unique(c("pdm_events", setdiff(class(x), "pdm_events")))
  x
}

# Runs of wet steps joined into bursts: a dry gap of `max_gap` steps or fewer between wet steps
# keeps them in one burst. Returns the first and last position of each burst in `is_wet`; a
# window with no wet step is one burst over the whole window, so something is still drawn.
.rain_bursts <- function(is_wet, max_gap) {
  idx <- which(is_wet)
  if (!length(idx)) return(data.frame(from = 1L, to = length(is_wet)))
  new <- c(TRUE, diff(idx) - 1L > max_gap)
  g <- cumsum(new)
  data.frame(from = tapply(idx, g, min), to = tapply(idx, g, max))
}
