# ============================================================ #
# Tool:         rain_diagnosis
# Description:  A note on a stage spike, where the rain comparison's balance fails
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       The stage, m; the events
# Outputs:      One sentence, or NULL
# Dependencies: none
# ============================================================ #

# A note when the record's highest stage sits more than 0.3 m above the stage at the largest
# event's peak (the highest within four steps of it) and falls in no event: a spike to check
# before trusting flow said to come from above the rating's top. NULL otherwise.
.rain_stage_note <- function(stage, floods, time) {
  if (is.null(stage) || length(stage) != length(time) || !nrow(floods) ||
      !any(is.finite(stage))) {
    return(NULL)
  }
  top_row <- which.max(stage)
  biggest <- floods$peak_row[which.max(floods$peak_flow)]
  at_biggest <- suppressWarnings(
    max(stage[max(1, biggest - 4):min(length(stage), biggest + 4)], na.rm = TRUE))
  in_a_flood <- any(top_row >= floods$flow_start & top_row <= floods$flow_end)
  if (!is.finite(at_biggest) || stage[top_row] <= at_biggest + 0.3 || in_a_flood) return(NULL)
  sprintf(paste("The record's highest stage, %.2f m at %s, is %.2f m above the",
                "largest event's peak (%.2f m) and in no event found: check the",
                "stage record there for a spike before trusting the flow said",
                "to come from above the rating's top."),
          stage[top_row], format(time[top_row], "%Y-%m-%d %H:%M"),
          stage[top_row] - at_biggest, at_biggest)
}
