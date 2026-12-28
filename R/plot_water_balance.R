# ============================================================
# Tool:         plot_water_balance
# Description:  Plots of a water balance: the Budyko limits, year by year, and a double-mass curve
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-28
# Tier:         1
# Inputs:       A pdm_water_balance from water_balance()
# Outputs:      Plots in the Flode chart style, in base R (plot) and ggplot2 (autoplot)
# Dependencies: reach.viz; ggplot2; stats
# ============================================================

#' Plot a water balance
#'
#' Draws what [water_balance()] finds:
#'
#' | `type` | Shows |
#' |---|---|
#' | `budyko` | each year's loss over rain against aridity, with both limits and Fu's curve |
#' | `years` | each year's runoff ratio and loss over potential evaporation, flagged years marked |
#' | `double_mass` | cumulative flow against cumulative rain, with a line through the ends |
#'
#' @param x,object A `pdm_water_balance` from [water_balance()].
#' @param type One of the plots above.
#' @param ... Not used.
#' @return `plot()`: `x`, invisibly. `autoplot()`: a ggplot.
#' @references Budyko, M. I. (1974). Climate and Life. Academic Press.
#'
#'   Fu, B. P. (1981). On the calculation of the evaporation from land surface. Scientia
#'   Atmospherica Sinica, 5, 23-31.
#' @examples
#' # Ten years of days: a wet and a dry half to each year.
#' day <- seq(as.Date("2010-10-01"), as.Date("2020-09-30"), by = "day")
#' season <- cos(2 * pi * (as.numeric(day) - 10) / 365.25)
#' set.seed(1)
#' forcing <- data.frame(time = day, rain = stats::rexp(length(day), 1 / 3) * (1 + 0.3 * season),
#'                       pet = 1.4 * (1 - 0.9 * season))
#' flow <- 0.55 * mean(forcing$rain) * (1 + 0.6 * season) * 20 / 86.4
#' wb <- water_balance(forcing, flow, area_km2 = 20)
#' plot(wb)
#' plot(wb, type = "years")
#' @export
plot.pdm_water_balance <- function(x, type = c("budyko", "years", "double_mass"), ...) {
  .draw_base(.balance_spec(x, match.arg(type)))
  invisible(x)
}

#' @rdname plot.pdm_water_balance
#' @exportS3Method ggplot2::autoplot
autoplot.pdm_water_balance <- function(object, type = c("budyko", "years", "double_mass"), ...) {
  .draw_gg(.balance_spec(object, match.arg(type)))
}

.balance_spec <- function(x, type) {
  switch(type, budyko = .spec_budyko(x), years = .spec_balance_years(x),
         double_mass = .spec_double_mass(x))
}

.spec_budyko <- function(x) {
  y <- x$years[x$years$flags != "incomplete", ]
  flagged <- nzchar(y$flags)
  top <- max(2, y$aridity * 1.1, na.rm = TRUE)
  a <- seq(0, top, length.out = 100)
  series <- rbind(
    .layer(c(0, 1, top), c(0, 1, 1), "Limits: water and energy", .colour("threshold"),
           lty = 2, lwd = 1.3),
    .layer(a, fu_curve(a), "Fu's curve, a typical catchment", .colour("reference"), lwd = 1.2),
    if (any(!flagged)) .layer(y$aridity[!flagged], 1 - y$runoff_ratio[!flagged], "Water years",
                              .colour("observed"), geom = "point", lwd = 2.6),
    if (any(flagged)) .layer(y$aridity[flagged], 1 - y$runoff_ratio[flagged], "Flagged years",
                             .flagged(), geom = "point", lwd = 3),
    .layer(x$record$aridity, 1 - x$record$runoff_ratio, "Whole record",
           .colour("simulated"), geom = "open", lwd = 3.4)
  )
  list(series = series, log = "", zero = FALSE, xlim = c(0, top),
       ylim = c(min(0, 1 - y$runoff_ratio, na.rm = TRUE), 1.1),
       xlab = "Potential evaporation / rain (aridity)", ylab = "Loss / rain (1 - runoff ratio)",
       title = "Water balance against the Budyko limits",
       subtitle = "Above the dashed lines is impossible; far from the curve is unusual")
}

.spec_balance_years <- function(x) {
  y <- x$years
  k <- seq_len(nrow(y))
  judged <- y$flags != "incomplete"
  flagged <- judged & nzchar(y$flags)
  pal <- reach.viz::flood_palette()[c("blue", "green")]
  series <- rbind(
    .layer(k, y$runoff_ratio, "Runoff ratio", pal[[1]], lwd = 1.6),
    .layer(k, y$loss_over_pet, "Loss / potential evaporation", pal[[2]], lwd = 1.6),
    .layer(k[judged], y$runoff_ratio[judged], ".ratio points", pal[[1]], geom = "point",
           lwd = 2.4),
    if (any(!judged)) .layer(k[!judged], y$runoff_ratio[!judged], "Incomplete year",
                             .colour("reference"), geom = "open", lwd = 2.6),
    if (any(flagged)) .layer(k[flagged], y$runoff_ratio[flagged], "Flagged year",
                             .flagged(), geom = "point", lwd = 3)
  )
  list(series = series, log = "", ylab = "Ratio",
       xlab = if (x$water_year_start == 1) "Year" else "Water year",
       hlines = data.frame(panel = 1L, y = 1, label = "limit", colour = .colour("threshold")),
       title = "The water balance year by year", xlim = c(0.6, nrow(y) + 0.4),
       xticks = list(at = k, labels = y$period),
       subtitle = sprintf("Median runoff ratio %.2f", stats::median(y$runoff_ratio[judged])))
}

.spec_double_mass <- function(x) {
  d <- x$double_mass
  keep <- unique(round(seq(1, nrow(d), length.out = min(nrow(d), 2000))))
  d <- d[keep, ]
  ends <- d[c(1, nrow(d)), ]
  series <- rbind(
    .layer(ends$rain_mm, ends$flow_mm, "Straight line through the ends",
           .colour("reference"), lty = 2, lwd = 1.2),
    .layer(d$rain_mm, d$flow_mm, "Cumulative flow", .colour("observed"), lwd = 1.6)
  )
  list(series = series, log = "", xlab = "Cumulative rain (mm)", ylab = "Cumulative flow (mm)",
       title = "Double-mass curve",
       subtitle = "Straight when rain and flow agree throughout; a kink marks a change in one")
}
