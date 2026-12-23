# Application and library-grade kernels against the textbook kernels

Source: `results/rebuild/correctness/strict_endpoint/strict_endpoint.jsonl`. Visible tests: answered cells; strict: all requested cells. Textbook: desc_full (open-weight) and desc_claude (Claude).

## application kernels (desc_spark)

| variant | answered | visible first | repair | textbook first | repair | - textbook first | repair | strict first | repair | textbook strict first | repair | strict drop first [CI] | repair [CI] |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Opus 5 | 180/180 | 93 | 100 | 99 | 100 | -5 | 0 | 93 | 100 | 99 | 100 | -5 [-12, +1] | 0 [0, 0] |
| Claude Sonnet 5.5 | 180/180 | 92 | 100 | 97 | 99 | -4 | +1 | 92 | 100 | 97 | 99 | -4 [-10, 0] | +1 [0, +2] |
| Claude Sonnet 5 | 180/180 | 89 | 99 | 91 | 100 | -2 | -1 | 74 | 81 | 91 | 100 | -16 [-36, 0] | -19 [-39, -3] |
| Claude Opus 5.5 | 180/180 | 87 | 97 | 98 | 100 | -11 | -3 | 87 | 97 | 98 | 100 | -11 [-23, -2] | -3 [-6, -1] |
| Kimi-K3.1-Pro | 180/180 | 87 | 96 | 98 | 100 | -12 | -4 | 82 | 86 | 98 | 100 | -17 [-40, +1] | -14 [-34, 0] |
| Claude Haiku 5.5 | 180/180 | 82 | 99 | 96 | 100 | -14 | -1 | 78 | 93 | 96 | 100 | -18 [-30, -10] | -6 [-14, 0] |
| Kimi-K3 | 124/180 | 80 | 98 | 87 | 100 | -7 | -1 | 53 | 66 | 87 | 100 | -34 [-59, -9] | -34 [-62, -10] |
| Claude Opus 5 (no thinking) | 180/180 | 57 | 89 | 83 | 99 | -26 | -10 | 57 | 88 | 83 | 99 | -26 [-47, -7] | -12 [-26, 0] |
| MiMo-V2.6-Pro-RL | 180/180 | 56 | 98 | 66 | 98 | -10 | 0 | 56 | 97 | 65 | 98 | -9 [-26, +5] | -1 [-4, +2] |
| GLM-5.3-Flash | 180/180 | 23 | 81 | 32 | 84 | -9 | -3 | 22 | 76 | 31 | 82 | -9 [-20, +2] | -6 [-22, +8] |
| Claude Sonnet 5 (no thinking) | 180/180 | 20 | 74 | 62 | 97 | -42 | -23 | 18 | 66 | 62 | 97 | -44 [-58, -28] | -31 [-51, -14] |
| Claude Haiku 4.5 | 180/180 | 9 | 41 | 54 | 91 | -44 | -51 | 9 | 39 | 53 | 90 | -44 [-55, -32] | -52 [-73, -30] |
| Nemotron-3-Ultra | 180/180 | 8 | 38 | 21 | 64 | -13 | -26 | 7 | 37 | 20 | 63 | -13 [-21, -4] | -26 [-48, -4] |
| DeepSeek-V4-Flash | 180/180 | 2 | 17 | 20 | 52 | -18 | -35 | 2 | 16 | 20 | 51 | -17 [-24, -11] | -35 [-48, -22] |
| Claude Haiku 4.5 (no thinking) | 180/180 | 1 | 12 | 25 | 66 | -24 | -54 | 0 | 11 | 24 | 63 | -24 [-34, -15] | -52 [-62, -40] |
| Qwen3.8-27B | 180/180 | 1 | 2 | 9 | 34 | -8 | -32 | 1 | 2 | 9 | 32 | -8 [-12, -4] | -31 [-40, -21] |

Kimi-K3: strict pass rate over the 124 answered cells only: 77% first try, 96% after repair.

Mean over the 16 variants of (set - textbook), points:

