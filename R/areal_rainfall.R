# ============================================================ #
# Tool:         areal_rainfall
# Description:  Catchment average rain from gauges and their weights, the weights of the gauges
#               missing at a step shared among the rest
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-27
# Tier:         1
# Inputs:       The gauges' rain, one column a gauge; their weights, and any factors
# Outputs:      The catchment's rain at each step
# Dependencies: none
# ============================================================ #

#' Catchment average rain from gauge weights
#'
#' The weighted average of the gauges at each step. When a gauge is missing, its weight is
#' shared among the gauges that report, in proportion to their own. A step where no weighted
#' gauge reports is missing, not dry.
#'
#' Weights come from `reach.basin::thiessen_weights()`, or any other named vector will do.
#' [compare_rain()] averages its gauges the same way. [operational_rain()] adds the radar
#' fallback and the temperature threshold of the operational system.
#'
#' @param gauge_rain The gauges' rain: a data frame, data.table or matrix with one named column
#'   per gauge and one row per step. Columns with no weight, such as the time, are ignored.
#' @param weights Numeric vector of weights, named by column, 0 or more. They are scaled to sum
#'   to 1. By default every column counts equally.
#' @param na.rm If `FALSE`, a step where any weighted gauge is missing is missing.
#' @param factors Numeric vector named by gauge: what each gauge's rain is multiplied by before
#'   it is averaged. By default those the weights carry, if any, as
#'   `reach.basin::saar_adjusted_weights()` gives; otherwise none. Every gauge with a weight
#'   needs one.
#' @return A numeric vector of catchment rain, one value per step, in the units of `gauge_rain`.
#' @examples
#' rain <- data.frame(A = c(1, NA, NA), B = c(3, 2, NA))
#' areal_rainfall(rain, c(A = 0.25, B = 0.75))   # 2.5, 2, NA
#' # A's area is a fifth wetter than A: 0.25 x 1.2 + 0.75 x 3 = 2.55, then B alone.
#' areal_rainfall(rain, c(A = 0.25, B = 0.75), factors = c(A = 1.2, B = 1))
#' @export
areal_rainfall <- function(gauge_rain, weights = NULL, na.rm = TRUE,
                           factors = attr(weights, "factors")) {
  force(factors)  # before `weights` is made a plain vector
  .check((is.data.frame(gauge_rain) || is.matrix(gauge_rain)) && !is.null(colnames(gauge_rain)),
         "gauge_rain must be a data frame or a matrix with one named column per gauge")
  gauge_rain <- as.data.frame(gauge_rain)
  if (is.null(weights)) {
    weights <- stats::setNames(rep(1, ncol(gauge_rain)), names(gauge_rain))
  }
  .check(is.numeric(weights) && !is.null(names(weights)) && !anyDuplicated(names(weights)) &&
           all(is.finite(weights)) && all(weights >= 0) && sum(weights) > 0,
         "weights must be numbers of 0 or more, at least one above 0, each named by its gauge")
  weights <- stats::setNames(as.numeric(weights), names(weights))
  unknown <- setdiff(names(weights), names(gauge_rain))
  .check(length(unknown) == 0L,
         paste("gauge_rain has no column for:", paste(unknown, collapse = ", ")))
  gauge_rain <- gauge_rain[names(weights)]
  .check(all(vapply(gauge_rain, function(v) is.numeric(v) || all(is.na(v)), logical(1))),
         "every gauge's column must be numbers")
  G <- vapply(gauge_rain, as.numeric, numeric(nrow(gauge_rain)))
  G <- matrix(G, ncol = length(weights), dimnames = list(NULL, names(weights)))
  G <- .apply_gauge_factors(G, factors, weights)
  out <- .rain_weighted_average(G, weights)
  if (!na.rm) out[rowSums(is.na(G[, weights > 0, drop = FALSE])) > 0] <- NA
  out
}

# The gauges' rain `G`, one named column a gauge, times each gauge's factor. `factors` may be
# NULL or empty, for none. Gauges with no weight do not need one.
.apply_gauge_factors <- function(G, factors, weights) {
  if (!length(factors)) return(G)
  .check(is.numeric(factors) && !is.null(names(factors)) && !anyDuplicated(names(factors)) &&
           all(is.finite(factors)) && all(factors > 0),
         "factors must be numbers above 0, each named by its gauge")
  used <- names(weights)[weights > 0]
  lost <- setdiff(used, names(factors))
  .check(length(lost) == 0L, paste("factors has no value for:", paste(lost, collapse = ", ")))
  G[, used] <- sweep(G[, used, drop = FALSE], 2, factors[used], `*`)
  G
}
