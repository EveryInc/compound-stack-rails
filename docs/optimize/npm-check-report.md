# WebMCP reload tests and frontend check time

Advancing Vitest’s clock in the WebMCP reloader suite reduced the median clean
`npm run check` from **12.42 s to 1.22 s** on macOS arm64 with Node
24.23.0. The check saved 11.20 s (90.2%) and passed all 71 cases across nine files.

## What took the time

Before the change, the 25 reloader cases took 11.33 s in Vitest’s JSON report.
They waited for the real Inertia router to finish visits, for the reloader to
coalesce writes, and for cancellation retries to run out. The suite now advances
the clock by the same 10, 160, and 1,200 ms intervals, letting timer callbacks
and promise continuations run. Those cases took 0.05 s in the candidate report.
The next longest file exercised the client and SSR builds at 0.53 s.

## Measurements

Each observation timed the normal `npm run check` command through its exit,
with locked dependencies installed before timing. Each run started without the
two TypeScript build-info files or Vite and Vitest caches. Runs had exclusive
access to the machine’s test queue. Within each confirmation pair, the original
ran first on odd pairs and the candidate ran first on even pairs.

| Confirmation pair | Original (s) | Virtual clock (s) |
| --- | ---: | ---: |
| 1 | 12.402 | 1.225 |
| 2 | 12.422 | 1.210 |
| 3 | 12.444 | 1.305 |
| 4 | 12.418 | 1.217 |
| 5 | 12.383 | 1.196 |

The initial five unchanged runs ranged from 12.399 to 12.566 s, a spread of
0.167 s. The minimum detectable gain was 0.625 s, the larger of the spread
and the 5% threshold. The first five candidate runs had a 1.228 s median.
One experiment reached the five-second target. Its estimated saving was 8–10 s,
and the fresh confirmation pairs measured 11.20 s between medians.
Selection and confirmation used the same template suite. Hosted CI timing is
outside this measurement.

## Behavior checks

The before and after JSON reports matched all 71 expanded test names and
outcomes. Both TypeScript projects compiled on each clean run. An injected
type mismatch in each project produced TS2322 and exit status 1. Reducing
the production retry limit from five to four also produced exit status 1 on
both versions at the same six-requests assertion.
