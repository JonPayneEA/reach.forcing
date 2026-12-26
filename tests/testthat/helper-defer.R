# Runs f() when env exits, like withr::defer, without the dependency.
defer_to <- function(f, env) {
  do.call(base::on.exit, list(as.call(list(f)), add = TRUE), envir = env)
}