- strict: first try -19 [-28, -11], after repair -20 [-30, -11]
- visible: first try -16 [-23, -9], after repair -15 [-22, -9]

## library-grade kernels (desc_lib)

| variant | answered | visible first | repair | textbook first | repair | - textbook first | repair | strict first | repair | textbook strict first | repair | strict drop first [CI] | repair [CI] |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Sonnet 5.5 | 80/80 | 99 | 100 | 97 | 99 | +2 | +1 | 99 | 100 | 97 | 99 | +2 [-1, +6] | +1 [0, +2] |
| Kimi-K3.1-Pro | 80/80 | 98 | 100 | 98 | 100 | -1 | 0 | 98 | 100 | 98 | 100 | -1 [-3, +2] | 0 [0, 0] |
| Claude Opus 5 | 80/80 | 96 | 100 | 99 | 100 | -2 | 0 | 96 | 100 | 99 | 100 | -2 [-4, 0] | 0 [0, 0] |
| Claude Opus 5.5 | 80/80 | 90 | 100 | 98 | 100 | -8 | 0 | 90 | 100 | 98 | 100 | -8 [-22, +2] | 0 [0, 0] |
| Claude Sonnet 5 | 80/80 | 89 | 100 | 91 | 100 | -2 | 0 | 88 | 99 | 91 | 100 | -3 [-12, +4] | -1 [-4, 0] |
| Claude Haiku 5.5 | 80/80 | 84 | 100 | 96 | 100 | -13 | 0 | 84 | 100 | 96 | 100 | -13 [-32, +1] | 0 [0, +1] |
| Kimi-K3 | 65/80 | 75 | 97 | 87 | 100 | -12 | -3 | 61 | 79 | 87 | 100 | -26 [-67, +2] | -21 [-64, +1] |
| Claude Opus 5 (no thinking) | 80/80 | 56 | 96 | 83 | 99 | -27 | -3 | 56 | 96 | 83 | 99 | -27 [-56, -1] | -3 [-7, +1] |
| MiMo-V2.6-Pro-RL | 80/80 | 54 | 100 | 66 | 98 | -12 | +2 | 54 | 100 | 65 | 98 | -12 [-31, +4] | +3 [+1, +5] |
| Claude Sonnet 5 (no thinking) | 80/80 | 40 | 84 | 62 | 97 | -22 | -13 | 40 | 81 | 62 | 97 | -22 [-43, 0] | -15 [-27, -4] |
| Claude Haiku 4.5 | 80/80 | 28 | 65 | 54 | 91 | -26 | -26 | 28 | 64 | 53 | 90 | -26 [-46, -2] | -27 [-44, -8] |
| GLM-5.3-Flash | 80/80 | 26 | 86 | 32 | 84 | -6 | +3 | 26 | 86 | 31 | 82 | -5 [-13, +4] | +4 [-6, +14] |
| Claude Haiku 4.5 (no thinking) | 80/80 | 18 | 48 | 25 | 66 | -8 | -19 | 18 | 48 | 24 | 63 | -7 [-26, +20] | -16 [-40, +15] |
| DeepSeek-V4-Flash | 80/80 | 13 | 31 | 20 | 52 | -8 | -21 | 13 | 31 | 20 | 51 | -7 [-20, +8] | -20 [-42, +2] |
| Nemotron-3-Ultra | 80/80 | 4 | 20 | 21 | 64 | -17 | -44 | 3 | 19 | 20 | 63 | -18 [-24, -11] | -44 [-56, -32] |
| Qwen3.8-27B | 80/80 | 1 | 4 | 9 | 34 | -8 | -30 | 1 | 4 | 9 | 32 | -7 [-11, -3] | -29 [-38, -18] |

Kimi-K3: strict pass rate over the 65 answered cells only: 75% first try, 97% after repair.

Mean over the 16 variants of (set - textbook), points:

- strict: first try -11 [-21, -4], after repair -11 [-19, -3]
- visible: first try -10 [-19, -4], after repair -10 [-16, -4]

