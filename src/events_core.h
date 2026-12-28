/* ============================================================
   Tool:         events_core
   Description:  Response time and rainfall-runoff events from rain and flow records
   Flode Module: reach.forcing
   Author:       reach.forcing contributors
   Created:      2026-12-26
   Tier:         1
   Inputs:       Rain (mm per step) and flow, as arrays of doubles
   Outputs:      The interface to events_core.c
   Dependencies: C99 standard library only
   ============================================================ */

#ifndef RF_EVENTS_CORE_H
#define RF_EVENTS_CORE_H

#include <stdint.h>

/* Return codes. On an error the message buffer says what was wrong. */
#define RF_OK 0
#define RF_ERR_ARGUMENT 1  /* invalid input or buffer size */
#define RF_ERR_NUMERICAL 2 /* the calculation failed */

#ifdef __cplusplus
extern "C" {
#endif

/* ---- Events: response time and rainfall-runoff events ------------------------------------- */

/* Response time and events from rain and flow records (R/events.R, find_events), by the DMCA
   method of Giani et al. (2021, doi:10.1029/2020WR028201) and the event separation routine
   DMCA-ESR of Giani et al. (2022, doi:10.1029/2021WR031283). Missing values (NaN) count as
   zero in the cumulative series. Positions are 0-based. An event is four positions: the first
   and last steps of its rain window and of its flow window, in that order. */

/* The DMCA correlation between rain and flow fluctuations for each half-window h = 1..h_max;
   the response time is the h with the most negative value.
   rain, flow: n values, rain in mm per step, flow in any units.
   rho:        h_max values written. Requires 1 <= h_max <= (n - 2) / 2. */
int32_t rf_dmca_rho(const double* rain, const double* flow, int64_t n,
                                  int32_t h_max, double* rho, char* message,
                                  int64_t message_length);

/* Finds the events of a record.
   rain:           n values, mm per step; flow: n values, any units.
   dt:             step, hours. rain_min: smallest intensity that counts, mm/h (Giani et al.
                   suggest 0.2 mm/h at an hourly step, times dt^-0.5 at other steps).
   h_max:          longest response searched, in steps; 1 <= h_max <= (n - 2) / 2.
   join_rain:      0 for the published method, which drops both of two rain events with no dry
                   step between them, and an event whose flow is still rising when the next one
                   begins to respond; anything else joins them into one.
   same_step:      0 for the published method, which starts the flow window at the next rise when
                   the flow rises within the step the rain starts in; anything else starts it one
                   step before the rain, at the foot of that rise.
   response_steps: written: the response time, in steps.
   rho:            null, or h_max values written: the correlation curve.
   capacity:       rows available in events. n / 2 + 1 always suffices; with fewer, and more
                   events found, the call fails and n_events holds the number needed.
   n_events:       written: the number of events.
   events:         capacity x 4 values, row-major: rain_start, rain_end, flow_start, flow_end. */
int32_t rf_find_events(const double* rain, const double* flow, int64_t n,
                                     double dt, double rain_min, int32_t h_max,
                                     int32_t join_rain, int32_t same_step,
                                     int32_t* response_steps, double* rho, int64_t capacity,
                                     int64_t* n_events, int64_t* events, char* message,
                                     int64_t message_length);

/* Totals for each event, and the baseflow line joining the flow windows' delimiters in turn
   (never above the flow, and missing where the flow is).
   rain, flow: as for rf_find_events, flow in m3/s. area_km2: catchment area; if not positive,
               the volume columns are NaN.
   baseflow:   null, or n values written.
   summary:    n_events x 6 values, row-major: rain_mm, peak_row (0-based), peak_flow, flow_mm,
               quickflow_mm (flow above the baseflow line) and runoff_ratio. */
int32_t rf_event_summary(const double* rain, const double* flow, int64_t n,
                                       double dt, double area_km2, const int64_t* events,
                                       int64_t n_events, double* baseflow, double* summary,
                                       char* message, int64_t message_length);

#ifdef __cplusplus
}
#endif

#endif
