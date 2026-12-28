"""Find rainfall-runoff events with the events core from Python, using only the standard library.

Build the shared library first, from the package root:

    gcc -std=c99 -O2 -shared -fPIC src/events_core.c -lm -o librfevents.so

then run:

    python3 tools/events_example.py librfevents.so inst/golden

It finds the events of the golden hourly record and checks them against the expected file,
so it doubles as a test that the Python binding is right.
"""

import csv
import ctypes
import sys
from pathlib import Path

lib = ctypes.CDLL(sys.argv[1] if len(sys.argv) > 1 else "./librfevents.so")
golden = Path(sys.argv[2] if len(sys.argv) > 2 else "inst/golden")

c_double_p = ctypes.POINTER(ctypes.c_double)
c_int64_p = ctypes.POINTER(ctypes.c_int64)
lib.rf_find_events.restype = ctypes.c_int32
lib.rf_find_events.argtypes = [
    c_double_p, c_double_p, ctypes.c_int64, ctypes.c_double, ctypes.c_double, ctypes.c_int32,
    ctypes.c_int32, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32), c_double_p, ctypes.c_int64,
    c_int64_p, c_int64_p, ctypes.c_char_p, ctypes.c_int64,
]


def read(path):
    with open(path, newline="") as f:
        return list(csv.DictReader(f))


case = next(row for row in read(golden / "events_cases.csv") if row["case"] == "hourly")
series = read(golden / "hourly_events_series.csv")
n = len(series)
rain = (ctypes.c_double * n)(*[float(r["rain_mm"]) for r in series])
flow = (ctypes.c_double * n)(*[float(r["flow_m3s"]) for r in series])

capacity = n // 2 + 1
events = (ctypes.c_int64 * (4 * capacity))()
count = ctypes.c_int64(0)
steps = ctypes.c_int32(0)
message = ctypes.create_string_buffer(256)
code = lib.rf_find_events(rain, flow, n, float(case["dt"]), float(case["rain_min"]),
                           int(float(case["h_max"])), 0, 0, ctypes.byref(steps), None, capacity,
                           ctypes.byref(count), events, message, len(message))
if code != 0:
    sys.exit("rf_find_events failed: " + message.value.decode())

expected = read(golden / "hourly_events_expected.csv")
names = ["rain_start", "rain_end", "flow_start", "flow_end"]
same = count.value == len(expected) and all(
    events[4 * i + j] == int(float(expected[i][names[j]]))
    for i in range(count.value) for j in range(4))
print(f"{count.value} events, response time {steps.value} h; windows match the golden file: {same}")
sys.exit(0 if same else 1)
