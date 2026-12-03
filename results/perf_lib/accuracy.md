## Libraries vs ref.c at the benchmark sizes (norm-wise difference)

| kernel | library | small | large |
|---|---|---|---|
| 2mm | openblas | 8.3e-16 | 2.6e-15 |
| 3mm | openblas | 4.2e-16 | 2.7e-15 |
| atax | openblas | 6.3e-16 | 3.6e-15 |
| axpy | openblas | 0.0e+00 | 0.0e+00 |
| bicg | openblas | 6.1e-16 | 4.7e-15 |
| dot | openblas | 1.3e-14 | 1.0e-14 |
| gemm | openblas | 1.0e-15 | 2.6e-15 |
| gemver | openblas | 7.2e-16 | 8.9e-15 |
| gesummv | openblas | 2.6e-16 | 4.9e-15 |
| mvt | openblas | 5.8e-16 | 4.1e-15 |
| nrm2 | openblas | 1.7e-15 | 1.9e-12 |
| scal | openblas | 0.0e+00 | 0.0e+00 |
| syrk | openblas | 8.9e-16 | 2.7e-15 |
| trmm | openblas | 8.9e-16 | 2.9e-15 |
| trmv | openblas | 3.7e-16 | 3.7e-15 |

## Passing answers: norm-wise difference to the library and to ref.c (median [max] over the timed answers)

Answers that crash or time out at a size are left out of that size.

| model (run) | size | answers | vs library | vs ref.c | differ from the library by > 1e-8 |
|---|---|---|---|---|---|
| DeepSeek-V4-Flash (desc_full) | small | 156 | 4.4e-16 [3.0e-14] | 3.9e-16 [2.3e-14] | 0 |
| DeepSeek-V4-Flash (desc_full) | large | 156 | 3.3e-15 [1.2e-12] | 6.9e-16 [3.0e-12] | 0 |
| GLM-5.3-Flash (desc_full) | small | 246 | 4.8e-16 [2.5e+00] | 4.5e-16 [2.2e-14] | 1 |
| GLM-5.3-Flash (desc_full) | large | 245 | 2.7e-15 [1.8e+08] | 2.9e-15 [4.3e-02] | 2 |
| Kimi-K3 (desc_full) | small | 295 | 5.4e-16 [1.3e-14] | 4.0e-16 [2.2e-14] | 0 |
| Kimi-K3 (desc_full) | large | 295 | 2.7e-15 [1.9e-12] | 2.8e-15 [3.0e-12] | 0 |
| Qwen3.8-27B@reasoning-none (desc_full) | small | 100 | 5.4e-16 [3.0e-14] | 1.5e-16 [2.3e-14] | 0 |
| Qwen3.8-27B@reasoning-none (desc_full) | large | 100 | 3.7e-15 [1.9e-12] | 1.4e-16 [3.0e-12] | 0 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | small | 198 | 4.4e-16 [3.1e+00] | 2.7e-16 [3.1e+00] | 2 |
| claude-haiku-4-5-20251001@thinking-off (desc_claude) | large | 198 | 3.3e-15 [1.4e+00] | 6.4e-16 [1.4e+00] | 2 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | small | 272 | 4.8e-16 [5.0e-01] | 3.6e-16 [5.0e-01] | 1 |
| claude-haiku-4-5-20251001@thinking-on (desc_claude) | large | 272 | 3.3e-15 [5.0e-01] | 6.9e-16 [5.0e-01] | 1 |
| claude-haiku-5-5@thinking-on (desc_claude) | small | 293 | 5.8e-16 [1.3e-14] | 4.0e-16 [2.3e-14] | 0 |
| claude-haiku-5-5@thinking-on (desc_claude) | large | 293 | 2.9e-15 [1.9e-12] | 7.5e-16 [1.9e-12] | 0 |
| claude-opus-5-5@thinking-on (desc_claude) | small | 273 | 6.3e-16 [1.3e-14] | 4.0e-16 [2.4e-15] | 0 |
| claude-opus-5-5@thinking-on (desc_claude) | large | 273 | 2.7e-15 [5.4e-14] | 3.0e-15 [1.9e-12] | 0 |
| claude-opus-5@thinking-off (desc_claude) | small | 291 | 5.3e-16 [1.1e-14] | 4.0e-16 [2.4e-15] | 0 |
| claude-opus-5@thinking-off (desc_claude) | large | 291 | 2.6e-15 [8.0e-15] | 3.1e-15 [1.9e-12] | 0 |
| claude-opus-5@thinking-on (desc_claude) | small | 293 | 5.4e-16 [1.1e-14] | 4.2e-16 [2.4e-15] | 0 |
| claude-opus-5@thinking-on (desc_claude) | large | 293 | 2.6e-15 [1.9e-12] | 3.1e-15 [1.9e-12] | 0 |
| claude-sonnet-5-5@thinking-on (desc_claude) | small | 288 | 5.1e-16 [1.1e-14] | 4.0e-16 [2.2e-14] | 0 |
| claude-sonnet-5-5@thinking-on (desc_claude) | large | 288 | 2.7e-15 [1.7e-13] | 2.6e-15 [1.8e-12] | 0 |
| claude-sonnet-5@thinking-off (desc_claude) | small | 291 | 4.8e-16 [1.4e-14] | 4.5e-16 [2.2e-14] | 0 |
| claude-sonnet-5@thinking-off (desc_claude) | large | 291 | 2.7e-15 [1.7e-13] | 3.0e-15 [1.8e-12] | 0 |
| claude-sonnet-5@thinking-on (desc_claude) | small | 299 | 5.1e-16 [8.8e-15] | 4.0e-16 [2.2e-14] | 0 |
| claude-sonnet-5@thinking-on (desc_claude) | large | 299 | 2.9e-15 [1.9e-12] | 2.5e-15 [1.7e-12] | 0 |

