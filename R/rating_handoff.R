# ============================================================ #
# Tool:         rating_handoff
# Description:  What the rating review found, as the later steps read it: its hand-off file, and the
#               flow record's check boiled down to a few numbers
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       2_rating/handoff.yml; reach.rate::check_flow_record() output
# Outputs:      Lists
# Dependencies: data.table, reach.utils, stats, yaml
# ============================================================ #

#' Read the rating review's hand-off
#'
#' Reads the `handoff.yml` that `reach.hydro::review_rating()` writes in a catchment's `2_rating`
#' folder. [compare_rain()] uses it where the water balance fails, and the calibration takes its
#' flow, its mask and its rating band from it.
#'
#' @param folder The rating review's folder, holding `handoff.yml`.
#' @param time `NULL`, or the times to put the candidate rating's flow and the stage on.
#' @param step_hours The step of `time`, hours. A step longer than the review's takes the mean of
#'   the values within it, or `NA` when one is missing.
#' @return `NULL` when the folder holds no hand-off. Otherwise a list: `handoff` (the file as it
#'   is), `file`, `record` (a [record_summary()]), `limbs` (the gaugings against each limb of the
#'   rating), `band` and `band_share` (the candidate rating's band), `candidate_flow` and `stage`
#'   (on `time`), `mask`, `rating_band`, `rating_band_source` and `follow_up`.
#' @examples
#' folder <- file.path(tempdir(), "2_rating")
#' dir.create(folder, showWarnings = FALSE)
#' yaml::write_yaml(list(step_hours = 0.25, record = list(off_curve_share = 0.04)),
#'                  file.path(folder, "handoff.yml"))
#' read_rating_handoff(folder)$record$off_curve_share  # 0.04
#' @seealso [record_summary()], [rating_follow_up()]
#' @export
read_rating_handoff <- function(folder, time = NULL, step_hours = NULL) {
  file <- file.path(folder, "handoff.yml")
  if (!file.exists(file)) return(NULL)
  h <- yaml::read_yaml(file)
  record <- NULL
  if (!is.null(h$record)) {
    r <- unclass(record_summary(NULL))
    for (k in names(r)) {
      v <- h$record[[k]]
      if (is.null(v) || !length(v)) next
      r[[k]] <- switch(k,
                       revisions = as.POSIXct(unlist(v), tz = "UTC", format = "%Y-%m-%d %H:%M"),
                       revision_kinds = , dry_rise_months = , winter_rise_months =
                         as.character(unlist(v)),
                       bankfull_peaks = , unknown_periods = as.integer(v),
                       as.numeric(v))
    }
    record <- structure(r, class = "pdm_record_summary")
  }
  limbs <- if (length(h$gaugings_vs_rating)) {
    do.call(rbind, lapply(h$gaugings_vs_rating, function(r) {
      as.data.frame(lapply(r, function(v) if (is.null(v)) NA else v), stringsAsFactors = FALSE)
    }))
  }
  band <- NULL
  band_file <- h$candidate$band_file
  if (!is.null(band_file) && file.exists(file.path(folder, band_file)) && !is.null(h$gauged)) {
    b <- as.data.frame(data.table::fread(file.path(folder, band_file)))
    if (!is.null(b$in_force_cms)) {
      within <- b$stage_m >= h$gauged$lowest_stage_m & b$stage_m <= h$gauged$highest_stage_m
      band <- data.frame(stage_m = b$stage_m, weight = b$steps * b$in_force_cms,
                         in_force_cms = b$in_force_cms, lower_cms = b$lower_cms,
                         upper_cms = b$upper_cms)[within, ]
    }
  }
  on_time <- function(path) {
    if (is.null(time) || is.null(path) || !file.exists(path)) return(NULL)
    x <- read_hydro_series(path)
    if (is.null(step_hours) || isTRUE(all.equal(step_hours, h$step_hours))) {
      return(x$value[match(as.numeric(time), as.numeric(x$time))])
    }
    bucket <- floor(as.numeric(x$time) / (step_hours * 3600))
    per_step <- round(step_hours / h$step_hours)
    means <- tapply(x$value, bucket, function(v) {
      if (length(v) == per_step && !anyNA(v)) mean(v) else NA_real_
    })
    at <- match(floor(as.numeric(time) / (step_hours * 3600)), as.numeric(names(means)))
    as.numeric(means[at])
  }
  list(handoff = h,
       file = file,
       record = record,
       limbs = limbs,
       band = band,
       band_share = if (length(h$candidate$band_share)) as.numeric(unlist(h$candidate$band_share)),
       candidate_flow = on_time(if (!is.null(h$candidate$flow_file)) {
         file.path(folder, h$candidate$flow_file)
       }),
       stage = on_time(h$stage),
       mask = if (length(h$mask)) {
         data.frame(from = vapply(h$mask, function(m) as.character(m$from), ""),
                    to = vapply(h$mask, function(m) as.character(m$to), ""),
                    reason = vapply(h$mask, function(m) as.character(m$reason), ""))
       },
       rating_band = if (length(h$rating_band$q)) {
         data.frame(q = as.numeric(unlist(h$rating_band$q)),
                    lower = as.numeric(unlist(h$rating_band$lower)),
                    upper = as.numeric(unlist(h$rating_band$upper)))
       },
       rating_band_source = h$rating_band$source,
       follow_up = h$follow_up)
}

