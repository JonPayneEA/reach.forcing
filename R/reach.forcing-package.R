# ============================================================
# Tool:         reach.forcing-package
# Description:  Loads the compiled core, and names what comes from other packages
# Flode Module: reach.forcing
# Author:       reach.forcing contributors
# Created:      2026-12-26
# Tier:         1
# Inputs:       none
# Outputs:      none
# Dependencies: data.table, reach.utils
# ============================================================

#' @useDynLib reach.forcing, .registration = TRUE
#' @importFrom data.table data.table
#' @importFrom reach.utils align_series
#' @importFrom reach.utils catchment_status convert_units fill_gaps in_summary module_catchment
#' @importFrom reach.utils module_file module_finish module_record read_flat_yaml
#' @importFrom reach.utils rating_follow_up read_hydro_series read_plot_notes
#' @importFrom reach.utils read_rating_handoff record_summary report_alert report_heading
#' @importFrom reach.utils report_image report_list report_table report_text with_seed
NULL
