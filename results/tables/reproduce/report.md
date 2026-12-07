# Reproduction of the existing table entries

Cells: 11319 final attempts of desc_claude, desc_full, desc_thinking (final = attempt that finished last by `time`), programs timed in the main timings plus the 9 untimed programs (own session). Tolerance for rounding to two decimals: 0.0151.

## tab:perkernel (24 kernels x 10 columns, Opus 5, Opus 5.5, Kimi-K3, Sonnet 5.5 and gcc -O3/-O2)

240 cells compared, 23 differ beyond rounding:

| kernel | column | recomputed | paper | ratio |
|---|---|---|---|---|
| 2mm | Claude Opus 5 s | 7.10 | 7.08 | 1.003 |
| 2mm | Claude Opus 5 l | 7.26 | 7.24 | 1.003 |
| 2mm | Kimi-K3 l | 5.35 | 5.33 | 1.003 |
| 3mm | Claude Opus 5 s | 10.45 | 10.41 | 1.004 |
| 3mm | Claude Opus 5.5 s | 4.75 | 4.73 | 1.004 |
| 3mm | Kimi-K3 s | 5.05 | 5.03 | 1.005 |
| bicg | Claude Opus 5 l | 8.15 | 8.12 | 1.003 |
| bicg | Claude Opus 5.5 l | 7.89 | 7.87 | 1.003 |
| bicg | Kimi-K3 l | 7.56 | 7.54 | 1.003 |
| bicg | Claude Sonnet 5.5 l | 5.88 | 5.86 | 1.003 |
| gesummv | Claude Opus 5 s | 18.11 | 18.17 | 0.997 |
| gesummv | Claude Opus 5.5 s | 18.08 | 18.13 | 0.997 |
| gesummv | Kimi-K3 s | 13.97 | 14.01 | 0.997 |
| gesummv | Claude Sonnet 5.5 s | 10.03 | 10.06 | 0.997 |
| histogram | Claude Opus 5 s | 1.18 | 1.28 | 0.922 |
| histogram | Claude Opus 5.5 s | 1.22 | 1.30 | 0.936 |
| histogram | Kimi-K3 s | 0.99 | 1.06 | 0.934 |
| histogram | Claude Sonnet 5.5 s | 0.82 | 0.84 | 0.976 |
| syrk | Claude Opus 5 l | 5.41 | 5.39 | 1.003 |
| trmv | Claude Opus 5 s | 5.92 | 5.89 | 1.005 |
| trmv | Claude Opus 5.5 s | 5.66 | 5.64 | 1.004 |
| trmv | Kimi-K3 s | 3.89 | 3.87 | 1.005 |
| trmv | Claude Sonnet 5.5 s | 3.85 | 3.83 | 1.005 |

19 of the 23 are 0.3-0.5% (same factor for all four models in a kernel: the gcc -O2/-O3 baseline of the table differs slightly from the main timings). Histogram small differs by 2-8% and not by one factor per kernel: three Opus 5 histogram programs (L2 rep0, L2 rep2, L3 rep2) have a median-based speed of 0.92, 0.48 and 0.70 over gcc -O2 but a minimum-based speed of 1.33, 0.97 and 0.88 (bimodal runs); the paper's 1.28 is not reproduced by the main timings. The cause of the paper's higher value is not established.

## tab:xform and the numbers of its paragraph

182 entries of the table (shown to one decimal), 0 differ by more than rounding (0.05 plus 1%): []

