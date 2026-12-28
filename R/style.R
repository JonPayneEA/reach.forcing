# ============================================================
# Tool:         style.R
# Description:  The colours and line types of this package's charts, by what they mean
# Flode Module: reach.forcing
# Author:       Jonathan Payne
# Created:      2026-12-27
# Tier:         1 (Experimental)
# Inputs:       The name of a colour; the names of the rain series in a comparison
# Outputs:      Colours, line types, and labels drawn at the ends of lines
# Dependencies: reach.viz
# ============================================================

# reach.viz holds every colour. A test checks that no other file here does.

.colour <- function(which) unname(reach.viz::flood_colours(which))

.tint <- function(which, alpha) grDevices::adjustcolor(.colour(which), alpha)

# What needs attention: a gauge that harms, a year out of line.
.flagged <- function() .colour("alternative")

# One colour and line type for each rain series, the same in every plot. The catchment averages
# are solid and the single gauges dashed. Past six of either the colours start again with a
# second line type; past twelve, series share a style and only their labels tell them apart.
.series_style <- function(names, average = rep(TRUE, length(names))) {
  place <- stats::ave(seq_along(names), average, FUN = seq_along) - 1L
  group <- unname(reach.viz::flood_palette())
  second <- (place %/% 6L) %% 2L
  data.frame(name = names, colour = group[place %% 6L + 1L],
             lty = ifelse(average, c(1L, 4L)[second + 1L], c(2L, 3L)[second + 1L]))
}

# A map's margins: grid references are long, so the axis titles stand further out.
.map_par <- function() {
  reach.viz::flood_par(mar = c(4.6, 6, 4.4, 1))
  graphics::par(mgp = c(3.6, 0.6, 0))
}

# Names lines at their right-hand ends, in the right margin, nudged apart so none overlap. Each
# name follows a short stroke of its line. `y` is each line's last value, and `gap` the least
# distance between labels as a share of the plot's height.
.label_ends <- function(y, labels, col, lty = 1, gap = 0.05, cex = 0.75) {
  keep <- is.finite(y)
  if (!any(keep)) return(invisible())
  col <- rep_len(col, length(y))[keep]
  lty <- rep_len(lty, length(y))[keep]
  labels <- labels[keep]
  y <- y[keep]
  usr <- graphics::par("usr")
  o <- order(y)
  placed <- .spread(y[o], gap * (usr[4] - usr[3]), usr[3], usr[4])
  stroke <- usr[2] + graphics::strwidth("m", cex = cex) * c(0.4, 2.4)
  graphics::segments(stroke[1], placed, stroke[2], placed, col = col[o], lty = lty[o], lwd = 2,
                     xpd = NA)
  graphics::text(stroke[2], placed, labels[o], col = .colour("ink"), pos = 4, offset = 0.3,
                 cex = cex, xpd = NA)
}

# Moves sorted positions apart until each is `step` from the next, keeping them between `low`
# and `high` where they fit. Each run of crowded labels stays centred on its lines.
.spread <- function(y, step, low = -Inf, high = Inf) {
  size <- rep(1L, length(y))
  centre <- pmin(pmax(y, low), high)
  repeat {
    reach <- step * (size - 1) / 2
    centre <- pmax(pmin(centre, high - reach), pmin(low + reach, high - reach))
    n <- length(centre)
    if (n < 2L) break
    crowded <- which(diff(centre) < step * (size[-n] + size[-1L]) / 2 - 1e-9)
    if (!length(crowded)) break
    i <- crowded[1L]
    centre[i] <- (centre[i] * size[i] + centre[i + 1L] * size[i + 1L]) / (size[i] + size[i + 1L])
    size[i] <- size[i] + size[i + 1L]
    centre <- centre[-(i + 1L)]
    size <- size[-(i + 1L)]
  }
  unlist(Map(function(m, k) m + step * (seq_len(k) - (k + 1) / 2), centre, size))
}

# Sets the page out for up to six events, two across: a strip for the legend along the top, then
# for each event an upper and a lower panel. `heights` are those of the two panels. Draws the
# legend with key(); each event is then two plots.
.event_page <- function(n, heights, key) {
  rows <- ceiling(n / 2)
  page <- matrix(0L, 1L + 2L * rows, 2L)
  page[1L, ] <- 1L
  for (k in seq_len(n)) {
    page[2L * ((k + 1L) %/% 2L) + 0:1, 2L - k %% 2L] <- 2L * k + 0:1
  }
  graphics::layout(page, heights = c(0.17 * sum(heights), rep(heights, rows)))
  reach.viz::flood_par(mar = c(0, 4.4, 3.2, 1), cex = 0.8)
  graphics::plot.new()
  key()
}

#' The colour of each reason an event is set aside
#'
#' [screen_events()] sets events aside for the reasons in its `flags` column. Each reason has one
#' colour, the same in every figure and report.
#'
#' @return A named character vector of hex colours, one for each reason: `flagged_peak`,
#'   `flagged_rise`, `flagged_rain`, `missing_rain`, `gaps`, `quickflow_above_rain` and
#'   `small_rise`.
#' @examples
#' event_flag_colours()
#' @seealso [screen_events()], [plot.pdm_events()]
#' @export
event_flag_colours <- function() {
  group <- reach.viz::flood_palette()
  c(flagged_peak = group[["vermillion"]], flagged_rise = group[["orange"]],
    flagged_rain = group[["sky"]], missing_rain = group[["blue"]], gaps = .colour("reference"),
    quickflow_above_rain = group[["purple"]], small_rise = group[["green"]])
}

.set_aside_colour <- function(reason) unname(event_flag_colours()[reason])

# One series of a chart, and the two ways to draw a chart's description.
.layer <- function(...) reach.viz::flood_layer(...)

.draw_base <- function(spec) reach.viz::flood_draw(spec)

.draw_gg <- function(spec) reach.viz::flood_ggplot(spec)
