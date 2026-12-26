# ============================================================
# Tool:         utils
# Description:  Internal checks shared by the package's functions
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-11-16
# Tier:         1
# Inputs:       none
# Outputs:      none
# Dependencies: none
# ============================================================

# Stops with a plain message, without the call, when a condition fails.
.check <- function(ok, message) if (!isTRUE(ok)) stop(message, call. = FALSE)

# TRUE when x is one finite number within [lo, hi], or (lo, hi] when strict is TRUE.
# The workhorse of argument checking: a single call states the range a parameter may take.
# The range test comes last, so a non-number or a vector returns FALSE before it is compared.
.scalar <- function(x, lo = -Inf, hi = Inf, strict = FALSE) {
  is.numeric(x) && length(x) == 1L && is.finite(x) && (if (strict) {
    x > lo
  } else {
    x >= lo
  }) && x <= hi
}

# A whole number within [lo, hi].
.whole <- function(x, lo, hi) .scalar(x, lo, hi) && x == floor(x)

# A default for an argument left NULL.
`%||%` <- function(a, b) if (is.null(a)) b else a

# A year as a person reads it: "2023/24" for a water year, "2023" for a calendar year. `year` is
# the year it starts in, as reach.utils::water_year() gives.
.year_name <- function(year, start_month = 10) {
  if (start_month == 1) as.character(year) else reach.utils::water_year_label(year)
}
