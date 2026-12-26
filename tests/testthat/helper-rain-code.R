# The rain comparison's code as text: the script, and each stage of compare_rain() deparsed,
# for tests that check what the comparison writes or calls. The stages are read from the
# package, installed or loaded, so the check does not depend on the source being kept.
rain_code <- function() {
  ns <- asNamespace("reach.forcing")
  # Each stage is a runner over its steps (.rain_<stage>_<step>), so the steps are read too.
  stages <- grep("^\\.rain_stage_(data|checks|decide|report|settings_used)$|^\\.rain_(data|checks|decide|report)_[a-z_]+$",
                 ls(ns, all.names = TRUE), value = TRUE)
  stages <- stages[vapply(stages, function(s) is.function(get(s, envir = ns)), TRUE)]
  c(readLines(system.file("scripts", "compare_rain.R", package = "reach.forcing")),
    unlist(lapply(stages, function(s) {
      deparse(without_counters(body(get(s, envir = ns))), width.cutoff = 500L)
    })))
}

# Code without the counters covr puts in to measure coverage: it turns `x` into
# `if (TRUE) { <a call into covr>; x }`, which splits the lines the tests look for.
without_counters <- function(x) {
  if (!is.call(x)) return(x)
  counted <- identical(x[[1]], quote(`if`)) && isTRUE(x[[2]]) && is.call(x[[3]]) &&
    length(x[[3]]) == 3 && "covr" %in% all.names(x[[3]][[2]])
  if (counted) return(without_counters(x[[3]][[3]]))
  for (i in seq_along(x)) if (is.call(x[[i]])) x[[i]] <- without_counters(x[[i]])
  x
}

# The HOW TO READ notes of the rain comparison's plots.
rain_notes_file <- function() {
  system.file("notes", "rain_comparison_plots.R", package = "reach.forcing")
}
