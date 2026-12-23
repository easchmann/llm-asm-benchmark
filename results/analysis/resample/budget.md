Per task (kernel, level) budget B_t = mean tokens of its repair paths; tokens = prompt (incl. previous answer and feedback) + completion (incl. reasoning) of every call.

| variant | tasks | fresh first tries per task | fresh first-try pass % (original 5 repeats) | B_t, mean k tok (x mean first try) | repair pass % | resampling pass % within B_t | difference, pts [95% CI, kernel bootstrap] | repair pass % with B_t as a hard cap, difference [CI] | difference with the original first tries added to the pool | pool exhausted before B_t (%) |
|---|---|---|---|---|---|---|---|---|---|---|
| GLM-5.3-Flash | 32 | 10.0 | 44 (39) | 14.9 (2.2x) | 85 | 58 | +27 [+14, +40] | 57, -1 [-9, +8] | +32 | 0 |
| MiMo-V2.6-Pro | 32 | 10.0 | 69 (64) | 29.2 (1.1x) | 96 | 50 | +45 [+32, +58] | 54, +4 [-9, +17] | +50 | 0 |
| Nemotron-3-Ultra | 32 | 10.0 | 34 (24) | 22.6 (2.5x) | 71 | 50 | +20 [+11, +30] | 46, -5 [-13, +4] | +25 | 0 |
| DeepSeek-V4-Flash (reasoning) | 32 | 10.0 | 62 (61) | 12.5 (1.5x) | 98 | 58 | +40 [+29, +53] | 60, +2 [-9, +13] | +40 | 0 |
| Claude Haiku 4.5 | 32 | 10.0 | 62 (56) | 20.3 (1.4x) | 96 | 49 | +48 [+38, +57] | 56, +8 [-1, +17] | +48 | 0 |

Equal expected spend: resampling cap B*_t chosen so that its mean token spend (it stops at the first pass) equals the task's mean repair spend B_t

| variant | repair pass % | resampling pass % at equal expected spend | difference, pts [95% CI] | same, original first tries added to the pool | mean B*_t / B_t | tasks where the pool runs out before B_t and can still fail (%) | latency s: repair / resampling sequential / resampling all-at-once |
|---|---|---|---|---|---|---|---|
| GLM-5.3-Flash | 85 | 82 | +3 [-9, +15] | +9 | 2.39 | 0 | 96 / 76 / 33 |
| MiMo-V2.6-Pro | 96 | 83 | +13 [+0, +25] | +15 | 3.28 | 0 | 364 / 280 / 201 |
| Nemotron-3-Ultra | 71 | 71 | -0 [-12, +13] | +7 | 2.18 | 0 | 82 / 86 / 39 |
| DeepSeek-V4-Flash (reasoning) | 98 | 80 | +18 [+8, +30] | +17 | 3.20 | 0 | 31 / 31 / 21 |
| Claude Haiku 4.5 | 96 | 80 | +16 [+8, +26] | +18 | 3.34 | 0 | 119 / 97 / 67 |

Drift check: first-try pass rate of the original 5 repeats vs the fresh tries on the same tasks (difference fresh - original, 95% CI by kernel bootstrap)

| variant | original first try % | fresh first try % | difference, pts [95% CI] |
|---|---|---|---|
| GLM-5.3-Flash | 39 | 44 | -0 [-8, +7] |
| MiMo-V2.6-Pro | 64 | 69 | +1 [-8, +8] |
| Nemotron-3-Ultra | 24 | 34 | +7 [+0, +13] |
| DeepSeek-V4-Flash (reasoning) | 61 | 62 | -5 [-14, +3] |
| Claude Haiku 4.5 | 56 | 62 | +1 [-4, +6] |

Spend and latency per task with resampling capped at B_t (means; latency = model time from elapsed_seconds, test time not included)

| variant | tokens spent, k: repair / resampling | cost, milli-USD: repair / resampling | latency s: repair (sequential) / resampling sequential / resampling all-at-once |
|---|---|---|---|
| GLM-5.3-Flash | 14.9 / 7.4 | 3.5 / 1.8 | 96 / 47 / 34 |
| MiMo-V2.6-Pro | 29.2 / 12.8 | 13.8 / 6.1 | 364 / 126 / 120 |
| Nemotron-3-Ultra | 22.6 / 15.0 | 17.6 / 12.9 | 82 / 63 / 41 |
| DeepSeek-V4-Flash (reasoning) | 12.5 / 7.3 | 17.6 / 10.7 | 31 / 21 / 20 |
| Claude Haiku 4.5 | 20.3 / 11.6 | 94.5 / 55.5 | 119 / 58 / 53 |
