# ============================================================ #
# Tool:         annual_rain
# Description:  Each gauge's rain in each water year, and its average annual rain with the
#               standard error
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-29
# Tier:         1
# Inputs:       Rain, mm per step, one column a gauge; the time each step starts
# Outputs:      Data frames: a row for each gauge and year, and a row for each gauge
# Dependencies: reach.utils
# ============================================================ #

#' Annual rain at each gauge
#'
#' `annual_rain()` adds up each gauge's rain by water year. `average_annual_rain()` takes the
#' average of the years that are complete enough, with its standard error.
#'
#' A water year starts at 09:00 GMT on 1 October and is named by the year it starts in, so 2023 is
#' 2023/24. Its coverage is the share of its steps with a reading. Steps with no row count as
#' missing, and so do the parts of the first and last years that the record does not reach.
#'
#' With `rescale = TRUE`, a year's total is divided by its coverage. That takes the missing rain to
#' have fallen at the year's average rate, which is fair for a short gap and poor for a wet month.
#' A year below `min_coverage` is left out of the average, and its total is what was caught, not
#' rescaled.
#'
#' The standard error is the standard deviation of the annual totals over the square root of how
#' many there are. It says how far the average could be out because a short record caught wet or dry
#' years. It says nothing about a gauge that reads low.
#'
#' @param rain Rain, mm per step: a vector for one gauge, or a matrix or data frame with a named
#'   column for each. A reading below zero is taken as missing, and counted in a message.
#' @param time When each step starts: POSIXct in UTC, or dates for daily rain. The times must rise.
#' @param min_coverage The least share of a year's steps with a reading for the year to count, from
#'   above 0 to 1.
#' @param rescale `TRUE` to divide each total by its coverage.
#' @return `annual_rain()` gives a data frame with a row for each gauge and water year: `gauge`,
#'   `water_year`, `rain_mm` (rescaled if asked and complete), `coverage` and `complete` (whether
#'   it reaches `min_coverage`). `rain_mm` is missing for a year with no readings.
#'
#'   `average_annual_rain()` gives a row for each gauge: `gauge`, `average_mm`,
#'   `standard_error_mm` (missing with fewer than two years), `years` (how many count), and
#'   `first_year` and `last_year` of those.
#' @seealso [longterm_ratios()], which compares annual rain with SAAR.
#' @examples
#' day <- seq(as.Date("2020-10-01"), as.Date("2023-09-30"), by = "day")
#' rain <- cbind(Hill = rep(3, length(day)), Valley = rep(2, length(day)))
#' annual_rain(rain, day)
#' average_annual_rain(rain, day)
#'
#' # One gauge's totals, named as longterm_ratios() takes them
#' hill <- subset(annual_rain(rain, day), gauge == "Hill" & complete)
#' setNames(hill$rain_mm, hill$water_year)
#' @export
annual_rain <- function(rain, time, min_coverage = 0.9, rescale = TRUE) {
  .check(.scalar(min_coverage, 0, 1, strict = TRUE), "min_coverage must be above 0 and at most 1")
  .check(isTRUE(rescale) || isFALSE(rescale), "rescale must be TRUE or FALSE")
  if (is.data.frame(rain)) {
    .check(all(vapply(rain, is.numeric, logical(1))), "every column of rain must be numbers")
    rain <- as.matrix(rain)
  }
  .check(is.numeric(rain), "rain must be numbers, mm per step")
  if (is.null(dim(rain))) rain <- matrix(rain, dimnames = list(NULL, "gauge"))
  .check(ncol(rain) > 0L && !is.null(colnames(rain)) && all(nzchar(colnames(rain))) &&
           !anyDuplicated(colnames(rain)),
         "name each column of rain by its gauge, each name once")
  .check(inherits(time, c("POSIXct", "Date")), "time must be POSIXct or dates")
  .check(length(time) == nrow(rain), "rain and time must be the same length")
  .check(length(time) > 1L && !anyNA(time) && all(diff(as.numeric(time)) > 0),
         "time must rise, with none missing and none repeated")
  below <- which(rain < 0)
  if (length(below)) {
    message(length(below), " readings of rain below zero are taken as missing.")
    rain[below] <- NA
  }
  secs <- as.numeric(as.POSIXct(time))
  step <- stats::median(diff(secs))
  year <- reach.utils::record_water_year(time)
  years <- seq(min(year, na.rm = TRUE), max(year, na.rm = TRUE))
  starts <- as.numeric(reach.utils::water_year_seq(years[1], years[length(years)] + 1L))
  steps <- diff(starts) / step
  at <- factor(year, levels = years)
  read <- rowsum(1L * !is.na(rain[!is.na(at), , drop = FALSE]), at[!is.na(at)])
  total <- rowsum(ifelse(is.na(rain), 0, rain)[!is.na(at), , drop = FALSE], at[!is.na(at)])
  # A year inside the record can have no rows at all.
  place <- match(as.character(years), rownames(read))
  read <- read[place, , drop = FALSE]
  read[is.na(read)] <- 0
  # A record whose step shortens part way has more readings than steps in some years.
  coverage <- pmin(read / steps, 1)
  total <- total[place, , drop = FALSE]
  total[read == 0] <- NA
  complete <- coverage >= min_coverage - 1e-9
  if (rescale) total <- ifelse(complete, total / coverage, total)
  data.frame(gauge = rep(colnames(rain), each = length(years)),
             water_year = rep(years, ncol(rain)), rain_mm = as.vector(total),
             coverage = as.vector(coverage),
             complete = as.vector(complete))
}

#' @rdname annual_rain
#' @export
average_annual_rain <- function(rain, time, min_coverage = 0.9, rescale = TRUE) {
  annual <- annual_rain(rain, time, min_coverage, rescale)
  rows <- lapply(unique(annual$gauge), function(g) {
    use <- annual[annual$gauge == g & annual$complete, ]
    n <- nrow(use)
    some <- n > 0L
    data.frame(gauge = g, average_mm = if (some) mean(use$rain_mm) else NA_real_,
               standard_error_mm = if (n > 1L) stats::sd(use$rain_mm) / sqrt(n) else NA_real_,
               years = n, first_year = if (some) min(use$water_year) else NA_integer_,
               last_year = if (some) max(use$water_year) else NA_integer_)
  })
  do.call(rbind, rows)
}
