# Constructed rain and flow for the event tests.

# Rain passed through a kernel: kernel[j] is the share of rain arriving j - 1 steps later.
respond <- function(rain, kernel) {
  pad <- length(kernel) - 1L
  as.numeric(stats::filter(c(rep(0, pad), rain), kernel, sides = 1))[-seq_len(pad)]
}
triangle <- function(k) {
  w <- c(seq(0, 1, length.out = k + 1), seq(1, 0, length.out = k + 1)[-1])
  w / sum(w)
}
random_rain <- function(n, seed) {
  set.seed(seed)
  ifelse(stats::runif(n) < 0.03, stats::rexp(n, 0.3), 0)
}

# A made-up catchment, in place of reach.hydro's: rain through a unit hydrograph over a steady
# baseflow, 20 km2, hourly.
river <- function(n, seed = 1) {
  rain <- random_rain(n, seed)
  shape <- stats::dgamma(0:47, 3, 0.4)
  list(rain = rain, flow = 0.5 + respond(rain, 0.4 * shape / sum(shape)) * 20 / 3.6)
}
