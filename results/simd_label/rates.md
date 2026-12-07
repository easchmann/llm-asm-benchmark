# Strict-correct and vectorised, per variant

Dynamic label: packed share >= 0.5 of the executed compute instructions of the function, counted at the large size (definitions in README.md). Static label: packed arithmetic anywhere in the object file (`simd_profile`). All rates are percent of the 480 requested cells; unanswered and failing cells are in the denominator. 95% intervals: bootstrap over the 24 kernels (2000 draws, seed 0). first = first try, repair = after repair.

| variant | strict first | strict repair | strict & vectorised first | strict & vectorised repair | strict & static first | strict & static repair |
|---|---|---|---|---|---|---|
| Claude Opus 5 | 98.5 [97.5, 99.6] | 100.0 [100.0, 100.0] | 86.0 [73.1, 97.3] | 87.5 [74.2, 99.0] | 92.3 [84.2, 97.7] | 93.8 [85.8, 99.4] |
| Claude Opus 5.5 | 98.3 [96.0, 100.0] | 100.0 [100.0, 100.0] | 75.8 [60.0, 89.4] | 77.5 [61.7, 91.5] | 78.3 [62.9, 91.2] | 80.0 [64.6, 93.1] |
| Kimi-K3.1-Pro | 98.3 [97.1, 99.4] | 100.0 [100.0, 100.0] | 71.2 [56.2, 84.8] | 72.3 [57.1, 86.0] | 72.3 [57.5, 85.8] | 73.3 [58.3, 87.1] |
| Claude Sonnet 5.5 | 96.7 [93.8, 99.2] | 99.2 [97.9, 100.0] | 52.7 [36.9, 69.2] | 53.5 [37.5, 70.2] | 55.0 [38.5, 71.7] | 55.8 [39.2, 72.9] |
| Claude Haiku 5.5 | 96.2 [93.5, 98.1] | 99.8 [99.4, 100.0] | 56.2 [41.7, 69.2] | 57.7 [42.7, 71.0] | 60.0 [44.4, 73.3] | 61.5 [45.2, 75.2] |
| Claude Sonnet 5 | 90.6 [86.5, 94.4] | 100.0 [100.0, 100.0] | 47.1 [31.9, 61.7] | 50.8 [34.2, 66.7] | 47.5 [32.3, 61.9] | 51.2 [34.8, 67.3] |
| Kimi-K3 | 87.1 [84.6, 89.6] | 99.8 [99.4, 100.0] | 66.9 [54.0, 78.1] | 77.9 [63.5, 90.2] | 68.5 [56.0, 79.4] | 79.8 [65.8, 91.5] |
| Claude Opus 5 (no thinking) | 83.1 [75.0, 90.0] | 99.4 [98.3, 100.0] | 69.4 [56.2, 81.5] | 83.8 [69.8, 95.0] | 73.8 [60.6, 84.8] | 88.3 [75.6, 97.7] |
| MiMo-V2.6-Pro-RL | 65.4 [60.0, 71.0] | 97.5 [95.4, 99.0] | 52.1 [42.3, 60.8] | 80.0 [66.9, 90.8] | 53.5 [43.8, 62.1] | 82.5 [69.6, 92.9] |
| GLM-5.3-Flash (``no reasoning'') | 63.5 [57.9, 69.0] | 94.8 [92.3, 97.1] | 52.3 [42.5, 61.5] | 78.5 [66.0, 89.0] | 53.8 [44.4, 62.5] | 81.7 [69.4, 91.7] |
| Claude Sonnet 5 (no thinking) | 61.9 [51.2, 72.9] | 96.7 [94.8, 98.3] | 40.6 [27.7, 53.8] | 62.3 [46.0, 77.9] | 42.9 [29.8, 55.4] | 65.8 [49.0, 80.8] |
| DeepSeek-V4-Flash (reasoning) | 56.5 [49.6, 63.1] | 95.8 [93.8, 97.7] | 36.0 [25.0, 46.7] | 59.2 [43.8, 74.0] | 36.7 [25.8, 46.9] | 61.7 [46.9, 75.2] |
| Claude Haiku 4.5 | 53.3 [44.6, 61.7] | 90.4 [86.2, 94.2] | 10.6 [2.3, 20.6] | 16.2 [5.0, 30.0] | 11.0 [2.7, 21.0] | 18.1 [6.5, 31.7] |
| GLM-5.3-Flash | 31.2 [25.4, 37.9] | 82.3 [77.5, 86.7] | 22.7 [17.1, 29.2] | 63.5 [51.7, 74.2] | 23.1 [17.3, 29.6] | 65.4 [53.8, 75.6] |
| Claude Haiku 4.5 (no thinking) | 24.2 [14.6, 34.2] | 63.1 [56.2, 70.0] | 4.0 [0.4, 8.8] | 8.8 [1.7, 17.5] | 4.0 [0.4, 8.8] | 9.0 [1.9, 17.9] |
| Nemotron-3-Ultra | 20.2 [14.4, 26.7] | 62.9 [55.8, 69.8] | 13.8 [8.3, 19.6] | 49.4 [37.7, 60.6] | 14.0 [8.5, 19.8] | 50.8 [39.2, 61.7] |
| DeepSeek-V4-Flash | 19.6 [13.8, 25.4] | 51.0 [42.5, 59.2] | 5.8 [1.5, 11.0] | 15.2 [7.1, 24.8] | 6.2 [1.9, 11.5] | 17.5 [9.6, 26.9] |
| MiMo-V2.6-Pro-RL (no reasoning) | 10.8 [7.9, 14.0] | 65.6 [59.8, 71.5] | 6.2 [3.8, 9.0] | 34.8 [26.0, 44.2] | 6.7 [4.2, 9.4] | 40.0 [31.0, 49.0] |
| Qwen3.8-27B | 8.5 [4.8, 12.9] | 32.3 [23.1, 41.5] | 0.2 [0.0, 0.6] | 3.3 [1.2, 5.8] | 0.6 [0.0, 1.7] | 3.8 [1.5, 6.5] |
| Qwen3.8-27B (reasoning) | 8.3 [4.2, 14.0] | 49.0 [41.9, 56.9] | 1.9 [0.4, 3.8] | 21.5 [15.0, 28.5] | 1.9 [0.4, 3.8] | 22.3 [15.8, 29.0] |
| Nemotron-3-Ultra (no reasoning) | 3.1 [1.2, 5.4] | 12.3 [7.5, 17.7] | 1.7 [0.4, 3.3] | 6.5 [2.7, 11.2] | 1.7 [0.4, 3.3] | 7.1 [3.1, 11.7] |

