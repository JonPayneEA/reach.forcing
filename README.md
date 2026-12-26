# reach.forcing

**Model forcing from checked rain gauge, radar and gridded data.**

reach.forcing turns checked hydrometric and meteorological data into the series a
rainfall-runoff model is driven by, and says how far to trust them. It sits between the
packages that fetch and check data and the models that use it:

| Package | Job |
|---|---|
| `reach.io` | Fetches data (EA Hydrology API, WISKI, CEDA, Copernicus), keeps the Bronze store and checks every series: the rule book, its test cases, QC flags |
| **`reach.forcing`** | Weighting, catchment rain, source comparisons, event uncertainty, ensembles, exports |
| `reach.hydro`, pdmS7 | The models |

reach.forcing fetches nothing itself: every download goes through `reach.io`, which is optional
unless `compare_rain()` is asked to find its own gauges.

## What it does now

| Function | What it does |
|---|---|
| `operational_rain()` | Rebuilds catchment rain exactly as the operational system makes it: fixed Thiessen weights scaled up over the gauges that report, H19 at a standing weight of 0.01, and H19 alone below 4 °C |
| `gauge_weights()` | Thiessen weights of gauges over a catchment boundary; with `reporting`, the polygons redrawn over a subset (the challenger to scaling up) |
| `longterm_ratios()` | A gauge's long-term rain against SAAR moved to its own years with HadUK-Grid: the climate factor *c*, method ratio *m* and bias index *b* |
| `ratio_checks()` | A gauge month by month against HadUK-Grid, H19 or its neighbours: typical ratio with a bootstrap interval, spread, winter against summer, trend and change point |
| `daily_agreement()` | Daily agreement with neighbours and H19: hit and false-alarm rates, dry-while-wet and wet-while-dry days by month, bias by band of daily total |
| `timing_offset()` | The lag at which a gauge best matches its H19 pixel: clock and summer-time errors |
| `temperature_bands()` | Gauge against H19 by band of air temperature: the evidence for the cold-weather switch |
| `find_events()`, `response_time_dmca()` | Rainfall-runoff events and the catchment's response time, from the records alone (DMCA-ESR) |
| `screen_events()` | Sets aside events the record cannot support: small rises, gaps, quick flow above rain, flagged data |
| `water_balance()` | Each water year's rain, evaporation and flow against the Budyko limits, with a double-mass curve and the baseflow index |
| `flow_quality()` | Whether a flow record's quality flags sit where they matter |
| `merge_rainfall()`, `rainfall_field()` | Catchment average rain, or the field itself, from gauges alone or merged with radar: Thiessen, inverse distance, multiquadric, kriging or conditional merging |
| `rainfall_variogram()`, `rainfall_cross_validation()` | How gauges differ with distance, and how well each method predicts a gauge left out |
| `h19_radar()`, `h19_layouts()`, `h19_processed()` | Reads H19 radar files over an extent, after checking their layouts |
| `read_boundary()`, `distance_to_boundary()`, `catchment_mask()` | The catchment's outline, how far each gauge is from it, and the grid cells inside it |
| `read_lta_grid()`, `lta_at()` | Long-term average rain from a grid, over the catchment or at a gauge |
| `gauge_response()`, `gauge_influence()` | Which gauge the river's quick response follows, and what each gauge adds to an average |
| `clock_check()` | Whether a rain series' clock is out, in summer time or all year |
| `radar_by_season()`, `radar_season_factors()`, `test_season_factors()` | Radar against gauges through the year, monthly factors to correct it, and whether they hold in years left out |
| `pet_check()`, `oudin_pet()` | Evaporation against Oudin's estimate from air temperature |
| `compare_rain()` | Builds a catchment's rain several ways, checks each against the river's flow, ranks them and hands the best to calibration, with a report |
| `read_rain_settings()` | Reads and checks `rain.yml`, the comparison's settings |
| `balance_diagnosis()`, `fc_range()` | Where the water balance fails: whether the rain, the flow or the area is the likelier cause, and the range the rainfall factor may take |
| `rating_follow_up()` | Whether what was found calls for work on the rating |
| `event_uncertainty()` | Each event's rain uncertainty without a model (source spread, ensemble range, runoff ratio and its range, season and wetness envelope, timing) and its use in calibration: full weight, a lower weight, exclusion or review |

```r
library(reach.forcing)

rain <- cbind(A = c(1, 2, NA, NA), B = c(3, NA, 2, NA))
operational_rain(rain, weights = c(A = 0.6, B = 0.4), h19 = c(2, 2, 2, 5),
                 temperature = c(10, 10, 10, 2))
```

## What comes next

Catchment totals by source, the challenger
weightings, the rain error model and ensembles, and the export bundle for pdmS7. The design is
in the plan, [Rainfall inputs and uncertainty: an end-to-end plan](docs/plan/).

## Installation

```r
# install.packages("remotes")
remotes::install_github("JonPayneEA/reach.forcing")
```

The search for events is compiled C, so installing from source needs a compiler (Rtools on Windows).
`reach.hydro` draws the plots of events, the water balance and the flow's flags: load it, or `flode`,
to use `plot()` on them.

Some readers need an optional package: `ncdf4` for H19 and long-term average grids, `nanoparquet` or
`arrow` for processed H19, and `sf` for a boundary in a shapefile or GeoPackage.

## Licence

MIT. Code, tests and examples use open or synthetic data only; restricted sources (H19, FEH
SAAR, MOSES) are never committed.