| number in the text | recomputed | paper |
|---|---|---|
| C control over gcc -O3 small est | 6.657 | 6.6 | DIFFERS |
| C control over gcc -O3 small lo | 4.551 | 4.5 | ok |
| C control over gcc -O3 small hi | 9.397 | 9.4 | ok |
| C control over gcc -O3 large est | 4.392 | 4.4 | ok |
| C control over gcc -O3 large lo | 2.978 | 3.0 | ok |
| C control over gcc -O3 large hi | 6.348 | 6.4 | DIFFERS |
| Claude Opus 5 vs C control small est | 1.088 | 1.09 | ok |
| Claude Opus 5 vs C control small lo | 0.945 | 0.95 | ok |
| Claude Opus 5 vs C control small hi | 1.277 | 1.27 | ok |
| Claude Opus 5 vs C control large est | 1.009 | 1.0 | ok |
| Claude Opus 5 vs C control large lo | 0.896 | 0.89 | ok |
| Claude Opus 5 vs C control large hi | 1.149 | 1.14 | ok |
| Claude Opus 5.5 vs C control small est | 0.773 | 0.77 | ok |
| Claude Opus 5.5 vs C control small lo | 0.647 | 0.65 | ok |
| Claude Opus 5.5 vs C control small hi | 0.961 | 0.96 | ok |
| Claude Opus 5.5 vs C control large est | 0.810 | 0.81 | ok |
| Claude Opus 5.5 vs C control large lo | 0.729 | 0.73 | ok |
| Claude Opus 5.5 vs C control large hi | 0.900 | 0.89 | ok |
| Kimi-K3 vs C control small est | 0.697 | 0.7 | ok |
| Kimi-K3 vs C control small lo | 0.606 | 0.61 | ok |
| Kimi-K3 vs C control small hi | 0.834 | 0.83 | ok |
| Kimi-K3 vs C control large est | 0.769 | 0.77 | ok |
| Kimi-K3 vs C control large lo | 0.695 | 0.69 | ok |
| Kimi-K3 vs C control large hi | 0.856 | 0.85 | ok |
| fixed compiler range Claude Opus 5 | 1.07-1.37 | 1.1-1.4 | - |
| fixed compiler range Claude Opus 5.5 | 0.85-0.97 | 0.8-1.0 (other two) | - |
| fixed compiler range Kimi-K3 | 0.77-0.89 | 0.8-1.0 (other two) | - |
| best of 20 / control Claude Opus 5 small, large | 1.43, 1.43 | 1.4 | - |
| best of 20 / control Claude Opus 5.5 small, large | 0.96, 0.95 | 0.9-1.1 (other two) | - |
| best of 20 / control Kimi-K3 small, large | 1.12, 1.02 | 0.9-1.1 (other two) | - |
| sort8 (xC small / large) | 5 1.68 / 1.58; 5.5 0.89 / 0.90; Kimi-K3 0.89 / 0.90 | Opus 5 1.7 / 1.6, others 0.9 | - |
| gesummv (xC small / large) | 5 2.01 / 1.08; 5.5 2.01 / 1.07; Kimi-K3 1.55 / 1.11 | 1.5-2.0 small, 1.1 large | - |
| syrk (xC small / large) | 5 1.18 / 1.51; 5.5 0.48 / 0.58; Kimi-K3 0.62 / 0.80 | Opus 5 1.2-1.5 | - |
| 3mm (xC small / large) | 5 1.24 / 1.20; 5.5 0.56 / 0.66; Kimi-K3 0.60 / 0.60 | Opus 5 1.2-1.5 | - |

