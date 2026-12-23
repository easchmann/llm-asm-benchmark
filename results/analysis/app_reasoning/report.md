# Reasoning and description level on the application kernels

Source: `results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl`. Strict pass rate over all requested cells.

## Thinking on - off (points, paired by cell)

| model | | application | cells | textbook | cells |
|---|---|---|---|---|---|
| Sonnet 5 | first try | +56 [+41, +72] | 180 | +29 [+19, +40] | 480 |
| Sonnet 5 | after repair | +14 [+11, +18] | 180 | +3 [+2, +5] | 480 |
| Opus 5 | first try | +37 [+24, +50] | 180 | +15 [+9, +24] | 480 |
| Opus 5 | after repair | +12 [+0, +28] | 180 | +1 [+0, +2] | 480 |
| Haiku 4.5 | first try | +9 [+2, +18] | 180 | +29 [+19, +39] | 480 |
| Haiku 4.5 | after repair | +28 [+13, +42] | 180 | +27 [+21, +34] | 480 |

## First-try pass rate by description level, all cells of the 16 variants

| | L0 | L1 | L2 | L3 |
|---|---|---|---|---|
| strict (all requested cells) | 47% | 44% | 47% | 46% |
| visible tests (answered cells) | 47% | 49% | 49% | 49% |
