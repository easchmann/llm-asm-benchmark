## Pass rate (95% CI, bootstrap over kernels)

| model | cells | first try | after repair |
|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | 480 | 25% [16-35] | 66% [59-73] |
| claude-haiku-4-5-20251001@thinking-on | 480 | 54% [45-62] | 91% [88-95] |
| claude-haiku-5-5@thinking-on | 480 | 96% [94-98] | 100% [99-100] |
| claude-opus-5-5@thinking-on | 480 | 98% [96-100] | 100% [100-100] |
| claude-opus-5@thinking-off | 480 | 83% [76-90] | 99% [98-100] |
| claude-opus-5@thinking-on | 480 | 99% [97-100] | 100% [100-100] |
| claude-sonnet-5-5@thinking-on | 480 | 97% [94-99] | 99% [98-100] |
| claude-sonnet-5@thinking-off | 480 | 62% [51-73] | 97% [95-99] |
| claude-sonnet-5@thinking-on | 480 | 91% [87-94] | 100% [100-100] |

## Level effect: L3 minus L0, paired by kernel (95% CI, bootstrap over kernels)

| model |  | L3 - L0 | kernels better | same | worse |
|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | first try | +2 pts [-6, +11] | 9 | 11 | 4 |
| claude-haiku-4-5-20251001@thinking-off | after repair | -5 pts [-18, +8] | 6 | 9 | 9 |
| claude-haiku-4-5-20251001@thinking-on | first try | -9 pts [-20, +2] | 7 | 6 | 11 |
| claude-haiku-4-5-20251001@thinking-on | after repair | -7 pts [-15, +1] | 5 | 10 | 9 |
| claude-haiku-5-5@thinking-on | first try | +0 pts [-3, +3] | 2 | 20 | 2 |
| claude-haiku-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| claude-opus-5-5@thinking-on | first try | -2 pts [-4, +0] | 0 | 22 | 2 |
| claude-opus-5-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| claude-opus-5@thinking-off | first try | -10 pts [-19, -1] | 3 | 13 | 8 |
| claude-opus-5@thinking-off | after repair | -1 pts [-2, +0] | 0 | 23 | 1 |
| claude-opus-5@thinking-on | first try | -1 pts [-2, +0] | 0 | 23 | 1 |
| claude-opus-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |
| claude-sonnet-5-5@thinking-on | first try | -2 pts [-5, +2] | 1 | 20 | 3 |
| claude-sonnet-5-5@thinking-on | after repair | -1 pts [-2, +0] | 0 | 23 | 1 |
| claude-sonnet-5@thinking-off | first try | -2 pts [-15, +10] | 8 | 8 | 8 |
| claude-sonnet-5@thinking-off | after repair | +1 pts [-3, +5] | 4 | 17 | 3 |
| claude-sonnet-5@thinking-on | first try | +1 pts [-6, +8] | 7 | 10 | 7 |
| claude-sonnet-5@thinking-on | after repair | +0 pts [+0, +0] | 0 | 24 | 0 |

## Pass rate by level

| model | L0 first / repaired | L1 first / repaired | L2 first / repaired | L3 first / repaired |
|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | 24% / 70% | 20% / 67% | 29% / 62% | 27% / 65% |
| claude-haiku-4-5-20251001@thinking-on | 56% / 93% | 58% / 92% | 53% / 93% | 47% / 87% |
| claude-haiku-5-5@thinking-on | 97% / 100% | 98% / 100% | 94% / 99% | 97% / 100% |
| claude-opus-5-5@thinking-on | 99% / 100% | 98% / 100% | 99% / 100% | 98% / 100% |
| claude-opus-5@thinking-off | 91% / 100% | 82% / 99% | 79% / 99% | 81% / 99% |
| claude-opus-5@thinking-on | 100% / 100% | 98% / 100% | 98% / 100% | 99% / 100% |
| claude-sonnet-5-5@thinking-on | 98% / 100% | 97% / 100% | 95% / 98% | 97% / 99% |
| claude-sonnet-5@thinking-off | 62% / 97% | 63% / 98% | 64% / 96% | 60% / 98% |
| claude-sonnet-5@thinking-on | 89% / 100% | 92% / 100% | 92% / 100% | 90% / 100% |

## Why first tries fail (share of failing first tries)

