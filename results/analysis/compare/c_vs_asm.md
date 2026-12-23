## Failure stages that exist only for C (share of cells, first try / any round)

| model | stage | first try | records, all rounds |
|---|---|---|---|
| Qwen3.8-27B@reasoning-none | forbidden | 0% | 0 |
| Qwen3.8-27B@reasoning-none | compile_fail | 0% | 3 |
| MiMo-V2.6-Pro-RL | forbidden | 0% | 0 |
| MiMo-V2.6-Pro-RL | compile_fail | 2% | 9 |
| DeepSeek-V4-Flash | forbidden | 0% | 0 |
| DeepSeek-V4-Flash | compile_fail | 22% | 110 |
| Kimi-K3 | forbidden | 0% | 0 |
| Kimi-K3 | compile_fail | 1% | 4 |
| Kimi-K3.1-Pro | forbidden | 0% | 0 |
| Kimi-K3.1-Pro | compile_fail | 0% | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | forbidden | 0% | 0 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | compile_fail | 0% | 0 |
| GLM-5.3-Flash | forbidden | 0% | 0 |
| GLM-5.3-Flash | compile_fail | 9% | 41 |

## Compiler errors in desc_viac, first error line (all rounds)

| model | records | first error |
|---|---|---|
| Qwen3.8-27B@reasoning-none | 2 | error: implicit declaration of function ‘malloc’ [-Wimplicit-function- |
| Qwen3.8-27B@reasoning-none | 1 | error: subscripted value is neither array nor pointer nor vector |
| MiMo-V2.6-Pro-RL | 3 | error: ‘size_t’ undeclared (first use in this function) |
| MiMo-V2.6-Pro-RL | 3 | error: unknown type name ‘size_t’ |
| MiMo-V2.6-Pro-RL | 1 | error: type defaults to ‘int’ in declaration of ‘D’ [-Wimplicit-int] |
| DeepSeek-V4-Flash | 107 | error: stray ‘`’ in program |
| DeepSeek-V4-Flash | 2 | error: implicit declaration of function ‘malloc’ [-Wimplicit-function- |
| DeepSeek-V4-Flash | 1 | error: expected ‘;’ before ‘typedef’ |
| Kimi-K3 | 3 | error: ‘size_t’ undeclared (first use in this function) |
| Kimi-K3 | 1 | error: ‘NULL’ undeclared (first use in this function) |
| GLM-5.3-Flash | 36 | error: ‘size_t’ undeclared (first use in this function) |
| GLM-5.3-Flash | 1 | error: ‘#pragma GCC optimize’ is not allowed inside functions |
| GLM-5.3-Flash | 1 | error: assignment of read-only location ‘*(a + (sizetype)((long unsign |

## Answers with an unclosed code block, re-scored offline with the block closed (first try)

| run | model | first tries | recorded as | re-scored |
|---|---|---|---|---|

## Pass rate, C - asm, as recorded (95% CI, bootstrap over kernels)

| model | level | cells | first try desc_full | first try desc_viac | C - asm | after repair desc_full | after repair desc_viac | C - asm |
|---|---|---|---|---|---|---|---|---|
| all | all | 3360 | 48% | 94% | +46 pts [+44, +49] | 76% | 100% | +24 pts [+21, +27] |
| Qwen3.8-27B@reasoning-none | all | 480 | 9% | 98% | +89 pts [+85, +94] | 34% | 99% | +65 pts [+56, +75] |
| MiMo-V2.6-Pro-RL | all | 480 | 66% | 97% | +31 pts [+26, +37] | 98% | 100% | +2 pts [+1, +4] |
| DeepSeek-V4-Flash | all | 480 | 20% | 76% | +56 pts [+49, +62] | 52% | 99% | +47 pts [+39, +55] |
| Kimi-K3 | all | 480 | 87% | 99% | +11 pts [+9, +14] | 100% | 100% | +0 pts [+0, +1] |
| Kimi-K3.1-Pro | all | 480 | 98% | 100% | +2 pts [+1, +3] | 100% | 100% | +0 pts [+0, +0] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | all | 480 | 21% | 99% | +78 pts [+72, +84] | 64% | 100% | +36 pts [+29, +44] |
| GLM-5.3-Flash | all | 480 | 32% | 89% | +57 pts [+50, +63] | 84% | 100% | +16 pts [+12, +21] |

## Pass rate, C - asm, unclosed code blocks re-scored (95% CI, bootstrap over kernels)

| model | level | cells | first try desc_full | first try desc_viac | C - asm | after repair desc_full | after repair desc_viac | C - asm |
|---|---|---|---|---|---|---|---|---|
| all | all | 3360 | 48% | 94% | +46 pts [+44, +49] | 76% | 100% | +24 pts [+21, +27] |
| Qwen3.8-27B@reasoning-none | all | 480 | 9% | 98% | +89 pts [+85, +94] | 34% | 99% | +65 pts [+56, +75] |
| MiMo-V2.6-Pro-RL | all | 480 | 66% | 97% | +31 pts [+26, +37] | 98% | 100% | +2 pts [+1, +4] |
| DeepSeek-V4-Flash | all | 480 | 20% | 76% | +56 pts [+49, +62] | 52% | 99% | +47 pts [+39, +55] |
| Kimi-K3 | all | 480 | 87% | 99% | +11 pts [+9, +14] | 100% | 100% | +0 pts [+0, +1] |
| Kimi-K3.1-Pro | all | 480 | 98% | 100% | +2 pts [+1, +3] | 100% | 100% | +0 pts [+0, +0] |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | all | 480 | 21% | 99% | +78 pts [+72, +84] | 64% | 100% | +36 pts [+29, +44] |
| GLM-5.3-Flash | all | 480 | 32% | 89% | +57 pts [+50, +63] | 84% | 100% | +16 pts [+12, +21] |

## Per kernel, all models (unclosed code blocks re-scored)

| kernel | cells | first try desc_full | first try desc_viac | after repair desc_full | after repair desc_viac |
|---|---|---|---|---|---|
| gemver | 140 | 36% | 86% | 66% | 100% |
| 2mm | 140 | 37% | 90% | 66% | 99% |
| gesummv | 140 | 39% | 97% | 62% | 100% |
| heat3d | 140 | 39% | 90% | 66% | 99% |
| syrk | 140 | 39% | 92% | 68% | 100% |
| trmm | 140 | 39% | 81% | 69% | 97% |
| 3mm | 140 | 40% | 94% | 64% | 100% |
| bicg | 140 | 41% | 92% | 75% | 100% |
| gemm | 140 | 44% | 84% | 77% | 100% |
| jacobi2d | 140 | 44% | 88% | 73% | 100% |
| mvt | 140 | 46% | 96% | 82% | 100% |
| atax | 140 | 47% | 94% | 77% | 100% |
| lower_bound | 140 | 48% | 97% | 69% | 100% |
| sort8 | 140 | 49% | 89% | 70% | 98% |
| popcount | 140 | 50% | 98% | 84% | 100% |
| prefix_sum | 140 | 50% | 99% | 81% | 100% |
| jacobi1d | 140 | 51% | 94% | 81% | 99% |
| dot | 140 | 53% | 100% | 79% | 100% |
| trmv | 140 | 53% | 98% | 81% | 100% |
| scal | 140 | 54% | 100% | 86% | 100% |
| spmv | 140 | 55% | 99% | 81% | 100% |
| nrm2 | 140 | 59% | 99% | 88% | 100% |
| axpy | 140 | 63% | 99% | 88% | 100% |
| histogram | 140 | 66% | 99% | 89% | 100% |

## Cells that fail after repair (unclosed code blocks re-scored)

| model | run | cells | kernels (top 5) | final stage |
|---|---|---|---|---|
| Qwen3.8-27B@reasoning-none | desc_full | 317 | 3mm 20, gemver 19, gesummv 19, heat3d 19, jacobi2d 19 | assemble_fail 119, crash 99, wrong 95, link_fail 2, timeout 1, incomplete 1 |
| Qwen3.8-27B@reasoning-none | desc_viac | 3 | jacobi1d 2, sort8 1 | wrong 3 |
| MiMo-V2.6-Pro-RL | desc_full | 10 | scal 4, dot 2, 2mm 1, 3mm 1, gemm 1 | crash 6, wrong 4 |
| MiMo-V2.6-Pro-RL | desc_viac | 0 | - | - |
| DeepSeek-V4-Flash | desc_full | 231 | 3mm 18, gemver 17, heat3d 17, gesummv 15, 2mm 14 | wrong 115, crash 79, assemble_fail 37 |
| DeepSeek-V4-Flash | desc_viac | 6 | trmm 3, sort8 2, 2mm 1 | wrong 5, compile_fail 1 |
| Kimi-K3 | desc_full | 1 | dot 1 | wrong 1 |
| Kimi-K3 | desc_viac | 0 | - | - |
| Kimi-K3.1-Pro | desc_full | 0 | - | - |
| Kimi-K3.1-Pro | desc_viac | 0 | - | - |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_full | 173 | lower_bound 13, syrk 13, trmm 13, 3mm 11, gesummv 11 | wrong 106, crash 50, assemble_fail 15, incomplete 2 |
| NVIDIA-Nemotron-3-Ultra-550B-A55B | desc_viac | 0 | - | - |
| GLM-5.3-Flash | desc_full | 78 | prefix_sum 10, gesummv 8, atax 6, syrk 5, trmv 5 | wrong 62, crash 14, assemble_fail 2 |
| GLM-5.3-Flash | desc_viac | 2 | heat3d 1, trmm 1 | wrong 2 |

Cells solved in desc_full but not in desc_viac: 4 (Qwen3.8-27B@reasoning-none jacobi1d L3 rep0, Qwen3.8-27B@reasoning-none jacobi1d L3 rep3, DeepSeek-V4-Flash trmm L1 rep2, GLM-5.3-Flash trmm L2 rep0)

## Per level, all models (unclosed code blocks re-scored)

| model | level | cells | first try desc_full | first try desc_viac | C - asm | after repair desc_full | after repair desc_viac | C - asm |
|---|---|---|---|---|---|---|---|---|
| all | L0 | 840 | 49% | 95% | +46 pts [+43, +50] | 79% | 100% | +21 pts [+18, +24] |
| all | L1 | 840 | 47% | 95% | +48 pts [+45, +51] | 76% | 100% | +24 pts [+20, +28] |
| all | L2 | 840 | 47% | 93% | +47 pts [+43, +50] | 73% | 99% | +26 pts [+23, +30] |
| all | L3 | 840 | 48% | 93% | +45 pts [+42, +48] | 75% | 100% | +24 pts [+20, +28] |

