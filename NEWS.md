# reach.forcing 0.14.3

* `compare_rain()` runs when a rain gauge has no position. It leaves out the averages that need one, says so, and
  averages the gauges equally. It stopped before if there was a catchment boundary.

# reach.forcing 0.14.2

* `compare_rain()` takes gauges with a space in their names. It turned "Hill Farm" into "Hill.Farm" part way
  through, and stopped.

# reach.forcing 0.14.1

* `flow_quality()` works on a flow capped for a tenth of the time, or a stream dry for nine tenths of it.
  It stopped with "'breaks' are not unique".

# reach.forcing 0.14.0

* `h19_radar()` converts mm an hour to mm a step whether or not it is given `layouts`, and stops on units
  it does not know. Without them it read mm an hour as mm a step, four times too much.
* `balance_diagnosis()` takes a gap under 1% of the year's rain as closing, and says how much it let go
  (`small_gap`). A flow half a millimetre over the range was an excess with the rain to blame.
* The advice on leaving a gauge out warns where a gauge's clock is out, as that can make sound gauges look
  harmful.
* `lta_at()` finds points in cells that are not square.

# reach.forcing 0.13.0

- `annual_rain()` adds up each gauge's rain by water year, and `average_annual_rain()` gives its average
  annual rain with the standard error. A gap is made up at the year's own rate, and a year with too
  many is left out.

# reach.forcing 0.12.0

## Results that change

- **The rain comparison reads the radar again when it should.** `compare_rain()` kept its radar
  extract after the catchment boundary changed or a gauge moved, and kept its merge of gauges and
  radar when a gauge's times changed but its total did not, as when a clock is corrected. Every
  value now counts, and so does the size of each radar file. The first run after this update reads
  the radar files again. Compare again any catchment whose boundary, gauges or clocks have changed.
- **A short gap in the flow no longer ends a flood early.** The published method counts missing flow
  as zero. `find_events()` now fills gaps of up to `fill_gap_h` hours, 3 by default, with a straight
  line. `fill_gap_h = 0` fills nothing. Missing flow between two peaks no longer splits one flood
  into two.
- **Events with missing rain are left out.** Missing rain counts as zero, so such an event had too
  little rain and too high a runoff ratio. `find_events()` gives the share missing from each window
  (`rain_missing`, `flow_missing`). `screen_events()` has a new flag, `missing_rain`, set by
  `max_missing_rain`. It leaves the event out by default, so check your event counts.
- An event whose flow window starts or ends in a gap has a missing quick flow, not 0, and is flagged
  `gaps`.
- **`clock_check()` no longer takes two hours for one.** On hourly data a gauge two hours late in
  summer was said to keep local time, with advice to move it an hour. It is now `unsteady`.
- **More than 53 gauges with gaps** no longer give missing catchment rain.
- **The rain comparison counts water years, not calendar years.** `year_start_month` is 10 by
  default. Set it to 1 for calendar years.
- `operational_rain()` calls a step `h19_fallback`, not `blend`, when the only gauges reporting have
  no weight. `gauges_reporting` leaves those gauges out. The rain is unchanged.

## Smaller changes

- Conditional merging with a missing radar cell gives a missing value there, not an error.
- `water_balance()` says so when no step has rain, evaporation and flow together.
- A `merge_rainfall()` result prints the total of the steps it has, and how many are missing.
- `h19_radar()` loses `fallback_crs`, which did nothing.

# reach.forcing 0.11.0

- **`find_events()` finds floods that rise on the same step as their rain.** That is common in
  daily data. The published method starts the flow window at the next rise, after the peak, or
  drops the event. The new `same_step` argument, on by default, starts it at the foot of the rise,
  one step before the rain. `same_step = FALSE` follows the published method.
- **An event still rising when the next one begins to respond joins it.** It used to be dropped, with
  its rain and any flood within it, unless the next event had itself been joined. `join_rain = FALSE`
  still turns this off.
