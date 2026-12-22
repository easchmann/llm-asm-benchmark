# histogram re-time against the main timings

Speed over gcc -O3 (geomean over the passing cells; median times):

| column | paper | main timings | re-time | cells |
|---|---|---|---|---|
| gcc -O3 / -O2 small |  | 1.000 | 1.000 |  |
| Claude Opus 5 small | 1.28 | 1.180 | 1.262 | 20 |
| Claude Opus 5.5 small | 1.30 | 1.217 | 1.053 | 20 |
| Kimi-K3 small | 1.06 | 0.990 | 0.985 | 20 |
| Claude Sonnet 5.5 small | 0.84 | 0.820 | 0.794 | 20 |
| gcc -O3 / -O2 large |  | 1.005 | 0.989 |  |
| Claude Opus 5 large |  | 1.128 | 1.121 | 20 |
| Claude Opus 5.5 large |  | 1.090 | 1.087 | 20 |
| Kimi-K3 large |  | 1.062 | 1.064 | 20 |
| Claude Sonnet 5.5 large |  | 1.054 | 1.053 | 20 |

gcc -O2 reference, small: main timings 7222 ns, re-time 7237 ns.

Per program, median time re-time / main timings (programs ok in both):

| size | programs | median | 5th pct | 95th pct | outside +-5% | > 1.5x or < 0.67x |
|---|---|---|---|---|---|---|
| small | 441 | 1.000 | 0.522 | 3.266 | 83 | 70 |
| large | 441 | 1.002 | 0.977 | 1.021 | 0 | 0 |