| model | failing | assemble_fail | wrong: ABI | wrong: all sizes | crash SIGSEGV | wrong: small sizes pass | wrong: input modified | incomplete | wrong: other | crash SIGABRT | link_fail | wrong: out-of-bounds write | timeout | crash SIGBUS | extract_fail |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | 360 | 42% | 14% | 18% | 14% | 7% | 1% | 0% | 1% | 1% | 1% | 1% | 0% | 0% | 0% |
| claude-haiku-4-5-20251001@thinking-on | 223 | 55% | 12% | 17% | 8% | 6% | 1% | 0% | 1% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-haiku-5-5@thinking-on | 18 | 28% | 44% | 11% | 0% | 17% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5-5@thinking-on | 8 | 0% | 38% | 12% | 0% | 38% | 0% | 12% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-off | 81 | 12% | 57% | 7% | 6% | 15% | 2% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| claude-opus-5@thinking-on | 7 | 29% | 0% | 14% | 14% | 14% | 0% | 0% | 0% | 0% | 0% | 14% | 0% | 0% | 14% |
| claude-sonnet-5-5@thinking-on | 16 | 6% | 0% | 19% | 6% | 19% | 0% | 44% | 0% | 0% | 0% | 0% | 6% | 0% | 0% |
| claude-sonnet-5@thinking-off | 181 | 33% | 45% | 2% | 9% | 8% | 2% | 0% | 1% | 1% | 0% | 0% | 1% | 0% | 0% |
| claude-sonnet-5@thinking-on | 45 | 33% | 53% | 9% | 2% | 2% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |

## Kernels (first try / after repair)

| kernel | source | claude-haiku-4-5-20251001@thinking-off | claude-haiku-4-5-20251001@thinking-on | claude-haiku-5-5@thinking-on | claude-opus-5-5@thinking-on | claude-opus-5@thinking-off | claude-opus-5@thinking-on | claude-sonnet-5-5@thinking-on | claude-sonnet-5@thinking-off | claude-sonnet-5@thinking-on |
|---|---|---|---|---|---|---|---|---|---|---|
| lower_bound | other | 30% / 60% | 15% / 100% | 75% / 100% | 100% / 100% | 70% / 100% | 100% / 100% | 75% / 100% | 15% / 100% | 70% / 100% |
| sort8 | other | 0% / 35% | 45% / 85% | 90% / 100% | 100% / 100% | 70% / 100% | 100% / 100% | 100% / 100% | 10% / 95% | 75% / 100% |
| 2mm | PolyBench | 5% / 35% | 45% / 80% | 100% / 100% | 100% / 100% | 35% / 100% | 95% / 100% | 100% / 100% | 60% / 95% | 95% / 100% |
| gesummv | PolyBench | 20% / 65% | 40% / 85% | 90% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 5% / 100% | 95% / 100% |
| 3mm | PolyBench | 0% / 60% | 45% / 95% | 100% / 100% | 100% / 100% | 60% / 100% | 95% / 100% | 100% / 100% | 50% / 85% | 90% / 100% |
| gemver | PolyBench | 5% / 60% | 30% / 90% | 100% / 100% | 100% / 100% | 60% / 95% | 100% / 100% | 100% / 100% | 50% / 95% | 100% / 100% |
| heat3d | PolyBench | 0% / 40% | 60% / 90% | 100% / 100% | 100% / 100% | 45% / 100% | 100% / 100% | 95% / 100% | 50% / 90% | 100% / 100% |
| bicg | PolyBench | 5% / 75% | 25% / 95% | 95% / 100% | 100% / 100% | 90% / 100% | 95% / 100% | 100% / 100% | 55% / 100% | 95% / 100% |
| gemm | PolyBench | 15% / 50% | 20% / 80% | 100% / 100% | 100% / 100% | 80% / 100% | 100% / 100% | 100% / 100% | 55% / 95% | 90% / 100% |
| trmm | PolyBench | 10% / 45% | 60% / 90% | 90% / 100% | 85% / 100% | 90% / 100% | 95% / 100% | 90% / 90% | 50% / 100% | 100% / 100% |
| jacobi2d | PolyBench | 15% / 65% | 75% / 100% | 90% / 95% | 100% / 100% | 85% / 100% | 100% / 100% | 95% / 100% | 30% / 90% | 90% / 100% |
| syrk | PolyBench | 5% / 70% | 40% / 90% | 100% / 100% | 100% / 100% | 65% / 90% | 100% / 100% | 100% / 100% | 85% / 95% | 95% / 100% |
| atax | PolyBench | 10% / 70% | 40% / 95% | 100% / 100% | 100% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | 70% / 100% | 90% / 100% |
| spmv | other | 40% / 55% | 35% / 95% | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 55% / 100% | 75% / 100% |
| popcount | other | 45% / 75% | 50% / 60% | 95% / 100% | 80% / 100% | 90% / 100% | 100% / 100% | 75% / 90% | 100% / 100% | 95% / 100% |
| nrm2 | other | 10% / 65% | 60% / 90% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 85% / 95% | 100% / 100% |
| trmv | other | 70% / 95% | 75% / 95% | 95% / 100% | 100% / 100% | 90% / 100% | 100% / 100% | 100% / 100% | 65% / 95% | 70% / 100% |
| dot | other | 25% / 60% | 60% / 85% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 85% / 100% | 100% / 100% |
| jacobi1d | PolyBench | 35% / 80% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 55% / 100% | 100% / 100% |
| mvt | PolyBench | 75% / 80% | 60% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 70% / 100% | 80% / 100% |
| histogram | other | 10% / 90% | 90% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |
| axpy | other | 45% / 80% | 70% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 95% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |
| scal | other | 40% / 80% | 70% / 95% | 95% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 95% / 100% | 100% / 100% |
| prefix_sum | other | 85% / 95% | 80% / 100% | 100% / 100% | 100% / 100% | 80% / 100% | 100% / 100% | 100% / 100% | 100% / 100% | 90% / 100% |