- More rain is now inside an event, so some runoff ratios fall.
- The C function `rf_find_events()` takes `same_step` as a new argument after `join_rain`.

# reach.forcing 0.10.1

- Reads its files as the series classes now in `reach.utils`, which 0.10.0 or later is needed for.
  Results are unchanged.

# reach.forcing 0.10.0

- **Events, the water balance and the flow's quality flags now draw without `reach.hydro`.** Their
  `plot()` and `autoplot()` methods move here, to the package that makes the results. The charts
  are unchanged. With an older `reach.hydro` (before 0.86.0) both packages hold them, which does
  no harm.
- `event_flag_colours()` gives the colour of each reason an event is set aside.
- `as_events()` marks a data frame as a table of events, for one rebuilt or read back from a file.
- `reach.viz` 0.4.0 or later is needed.

# reach.forcing 0.9.0

- **Charts take the Flode style from `reach.viz`.** This covers every figure in the rain comparison
  and `plot()` on a `gauge_response()` result. Measured flow is black, and legends sit above the
  plot instead of over the data.
- Each rain series keeps one colour and line type through the whole report. Catchment averages are
  solid lines and single gauges dashed.
- The event charts give rain and flow a panel each. They used to share one panel with two scales.
- The gauge influence chart (`drop_one_gauge.png`) now has a legend.
- `gauge_response()` results have an `autoplot()` method.
- `reach.viz` and `ggplot2` are now needed.

# reach.forcing 0.8.0

- **`find_events()` no longer loses floods whose rain eases but never stops.** The published
  method can cut one long spell of rain into two events with no dry step between them, and then
  drops both. The new `join_rain` argument, on by default, joins them first, along with an event
  before them whose flow is still rising when theirs begins to respond. Every event found before
  is still found, with all its rain. Some gain rain, so their runoff ratios fall.
- `join_rain = FALSE` keeps the published behaviour. The C function `rf_find_events()` takes the
  same choice as a new argument after `h_max`.

# reach.forcing 0.7.0

- **Water years start at 09:00 GMT on 1 October, as the hydrometric day does.** They started at
  midnight. The yearly figures of `water_balance()` and `flow_quality()` change slightly for
  sub-daily records. Daily values and calendar years do not change.
- A record that starts between midnight and 09:00 on 1 October does not gain a row for the few
  hours of the year before.

# reach.forcing 0.6.0

- **`areal_rainfall()` and `operational_rain()` take `factors`**, which multiply each gauge's rain
  before it is averaged. `reach.basin::saar_adjusted_weights()` gives weights that carry them,
  and they are applied without being asked for. Weights with no factors give the same rain as
  before.
- `compare_rain()` refuses weights that carry factors, because it does not apply them. Its
  `multiquadric_lta` average corrects to the long-term average instead.

# reach.forcing 0.5.1

- **The averaging grid is centred on the catchment.** It started on the boundary's western and
  southern edges, so on a straight-sided boundary it leaned towards those sides. The gridded
  averages of `compare_rain()` (inverse distance, multiquadric, kriging) change a little. The
  Thiessen average does not: its weights are exact.

# reach.forcing 0.5.0

- **`reach.basin` works out gauge weights, and this package applies them.** `gauge_weights()` is
  gone: use `reach.basin::thiessen_weights()`, which gives exact shares. For the weights over a
  subset of gauges (`reporting`), pass it only those gauges.
- **`areal_rainfall()` comes here from `reach.hydro`.** A step where no gauge reports is now
  missing. It used to be 0 mm, so a gap looked like dry weather.
- **`compare_rain()` takes its Thiessen weights from `reach.basin`** when you give none, so it
  needs that package then. They were each gauge's share of the cells of the averaging grid. They
  are now exact, so the `thiessen` average changes a little. On the practice catchment, a small
  one, the largest change to a weight was 0.04 and the total rain fell by 0.1%. The old grid
  started on the boundary's western and southern edges, so it leaned towards gauges on those
  sides. A gauge that had no cell can gain a small weight, which brings it into `equal`.

