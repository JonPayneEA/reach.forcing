# Extracted from test-event-screen.R:16

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "reach.forcing", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
screen_data <- function(base = 0, n = 24 * 150) {
  d <- river(n, 21)
  flow <- d$flow + base
  list(flow = flow, events = find_events(d$rain, flow, dt = 1, area_km2 = 20))
}

# test -------------------------------------------------------------------------
low <- screen_data()
high <- screen_data(base = 20)
a <- screen_events(low$events, low$flow, min_rise = 0.2)
b <- screen_events(high$events, high$flow, min_rise = 0.2)
expect_true(all(c("rise_ratio", "flags", "use") %in% names(b)))
expect_gt(mean(grepl("small_rise", b$flags)), mean(grepl("small_rise", a$flags)))
