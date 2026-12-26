# Library-grade kernels against the textbook kernels

Source: `results/correctness/strict_endpoint/strict_endpoint.jsonl`. Visible tests: answered cells; strict: all requested cells. Textbook: desc_full (open-weight) and desc_claude (Claude).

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