# reach.forcing 0.4.0

- `rating_follow_up()`, `read_rating_handoff()` and `record_summary()` are in `reach.utils` now,
  because the rating review in `reach.rate` needs them too and neither package calls the other.
  Results are unchanged. Scripts that call them load `reach.utils`, or `flode`.
- The notes on reading the rating review's two plots go to `reach.rate` with the review.

# reach.forcing 0.3.0

- The rain comparison comes here from `reach.hydro`, with its settings template, starter script
  and plot notes: `compare_rain()`, `read_rain_settings()`, `write_calibration_inputs()` and
  `read_calibration_inputs()`. With it come `balance_diagnosis()`, `fc_range()` and
  `rating_follow_up()`. Results are unchanged. The hand-off and the report now name
  `reach.forcing` and its version as their maker.
- `read_rating_handoff()`, `record_summary()`, `rain_setting_names()` and `fu_curve()` are new
  names for steps that were internal to `reach.hydro`, which now calls them from here.
- With `gauge_source: hydrology_api`, `compare_rain()` fetches the gauges through `reach.io`,
  which is optional. With your own files it needs no download.

# reach.forcing 0.2.0

- The parts of the rain comparison that stand alone come here from `reach.hydro`, unchanged:
  - catchment rain from gauges and radar: `merge_rainfall()`, `rainfall_field()`,
    `rainfall_variogram()`, `rainfall_cross_validation()` and `catchment_mask()`;
  - reading H19 radar: `h19_radar()`, `h19_layouts()` and `h19_processed()`;
  - boundaries and long-term averages: `read_boundary()`, `distance_to_boundary()`,
    `read_lta_grid()` and `lta_at()`;
  - checks: `clock_check()`, `gauge_influence()`, `gauge_response()`, `radar_by_season()`,
    `radar_season_factors()`, `test_season_factors()`, `pet_check()` and `oudin_pet()`.
- Reading H19 and long-term average grids needs `ncdf4`, processed H19 in Parquet needs
  `nanoparquet` or `arrow`, and a boundary in a shapefile or GeoPackage
  needs `sf`. All four are optional.

# reach.forcing 0.1.0

- The events and water balance functions come here from `reach.hydro`, unchanged:
  `find_events()`, `response_time_dmca()`, `screen_events()`, `water_balance()` and
  `flow_quality()`. `reach.hydro` uses them from here, and still draws their plots, so load it
  (or `flode`) to use `plot()` on what they return.
- The search for events is compiled C (`src/events_core.c`), so installing from source needs a
  compiler. `options(reach.forcing.engine = "r")` runs the slower R version instead, as
  `reach.hydro.engine` did before.

# reach.forcing 0.0.0.9000

- `ratio_checks()` takes its seed from `reach.utils::with_seed()`, in place of a copy kept here.
  Its results are unchanged, and no longer depend on a random number generator chosen with
  `RNGkind()`. reach.utils is now an `Imports` dependency.
- `event_uncertainty()` measures each event's rain uncertainty before calibration, without a
  model, and gives it a use: excluded when quick flow exceeds even the highest plausible rain,
  sent for review when its runoff ratio is unusual for its season and wetness or its timing is
  off, and otherwise weighted by how far the rain sources agree.
- Source comparisons: `ratio_checks()` (typical ratio with a bootstrap interval over water
  years, spread, winter against summer, Sen's trend and Pettitt's change point in the annual
  ratio), `daily_agreement()` (wet-day hit and false-alarm rates, dry-while-wet and
  wet-while-dry days by month, bias by band), `timing_offset()` and `temperature_bands()`.
- First functions: `operational_rain()` rebuilds catchment rain the operational way
  (fixed Thiessen weights scaled up over the gauges that report, H19 at a standing weight,
  H19 alone below a temperature threshold); `gauge_weights()` gives Thiessen weights over a
  catchment, or redrawn over a subset of gauges; `longterm_ratios()` measures a gauge against
  SAAR moved to its own years with HadUK-Grid.