## LaTeX column for tab:pass (strict & vectorised, first try / after repair, dynamic label, percent)

```
Claude Opus 5 & 86/88 \\
Claude Opus 5.5 & 76/78 \\
Kimi-K3.1-Pro & 71/72 \\
Claude Sonnet 5.5 & 53/54 \\
Claude Haiku 5.5 & 56/58 \\
Claude Sonnet 5 & 47/51 \\
Kimi-K3 & 67/78 \\
Claude Opus 5 (no thinking) & 69/84 \\
MiMo-V2.6-Pro-RL & 52/80 \\
GLM-5.3-Flash (``no reasoning'') & 52/79 \\
Claude Sonnet 5 (no thinking) & 41/62 \\
DeepSeek-V4-Flash (reasoning) & 36/59 \\
Claude Haiku 4.5 & 11/16 \\
GLM-5.3-Flash & 23/64 \\
Claude Haiku 4.5 (no thinking) & 4/9 \\
Nemotron-3-Ultra & 14/49 \\
DeepSeek-V4-Flash & 6/15 \\
MiMo-V2.6-Pro-RL (no reasoning) & 6/35 \\
Qwen3.8-27B & 0/3 \\
Qwen3.8-27B (reasoning) & 2/21 \\
Nemotron-3-Ultra (no reasoning) & 2/6 \\
```

With intervals:

```
Claude Opus 5 & 86 [73, 97] / 88 [74, 99] \\
Claude Opus 5.5 & 76 [60, 89] / 78 [62, 91] \\
Kimi-K3.1-Pro & 71 [56, 85] / 72 [57, 86] \\
Claude Sonnet 5.5 & 53 [37, 69] / 54 [38, 70] \\
Claude Haiku 5.5 & 56 [42, 69] / 58 [43, 71] \\
Claude Sonnet 5 & 47 [32, 62] / 51 [34, 67] \\
Kimi-K3 & 67 [54, 78] / 78 [64, 90] \\
Claude Opus 5 (no thinking) & 69 [56, 81] / 84 [70, 95] \\
MiMo-V2.6-Pro-RL & 52 [42, 61] / 80 [67, 91] \\
GLM-5.3-Flash (``no reasoning'') & 52 [42, 61] / 79 [66, 89] \\
Claude Sonnet 5 (no thinking) & 41 [28, 54] / 62 [46, 78] \\
DeepSeek-V4-Flash (reasoning) & 36 [25, 47] / 59 [44, 74] \\
Claude Haiku 4.5 & 11 [2, 21] / 16 [5, 30] \\
GLM-5.3-Flash & 23 [17, 29] / 64 [52, 74] \\
Claude Haiku 4.5 (no thinking) & 4 [0, 9] / 9 [2, 18] \\
Nemotron-3-Ultra & 14 [8, 20] / 49 [38, 61] \\
DeepSeek-V4-Flash & 6 [1, 11] / 15 [7, 25] \\
MiMo-V2.6-Pro-RL (no reasoning) & 6 [4, 9] / 35 [26, 44] \\
Qwen3.8-27B & 0 [0, 1] / 3 [1, 6] \\
Qwen3.8-27B (reasoning) & 2 [0, 4] / 21 [15, 29] \\
Nemotron-3-Ultra (no reasoning) & 2 [0, 3] / 6 [3, 11] \\
```

Programs whose count failed (counted as not vectorised): {'run_fail': 7, 'run_wrong_large': 11}.


## Text for the paper

RQ1: Not every strict-correct answer is vectorised. Counted in an actual run, 63% of the strict-correct programs (5,089 of 8,121) execute mostly packed instructions; pooled over the 21 variants the strict-and-vectorised rate is 37% on the first try and 50% after repair, against 56% and 81% for strict correctness alone. Claude Opus 5 is highest (86% first try, 88% after repair), followed by Opus 5.5 (76%, 78%) and Kimi-K3.1-Pro (71%, 72%), while Claude Sonnet 5.5 and Haiku 5.5 drop from 97% and 96% strict to 53% and 56% although their strict rates equal those of the leaders, and five variants stay below 20% even after repair; 236 programs (2.9%) that the static count calls vectorised run mostly scalar code.

Benchmark section: A strict-correct answer is labelled vectorised if at least half of the floating-point and integer compute instructions (arithmetic, logic, shifts, compares, min/max and blends; not loads, stores, shuffles or loop control) that it executes inside the requested function on the large benchmark input are packed instructions, counted with callgrind.
