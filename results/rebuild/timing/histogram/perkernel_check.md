# Per-kernel speed over gcc -O3 (main timings) against the table of the paper

24 kernels, 240 cells compared; 23 differ by more than 0.0151.

| kernel | column | main timings | paper |
|---|---|---|---|
| 2mm | Claude Opus 5 small | 7.10 | 7.08 |
| 2mm | Claude Opus 5 large | 7.26 | 7.24 |
| 2mm | Kimi-K3 large | 5.35 | 5.33 |
| 3mm | Claude Opus 5 small | 10.45 | 10.41 |
| 3mm | Claude Opus 5.5 small | 4.75 | 4.73 |
| 3mm | Kimi-K3 small | 5.05 | 5.03 |
| bicg | Claude Opus 5 large | 8.15 | 8.12 |
| bicg | Claude Opus 5.5 large | 7.89 | 7.87 |
| bicg | Kimi-K3 large | 7.56 | 7.54 |
| bicg | Claude Sonnet 5.5 large | 5.88 | 5.86 |
| gesummv | Claude Opus 5 small | 18.11 | 18.17 |
| gesummv | Claude Opus 5.5 small | 18.08 | 18.13 |
| gesummv | Kimi-K3 small | 13.97 | 14.01 |
| gesummv | Claude Sonnet 5.5 small | 10.03 | 10.06 |
| histogram | Claude Opus 5 small | 1.18 | 1.28 |
| histogram | Claude Opus 5.5 small | 1.22 | 1.30 |
| histogram | Kimi-K3 small | 0.99 | 1.06 |
| histogram | Claude Sonnet 5.5 small | 0.82 | 0.84 |
| syrk | Claude Opus 5 large | 5.41 | 5.39 |
| trmv | Claude Opus 5 small | 5.92 | 5.89 |
| trmv | Claude Opus 5.5 small | 5.66 | 5.64 |
| trmv | Kimi-K3 small | 3.89 | 3.87 |
| trmv | Claude Sonnet 5.5 small | 3.85 | 3.83 |
