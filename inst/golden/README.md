# Golden files for finding events

Three records with their events, copied from `reach.hydro`, which generates them
(`inst/golden/generate_golden_events.R`) and keeps the part that checks its event scores.

| File | Contents |
|---|---|
| `events_cases.csv` | Each case's step, `rain_min`, longest response searched and area |
| `<case>_events_series.csv` | Rain, observed flow and a simulated flow |
| `<case>_events_expected.csv` | One row per event: positions (0-based), totals, and model scores (not used here) |
| `<case>_events_rho.csv` | The DMCA correlation curve |
| `<case>_events_baseflow.csv` | The baseflow line |

The windows are the published ones: `independent = FALSE`, `recession = NULL`, `foot = FALSE`,
`join_rain = FALSE`, `same_step = FALSE` and `fill_gap_h = 0`.
`tests/testthat/test-events.R` checks them from R, in C and in the R reference version.
`tools/events_example.py` checks the hourly case from Python.

Where a window starts or ends on missing flow, the files and the C core give a quick flow of 0.
`find_events()` gives it as missing, since there is no baseflow line there.