Intervals: bootstrap over the 13 kernels, 2,000 resamples, seed 0 (`desc_perf.bootstrap`). Control = fastest of the build variants of the three control sessions (median gcc -O2 of those sessions; the paper's own control sessions are not available). 2 of 24 interval numbers differ by more than 0.015: see DIFFERS above.

## tab:lib and its paragraph

| entry | recomputed | paper | |
|---|---|---|---|
| OpenBLAS / gcc small BLAS-1 | 2.868 | 2.87 | ok |
| OpenBLAS / gcc small BLAS-2 | 7.559 | 7.56 | ok |
| OpenBLAS / gcc small BLAS-3 | 10.676 | 10.68 | ok |
| OpenBLAS / gcc small all | 6.550 | 6.55 | ok |
| OpenBLAS / gcc large BLAS-1 | 1.362 | 1.36 | ok |
| OpenBLAS / gcc large BLAS-2 | 3.646 | 3.65 | ok |
| OpenBLAS / gcc large BLAS-3 | 17.658 | 17.66 | ok |
| OpenBLAS / gcc large all | 4.744 | 4.74 | ok |
| Claude Opus 5 small BLAS-1 | 1.516 | 1.52 | ok |
| Claude Opus 5 small BLAS-2 | 1.260 | 1.26 | ok |
| Claude Opus 5 small BLAS-3 | 0.687 | 0.69 | ok |
| Claude Opus 5 small all | 1.082 | 1.08 | ok |
| Claude Opus 5 large BLAS-1 | 1.077 | 1.08 | ok |
| Claude Opus 5 large BLAS-2 | 1.078 | 1.08 | ok |
| Claude Opus 5 large BLAS-3 | 0.395 | 0.39 | ok |
| Claude Opus 5 large all | 0.771 | 0.77 | ok |
| Claude Opus 5.5 small BLAS-1 | 1.625 | 1.62 | ok |
| Claude Opus 5.5 small BLAS-2 | 1.062 | 1.06 | ok |
| Claude Opus 5.5 small BLAS-3 | 0.371 | 0.37 | ok |
| Claude Opus 5.5 small all | 0.838 | 0.84 | ok |
| Claude Opus 5.5 large BLAS-1 | 1.108 | 1.11 | ok |
| Claude Opus 5.5 large BLAS-2 | 1.057 | 1.06 | ok |
| Claude Opus 5.5 large BLAS-3 | 0.250 | 0.25 | ok |
| Claude Opus 5.5 large all | 0.662 | 0.66 | ok |
| Kimi-K3 small BLAS-1 | 1.233 | 1.23 | ok |
| Kimi-K3 small BLAS-2 | 0.910 | 0.91 | ok |
| Kimi-K3 small BLAS-3 | 0.388 | 0.39 | ok |
| Kimi-K3 small all | 0.743 | 0.74 | ok |
| Kimi-K3 large BLAS-1 | 1.063 | 1.06 | ok |
| Kimi-K3 large BLAS-2 | 0.971 | 0.97 | ok |
| Kimi-K3 large BLAS-3 | 0.243 | 0.24 | ok |
| Kimi-K3 large all | 0.627 | 0.63 | ok |
| Opus 5 all small est | 1.082 | 1.08 | ok |
| Opus 5 all small lo | 0.856 | 0.86 | ok |
| Opus 5 all small hi | 1.438 | 1.44 | ok |
| Opus 5 all large est | 0.771 | 0.77 | ok |
| Opus 5 all large lo | 0.593 | 0.59 | ok |
| Opus 5 all large hi | 0.992 | 0.99 | ok |
| OpenBLAS / gcc -O2 large BLAS-1 range | 1.13-1.52 | 1.1-1.5 | - |
| OpenBLAS / gcc -O2 large BLAS-2 range | 2.16-6.15 | 2.2-6.2 | - |
| OpenBLAS / gcc -O2 large BLAS-3 range | 11.31-25.01 | 11-25 | - |
| BLAS-1/2 large, three models, range | 0.97-1.11 | 0.97-1.11 | - |
| Claude Opus 5 large atax/bicg/mvt/gemver range, gesummv | 1.07-1.39, 0.95 | 1.06-1.38, 0.95 | - |
| Claude Opus 5.5 large atax/bicg/mvt/gemver range, gesummv | 1.08-1.34, 0.94 | 1.07-1.34 | - |
| variants from Sonnet 5.5 down in tab:speed, all kernels small, range | 0.17-0.46 | 0.17-0.46 | - |
| footnote: BLAS-1 without nrm2 small / large | 0.99 0.96 0.84 / 0.99 0.98 0.97 | 0.99/0.96/0.84 / 0.99/0.98/0.97 | - |
| footnote: all without nrm2 small / large | 0.96 0.71 0.66 / 0.74 0.62 0.59 | 0.96/0.71/0.66 / 0.74/0.62/0.59 | - |

## tab:perkernel-lib

120 cells compared, 0 differ beyond rounding: []

## tab:speed (informational; not in the task list)

| variant | small recomputed | small paper | large recomputed | large paper |
|---|---|---|---|---|
| Claude Opus 5 | 3.53 | 3.54 | 2.41 | 2.41 |
| Claude Opus 5 (no thinking) | 3.03 | 3.03 | 2.15 | 2.15 |
| Claude Opus 5.5 | 2.85 | 2.86 | 2.09 | 2.09 |
| MiMo-V2.6-Pro-RL | 2.70 | 2.71 | 2.04 | 2.04 |
| GLM-5.3-Flash (``no reasoning'') | 2.64 | 2.64 | 2.04 | 2.04 |
| Kimi-K3 | 2.47 | 2.48 | 1.99 | 1.99 |
| Kimi-K3.1-Pro | 2.31 | 2.33 | 1.89 | 1.89 |
| GLM-5.3-Flash | 1.92 | 1.94 | 1.76 | 1.76 |
| Nemotron-3-Ultra | 1.89 | 1.89 | 1.76 | 1.73 |
| Claude Sonnet 5.5 | 1.64 | 1.64 | 1.46 | 1.46 |
| Claude Haiku 5.5 | 1.57 | 1.58 | 1.46 | 1.46 |
| Claude Sonnet 5 (no thinking) | 1.40 | 1.4 | 1.55 | 1.53 |
| Claude Sonnet 5 | 1.36 | 1.36 | 1.46 | 1.46 |
| Nemotron-3-Ultra (no reasoning) | 1.21 | 1.21 | 1.31 | 1.0 |
| MiMo-V2.6-Pro-RL (no reasoning) | 1.20 | 1.2 | 1.27 | 1.27 |
| DeepSeek-V4-Flash (reasoning) | 1.17 | 1.18 | 1.42 | 1.36 |
| Qwen3.8-27B (reasoning) | 0.95 | 0.95 | 1.25 | 1.19 |
| DeepSeek-V4-Flash | 0.79 | 0.79 | 0.89 | 0.87 |
| Claude Haiku 4.5 (no thinking) | 0.73 | 0.73 | 0.78 | 0.78 |
| Qwen3.8-27B | 0.71 | 0.71 | 0.86 | 0.84 |
| Claude Haiku 4.5 | 0.71 | 0.7 | 0.82 | 0.79 |
