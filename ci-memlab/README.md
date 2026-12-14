# Memory lab

| variant | samples | start MB | footprint MB | peak MB (min / max) | renders | clip | fps | frames |
|---|---|---|---|---|---|---|---|---|
| n1-diag-trim | 1 | 9.1 | 18.0 | 18.0 / 18.0 | 2 | idle | 1 | 10 |
| n1-bare-text | 1 | 9.1 | 14.4 | 14.7 / 14.7 | 2 | idle | 1 | 10 |
| n1 | 1 | 9.0 | 17.8 | 17.8 / 17.8 | 4 | idle | 1 | 10 |
| r4-run-diag | 2 | 9.0 | 20.1 | 20.0 / 20.1 | 4 | run | 4 | 8 |
| r4-run-diag-trim-smin | 2 | 9.0 | 19.8 | 18.8 / 19.8 | 4 | run | 4 | 8 |
| r1-clay-diag | 2 | 9.0 | 19.0 | 17.8 / 19.0 | 4 | idle | 1 | 10 |
| r1-clay-diag-trim-smin | 2 | 9.0 | 19.6 | 19.6 / 19.7 | 4 | idle | 1 | 10 |
| n1-diag-trim-smin-nogeo | 2 | 9.0 | 18.8 | 18.8 / 18.8 | 6 | idle | 1 | 10 |
| r4c-diag-trim-smin | 2 | 9.0 | 21.5 | 22.1 / 22.1 | 4 | idle | 4 | 20 |
| seq-diag | 1 | 9.0 | 21.4 | 24.9 / 24.9 | 12 | idle | 1 | 10 |

Rendered but never reported (process killed or suspended?): seq-diag-trim-smin

Processes that drew two variants (their peak mixes both):
- 7420:d89b] [com.leonardo.isolina.widgets:perf] lab-mixed old=n1-bare-text new=n1
- 7420:d89b] [com.leonardo.isolina.widgets:perf] lab-mixed old=n1-bare-text new=n1
- com.leonardo.isolina.widgets:perf] lab-mixed old=seq-diag new=seq-diag-trim-smin
- com.leonardo.isolina.widgets:perf] lab-mixed old=seq-diag new=seq-diag-trim-smin

Sequences (one process, several updates):
- 14:17:13.361 seq-diag footprint 9.0 peak 9.0
- 14:17:13.397 seq-diag footprint 10.1 peak 10.1
- 14:17:17.524 seq-diag footprint 17.0 peak 21.4
- 14:17:17.547 seq-diag footprint 17.0 peak 21.4
- 14:17:21.230 seq-diag footprint 16.8 peak 21.4
- 14:17:21.249 seq-diag footprint 16.8 peak 21.4
- 14:17:26.941 seq-diag footprint 17.1 peak 21.4
- 14:17:26.961 seq-diag footprint 17.6 peak 21.4
- 14:17:32.227 seq-diag footprint 17.0 peak 21.4
- 14:17:32.243 seq-diag footprint 17.3 peak 21.4
- 14:17:38.510 seq-diag footprint 20.8 peak 24.9
- 14:17:38.512 seq-diag footprint 20.8 peak 24.9
- 14:17:44.858 seq-diag-trim-smin footprint 21.4 peak 24.9
- 14:17:44.866 seq-diag-trim-smin footprint 21.4 peak 24.9

- commit: ee89841233593344e4f0ea5e6d32ed8c20a94411
- lab: success