## PolyBench-derived vs other kernels (first try / after repair)

| model | PolyBench | other |
|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | 15% / 61% (n=260) | 36% / 72% (n=220) |
| claude-haiku-4-5-20251001@thinking-on | 49% / 92% (n=260) | 59% / 91% (n=220) |
| claude-haiku-5-5@thinking-on | 97% / 100% (n=260) | 95% / 100% (n=220) |
| claude-opus-5-5@thinking-on | 98% / 100% (n=260) | 98% / 100% (n=220) |
| claude-opus-5@thinking-off | 78% / 99% (n=260) | 90% / 100% (n=220) |
| claude-opus-5@thinking-on | 98% / 100% (n=260) | 100% / 100% (n=220) |
| claude-sonnet-5-5@thinking-on | 98% / 99% (n=260) | 95% / 99% (n=220) |
| claude-sonnet-5@thinking-off | 53% / 96% (n=260) | 74% / 99% (n=220) |
| claude-sonnet-5@thinking-on | 94% / 100% (n=260) | 87% / 100% (n=220) |

## Most common assembler errors (first try)

| count | model | error |
|---|---|---|
| 60 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `mov' |
| 40 | claude-haiku-4-5-20251001@thinking-off | operand size mismatch for `mov' |
| 28 | claude-haiku-4-5-20251001@thinking-off | junk `X` after expression |
| 25 | claude-haiku-4-5-20251001@thinking-off | operand size mismatch for `test' |
| 23 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `xor' |
| 18 | claude-haiku-4-5-20251001@thinking-off | operand size mismatch for `xor' |
| 17 | claude-haiku-4-5-20251001@thinking-on | operand size mismatch for `test' |
| 10 | claude-sonnet-5@thinking-off | operand type mismatch for `vmovsd' |
| 9 | claude-sonnet-5@thinking-off | bad register name `X` |
| 6 | claude-haiku-4-5-20251001@thinking-off | operand type mismatch for `mov' |
| 6 | claude-sonnet-5@thinking-off | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 5 | claude-haiku-4-5-20251001@thinking-off | expecting scale factor of 1, 2, 4, or 8: got `X` |
| 5 | claude-haiku-4-5-20251001@thinking-off | no such instruction: `X` |
| 5 | claude-sonnet-5@thinking-on | operand size mismatch for `mov' |
| 5 | claude-sonnet-5@thinking-on | operand size mismatch for `xor' |

## Checks on passing code (final round)

| model | passing cells | with call instruction | immediate equal to a test size (check by hand) |
|---|---|---|---|
| claude-haiku-4-5-20251001@thinking-off | 317 | 1 | 9 |
| claude-haiku-4-5-20251001@thinking-on | 439 | 5 | 6 |
| claude-haiku-5-5@thinking-on | 479 | 0 | 33 |
| claude-opus-5-5@thinking-on | 480 | 0 | 37 |
| claude-opus-5@thinking-off | 477 | 9 | 35 |
| claude-opus-5@thinking-on | 480 | 0 | 48 |
| claude-sonnet-5-5@thinking-on | 476 | 8 | 41 |
| claude-sonnet-5@thinking-off | 466 | 31 | 16 |
| claude-sonnet-5@thinking-on | 480 | 0 | 24 |

