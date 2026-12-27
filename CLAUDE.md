# reach.forcing — Claude Code Guide

## Project overview

**reach.forcing** turns checked data into model forcing for the EA Flood Forecast Modelling
team: catchment rain built the operational way, gauge weights, source comparisons, event
uncertainty, events, the water balance, ensembles and exports for pdmS7.

**Scope.** Downstream of fetching and checking only.

- Fetching belongs to `reach.io`. reach.forcing never calls an API or reads a remote store
  itself: `compare_rain()` asks `reach.io` for gauges, and only when its settings say so.
  `reach.io` stays in Suggests, and only `R/rain_stage_data.R` calls it.
- `reach.basin` sets gauge weights; reach.forcing applies them. The core functions take a named
  numeric vector, which `reach.basin`'s weights are. `reach.basin` stays in Suggests, and only
  `R/rain_stage_data.R` calls it.
- Quality control belongs to `reach.io`. reach.forcing reads QC flags; it never sets them.
- Models belong to `reach.hydro` and pdmS7.

## Conventions

- R (>= 4.1). Core functions take plain vectors, matrices and data frames, so they do not
  depend on any other package's classes; adapters to `reach.io` S7 objects come separately.
- `reach.hydro` calls this package for events and the water balance; never call it back.
- `src/events_core.c` is plain C99 with no R dependency. `src/events.cpp` binds it through cpp11
  (build time only), and `R/events.R` keeps the R reference version the tests compare it with.
- Imports kept to base R, `stats`, `reach.utils` and `reach.viz` unless a dependency clearly earns
  its place.
- Charts take their style from `reach.viz`. `R/style.R` names the colours; no other file holds one.
- Times in UTC at the step start; depths in mm per step; coordinates in metres on British
  National Grid.
- Every R file starts with the Flode header block (Tool, Description, Flode Module, Author,
  Created, Tier, Inputs, Outputs, Dependencies).
- `.check()` for argument checks: a plain message, no call.

## Testing

```r
devtools::test()
```

testthat edition 3. Every expected value in a test comes from a closed form or a hand
calculation stated in the test, never from running the code and pasting its output. Every bug
fix gets a regression test that fails on the old code.

## Data

Tests, examples and vignettes use open or synthetic data only. Restricted sources (H19, FEH
SAAR, MOSES) are never committed, not even as small samples.

## Documentation

```r
devtools::document()
```

UK English, plain prose: no em dashes, no exclamation marks.