#' A flow record's check in a few numbers
#'
#' Boils the output of `reach.rate::check_flow_record()` down to what [balance_diagnosis()] and
#' [rating_follow_up()] need: the times of revisions, the share of the flow off the rating's
#' curve or above its top, the peaks above bankfull, the months the flow rose without rain, and
#' the periods no known rating fits.
#'
#' @param rc The output of `reach.rate::check_flow_record()`; `NULL`, for a record not checked;
#'   or a summary already made, which comes back as it is.
#' @return A list of class `pdm_record_summary`, its values missing or empty where `rc` does not
#'   say.
#' @examples
#' record_summary(NULL)$off_curve_share  # NA: not checked
#' @seealso [read_rating_handoff()], [balance_diagnosis()], [rating_follow_up()]
#' @export
record_summary <- function(rc) {
  out <- list(revisions = as.POSIXct(character(0), tz = "UTC"), revision_kinds = character(0),
              off_curve_share = NA_real_, above_top_share = NA_real_,
              bankfull_peaks = NA_integer_, share_raised = NA_real_, share_lowered = NA_real_,
              dry_rise_months = character(0), winter_rise_months = character(0),
              stage_uncertainty_m = NA_real_,
              top_flow = NA_real_, unknown_periods = NA_integer_)
  # A summary already made (by the rating module, read back from 2_rating/handoff.yml) is
  # taken as it is.
  if (inherits(rc, "pdm_record_summary")) return(rc)
  if (is.null(rc)) return(structure(out, class = "pdm_record_summary"))
  .check(is.list(rc) && !is.null(rc$revisions) && !is.null(rc$periods),
         "record_check must be the output of reach.rate::check_flow_record()")
  out$revisions <- rc$revisions$time
  out$revision_kinds <- rc$revisions$kind
  vol <- sum(rc$steps$discharge_cms[rc$steps$period %in% rc$periods$period[rc$periods$assessed]],
             na.rm = TRUE)
  step_s <- rc$settings$step_seconds
  if (!is.null(step_s) && vol > 0) {
    out$off_curve_share <- sum(rc$off_curve$volume_m3) / (vol * step_s)
  }
  shares <- attr(rc$above, "shares")
  if (!is.null(shares) && !is.na(shares[["top"]])) out$above_top_share <- shares[["top"]]
  if (!is.null(rc$settings$bankfull_stage_m)) {
    out$bankfull_peaks <- sum(rc$above$limit == "bankfull")
  }
  if (!is.null(rc$stage_error)) {
    whole <- rc$stage_error[rc$stage_error$year == "all" & rc$stage_error$band == "all", ]
    out$share_raised <- whole$share_raised
    out$share_lowered <- whole$share_lowered
    out$stage_uncertainty_m <- rc$settings$stage_uncertainty_m
  }
  # The flow at the top stage, from the latest curve read back.
  top <- rc$settings$top_stage_m
  if (!is.null(top) && length(rc$curves)) {
    curve <- rc$curves[[length(rc$curves)]]
    if (nrow(curve) >= 2 && top >= min(curve$stage_m) && top <= max(curve$stage_m)) {
      out$top_flow <- stats::approx(curve$stage_m, curve$discharge_cms, xout = top)$y
    }
  }
  if (!is.null(rc$dry_rises)) {
    # Weed grows in summer. In winter, flow on a permeable catchment can go on rising for days
    # after rain as the groundwater answers it, so a winter rise is not counted against the
    # rating.
    limit <- rc$settings$dry_rise_m_per_day
    rising <- rc$dry_rises$month[rc$dry_rises$stage_change_m_per_day > limit]
    summer <- as.integer(substr(rising, 6, 7)) %in% 5:9
    out$dry_rise_months <- rising[summer]
    out$winter_rise_months <- rising[!summer]
  }
  out$unknown_periods <- .unknown_periods(rc)
  structure(out, class = "pdm_record_summary")
}
