# Hardware counters against -O3, and the BLAS-3 explanation

Session 20261207T115428: supercomp01a.r-ccs27.riken.jp core 20 (node 1), AMD EPYC 7302 16-Core Processor, microcode 0x830107c, kernel 6.12.0-264.22.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5), clang version 21.1.8 (RESF 21.1.8-1.el10), THP [always] madvise never, boost 1, governor performance; L3 PMU on cpu 20, Data Fabric on cpu 16, DRAM channels of counted [0, 1, 2, 3] x scale 2.000 (calibration with a dot stream: {'df0': 525533, 'df1': 525559, 'df2': 525673, 'df3': 525653, 'df4': 525450, 'df5': 525417, 'df6': 525371, 'df7': 525339}).

577 usable measurements; excluded or flagged: {('ok', False, True): 1} (status, multiplexed, contended; contended rows are kept only after the 5th try, as in perf_run.py).

Events (Zen 2, PPR family 17h model 31h). Core, user mode, this thread: cycles, instructions, branch misses (generic), L1D read misses (generic L1-dcache-load-misses), L2 demand data misses (0x64/0x08), L2 prefetches hitting L2 (0x70) / missing L2 and hitting L3 (0x71) / missing L3 (0x72), retired FP ops (0x03/0xff, merged pair), demand L1D fills from L2 / L3 / DRAM (0x43/0x01, 0x02, 0x48), L1 hardware-prefetch fills from DRAM (0x5a/0x48). Uncore, all modes: L3 lookups and misses of the core's CCX (amd_l3 0x04/0xff, 0x04/0x01; the other three CPUs of the CCX are idle, which perf_run's busy check enforces), and the Data Fabric DRAM-channel data beats (64 B, amd_df 0x07+0x40c, umask 0x38; socket-wide, reads and writes); supercomp01a interleaves memory over all 8 channels, so 4 are counted (the DF has 4 counters) and scaled by their calibrated share. Three event groups, one process each, 2 repetitions in random order; values are the median over the samples of a process, then over processes. Not available on Zen 2 per process: L3 misses by core (only per CCX), DRAM bandwidth by core (only per channel).

L2 misses = L3 lookups of the CCX (demand + prefetch). DRAM = Data Fabric bytes of the node's channels per call; GB/s from the mean time per call. Work unit: flop (2 per FMA, standard count of the reference) or element for sort8.

## Counters per unit of work, small size

| kernel | program | speedup vs gcc -O3 | instr/unit | IPC | branch miss/unit | L1D miss/unit | L2 miss/unit | L3 miss/unit | DRAM B/unit | DRAM GB/s | FP ops/flop | rep spread |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | MiMo-V2.6-Pro-RL | 11.30 | 0.468 | 4.27 | 5.19e-05 | 0.0165 | 2.31e-04 | 3.43e-05 | 4.19e-03 | 0.122 | 1.01 | 0.3% |
| 2mm | gcc -O3 | 1.00 | 4.09 | 3.36 | 1.18e-04 | 0.05 | 4.62e-04 | 4.19e-05 | 0.0141 | 0.037 | 1.21 | 0.0% |
| 2mm | clang -O3 | 0.64 | 3.57 | 1.88 | 3.75e-03 | 0.0567 | 4.97e-04 | 4.55e-05 | 0.0208 | 0.035 | 1.21 | 0.3% |
| 2mm | OpenBLAS | 13.28 | 0.306 | 3.3 | 2.49e-05 | 0.0134 | 4.82e-04 | 2.07e-05 | 6.73e-03 | 0.234 | 1.01 | 0.4% |
| 3mm | MiMo-V2.6-Pro-RL | 11.75 | 0.463 | 4.49 | 5.32e-05 | 0.0163 | 5.94e-04 | 2.55e-05 | 2.70e-03 | 0.0848 | 1 | 0.8% |
| 3mm | gcc -O3 | 1.00 | 4.09 | 3.45 | 1.17e-04 | 0.0544 | 1.10e-03 | 2.83e-05 | 0.0126 | 0.0342 | 1 | 0.0% |
| 3mm | clang -O3 | 0.63 | 3.57 | 1.93 | 2.55e-03 | 0.0541 | 1.17e-03 | 3.47e-05 | 0.0188 | 0.0326 | 1 | 0.6% |
| 3mm | OpenBLAS | 13.05 | 0.296 | 3.2 | 2.96e-05 | 0.0139 | 1.42e-03 | 2.80e-05 | 0.0121 | 0.422 | 1.01 | 0.2% |
| gemm | MiMo-V2.6-Pro-RL | 1.81 | 0.466 | 4.24 | 1.80e-05 | 9.31e-03 | 3.17e-04 | 2.82e-05 | 2.96e-03 | 0.0867 | 1.02 | 0.2% |
| gemm | gcc -O3 | 1.00 | 0.895 | 4.54 | 7.64e-05 | 0.0624 | 1.45e-04 | 2.53e-05 | 3.72e-03 | 0.0581 | 1.01 | 2.4% |
| gemm | clang -O3 | 0.95 | 0.552 | 2.65 | 6.57e-05 | 0.0624 | 2.81e-04 | 2.47e-05 | 3.82e-03 | 0.0585 | 1.02 | 0.1% |
| gemm | OpenBLAS | 2.43 | 0.289 | 3.54 | 1.34e-05 | 0.0113 | 8.38e-04 | 1.57e-05 | 7.32e-03 | 0.287 | 1.01 | 0.3% |
| syrk | MiMo-V2.6-Pro-RL | 3.09 | 0.548 | 3.56 | 2.05e-04 | 0.044 | 1.18e-04 | 3.29e-05 | 3.61e-03 | 0.0751 | 1.07 | 0.0% |
| syrk | gcc -O3 | 1.00 | 1.96 | 4.14 | 1.82e-04 | 0.044 | 1.45e-04 | 5.71e-05 | 9.41e-03 | 0.0633 | 1.03 | 0.1% |
| syrk | clang -O3 | 0.44 | 4.16 | 3.82 | 1.09e-03 | 0.0469 | 1.67e-04 | 6.91e-05 | 0.014 | 0.0413 | 1.51 | 0.0% |
| syrk | OpenBLAS | 4.09 | 0.366 | 3.13 | 2.95e-05 | 0.0151 | 3.51e-04 | 3.19e-05 | 4.13e-03 | 0.114 | 1.09 | 0.2% |
| trmm | MiMo-V2.6-Pro-RL | 10.87 | 0.277 | 2.39 | 3.37e-04 | 0.0197 | 7.34e-05 | 4.36e-05 | 4.52e-03 | 0.126 | 1.01 | 0.1% |
| trmm | gcc -O3 | 1.00 | 4.66 | 3.78 | 1.68e-03 | 0.105 | 1.84e-04 | 5.53e-05 | 0.0148 | 0.0386 | 1.01 | 0.1% |
| trmm | clang -O3 | 0.68 | 3.62 | 1.98 | 1.70e-03 | 0.118 | 3.30e-04 | 5.34e-05 | 0.0199 | 0.0349 | 1.01 | 0.1% |
| trmm | OpenBLAS | 9.63 | 0.395 | 3.02 | 1.26e-04 | 0.0175 | 7.84e-04 | 4.85e-05 | 4.63e-03 | 0.114 | 1.12 | 0.2% |
| bicg | MiMo-V2.6-Pro-RL | 20.21 | 0.52 | 3.48 | 3.68e-05 | 0.0327 | 4.63e-05 | 4.47e-05 | 5.00e-03 | 0.108 | 1.03 | 0.1% |
| bicg | gcc -O3 | 1.00 | 2.78 | 0.924 | 2.22e-03 | 0.033 | 8.92e-04 | 7.69e-04 | 0.0856 | 0.0912 | 1 | 0.0% |
| bicg | clang -O3 | 1.01 | 2.77 | 0.928 | 2.22e-03 | 0.033 | 8.22e-04 | 7.43e-04 | 0.0836 | 0.0898 | 1 | 0.0% |
| bicg | OpenBLAS | 16.58 | 0.43 | 2.37 | 7.76e-05 | 0.0679 | 8.59e-05 | 6.50e-05 | 6.63e-03 | 0.118 | 1.07 | 0.3% |
| dot | MiMo-V2.6-Pro-RL | 5.93 | 0.754 | 2.96 | 1.08e-04 | 0.126 | 1.22e-04 | 1.14e-04 | 9.04e-03 | 0.114 | 1 | 0.0% |
| dot | gcc -O3 | 1.00 | 1.51 | 1 | 2.09e-04 | 0.126 | 4.14e-04 | 3.53e-04 | 0.0426 | 0.0913 | 1 | 0.0% |
| dot | clang -O3 | 0.60 | 2.51 | 1 | 3.20e-04 | 0.126 | 8.39e-04 | 7.32e-04 | 0.0725 | 0.0932 | 1 | 0.0% |
| dot | OpenBLAS | 5.91 | 0.352 | 1.38 | 1.11e-04 | 0.126 | 1.59e-04 | 1.25e-04 | 0.0105 | 0.134 | 1 | 0.0% |
| sort8 | MiMo-V2.6-Pro-RL | 21.68 | 4.19 | 2.08 | 2.08e-03 | 0.129 | 5.07e-03 | 5.07e-03 | 0.401 | 0.675 | 6.10e-04 | 0.0% |
| sort8 | gcc -O3 | 1.00 | 29.7 | 0.715 | 1.12 | 0.129 | 6.04e-03 | 5.86e-03 | 0.729 | 0.0562 | 6.10e-04 | 0.6% |
| sort8 | clang -O3 | 6.03 | 11.4 | 1.63 | 0.0345 | 0.128 | 6.04e-03 | 5.98e-03 | 0.475 | 0.208 | 6.10e-04 | 2.2% |

## Counters per unit of work, large size

| kernel | program | speedup vs gcc -O3 | instr/unit | IPC | branch miss/unit | L1D miss/unit | L2 miss/unit | L3 miss/unit | DRAM B/unit | DRAM GB/s | FP ops/flop | rep spread |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2mm | MiMo-V2.6-Pro-RL | 11.26 | 0.458 | 3.38 | 2.05e-05 | 0.0342 | 0.0172 | 2.27e-04 | 0.0238 | 0.563 | 1 | 0.4% |
| 2mm | gcc -O3 | 1.00 | 4.01 | 2.62 | 6.25e-04 | 0.566 | 0.0705 | 2.28e-04 | 0.0533 | 0.112 | 1.23 | 0.0% |
| 2mm | clang -O3 | 0.62 | 3.51 | 1.42 | 6.25e-04 | 0.567 | 0.0677 | 2.31e-04 | 0.0432 | 0.0561 | 1.23 | 0.0% |
| 2mm | OpenBLAS | 21.45 | 0.243 | 3.4 | 3.21e-06 | 0.0133 | 6.16e-03 | 2.28e-04 | 0.0217 | 0.977 | 1 | 0.3% |
| 3mm | MiMo-V2.6-Pro-RL | 12.32 | 0.467 | 3.72 | 2.52e-05 | 0.0263 | 0.0173 | 2.28e-04 | 0.024 | 0.615 | 1 | 0.3% |
| 3mm | gcc -O3 | 1.00 | 4.01 | 2.6 | 7.22e-04 | 0.534 | 0.0707 | 2.35e-04 | 0.0418 | 0.0868 | 1 | 0.0% |
| 3mm | clang -O3 | 0.63 | 3.51 | 1.43 | 7.22e-04 | 0.536 | 0.0856 | 2.39e-04 | 0.0474 | 0.0619 | 1 | 0.1% |
| 3mm | OpenBLAS | 21.37 | 0.243 | 3.37 | 3.63e-06 | 0.0127 | 6.08e-03 | 2.60e-04 | 0.025 | 1.11 | 1 | 0.5% |
| gemm | MiMo-V2.6-Pro-RL | 2.01 | 0.456 | 3.78 | 1.79e-05 | 0.0321 | 8.58e-03 | 1.77e-04 | 0.0214 | 0.567 | 1 | 0.2% |
| gemm | gcc -O3 | 1.00 | 0.764 | 3.16 | 4.56e-04 | 0.0648 | 0.0632 | 1.68e-04 | 0.0194 | 0.258 | 1 | 0.1% |
| gemm | clang -O3 | 1.08 | 0.485 | 2.15 | 7.19e-06 | 0.0647 | 0.0635 | 1.67e-04 | 0.0193 | 0.274 | 1 | 0.2% |
| gemm | OpenBLAS | 3.42 | 0.243 | 3.44 | 2.75e-06 | 0.0127 | 5.32e-03 | 2.34e-04 | 0.0221 | 1 | 1 | 0.1% |
| syrk | MiMo-V2.6-Pro-RL | 5.55 | 0.46 | 2.46 | 1.28e-04 | 0.0765 | 0.0631 | 1.55e-04 | 0.0169 | 0.288 | 1.01 | 0.5% |
| syrk | gcc -O3 | 1.00 | 1.42 | 1.37 | 5.96e-04 | 0.479 | 0.0665 | 1.73e-04 | 0.0307 | 0.0949 | 1 | 0.1% |
| syrk | clang -O3 | 0.86 | 4.01 | 3.32 | 7.72e-04 | 0.491 | 0.0693 | 1.75e-04 | 0.033 | 0.0876 | 1.5 | 0.0% |
| syrk | OpenBLAS | 12.00 | 0.267 | 3.09 | 4.52e-06 | 0.0111 | 7.18e-03 | 2.27e-04 | 0.0211 | 0.785 | 1.01 | 0.1% |
| trmm | MiMo-V2.6-Pro-RL | 10.44 | 0.239 | 1.29 | 2.70e-05 | 0.0879 | 0.0103 | 1.32e-04 | 0.0184 | 0.316 | 1 | 0.1% |
| trmm | gcc -O3 | 1.00 | 4.51 | 2.32 | 7.78e-04 | 0.932 | 0.0691 | 1.13e-04 | 0.0277 | 0.0457 | 1 | 0.2% |
| trmm | clang -O3 | 0.79 | 3.51 | 1.43 | 7.78e-04 | 0.936 | 0.069 | 1.12e-04 | 0.0326 | 0.0426 | 1 | 0.0% |
| trmm | OpenBLAS | 24.85 | 0.254 | 3.25 | 2.11e-05 | 0.0126 | 6.81e-03 | 1.76e-04 | 0.0191 | 0.785 | 1.01 | 0.2% |
| bicg | MiMo-V2.6-Pro-RL | 7.66 | 0.424 | 1 | 6.00e-05 | 0.0946 | 0.0324 | 0.0313 | 2.01 | 15.1 | 1 | 0.9% |
| bicg | gcc -O3 | 1.00 | 2.75 | 0.846 | 6.09e-05 | 0.0942 | 0.0332 | 0.0314 | 2.04 | 2.01 | 1 | 0.0% |
| bicg | clang -O3 | 1.00 | 2.75 | 0.846 | 6.09e-05 | 0.0942 | 0.0333 | 0.0314 | 2.05 | 2.02 | 1 | 0.3% |
| bicg | OpenBLAS | 5.82 | 0.34 | 0.616 | 6.17e-05 | 0.0797 | 0.0718 | 0.0689 | 4.41 | 25.3 | 1.06 | 0.3% |
| dot | MiMo-V2.6-Pro-RL | 1.46 | 0.75 | 0.692 | 9.09e-07 | 0.125 | 0.129 | 0.125 | 8.02 | 23.3 | 1 | 1.2% |
| dot | gcc -O3 | 1.00 | 1.5 | 0.937 | 1.15e-06 | 0.125 | 0.131 | 0.125 | 8.02 | 16 | 1 | 0.4% |
| dot | clang -O3 | 0.60 | 2.5 | 0.933 | 1.45e-06 | 0.125 | 0.131 | 0.125 | 8.03 | 9.64 | 1 | 0.7% |
| dot | OpenBLAS | 1.37 | 0.344 | 0.296 | 1.01e-06 | 0.125 | 0.129 | 0.125 | 8.02 | 21.9 | 1 | 0.8% |
| sort8 | MiMo-V2.6-Pro-RL | 18.22 | 4.13 | 1.75 | 1.88e-06 | 0.125 | 0.128 | 0.125 | 15 | 20.5 | 2.98e-07 | 0.2% |
| sort8 | gcc -O3 | 1.00 | 29.7 | 0.692 | 1.16 | 0.125 | 0.139 | 0.126 | 15.5 | 1.16 | 2.98e-07 | 0.5% |
| sort8 | clang -O3 | 1.94 | 11.4 | 0.515 | 0.9 | 0.125 | 0.133 | 0.126 | 15.3 | 2.22 | 2.98e-07 | 0.0% |

## Best and median LLM answers against gcc -O3 and clang -O3 (geomean over the 8 kernels)

instruction factor = compiler instructions / LLM instructions; IPC factor = LLM IPC / compiler IPC; miss ratios LLM / compiler per call ((x + 1) / (y + 1)).

| vs | model (answer) | size | kernels | speedup | instruction factor | IPC factor | branch misses | L1D misses | L2 misses | L3 misses | DRAM bytes |
|---|---|---|---|---|---|---|---|---|---|---|---|
| gcc -O3 | Claude Opus 5 (best) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5 (best) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5.5 (best) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5.5 (best) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3 (best) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3 (best) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3.1-Pro (best) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3.1-Pro (best) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | MiMo-V2.6-Pro-RL (best) | small | 8 | 8.23 | 5.36 | 1.51 | 0.155 | 0.478 | 0.508 | 0.57 | 0.282 |
| gcc -O3 | MiMo-V2.6-Pro-RL (best) | large | 8 | 6.52 | 5.36 | 1.22 | 0.0285 | 0.262 | 0.423 | 1.01 | 0.748 |
| gcc -O3 | Claude Opus 5 (median) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5 (median) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5.5 (median) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Claude Opus 5.5 (median) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3 (median) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3 (median) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3.1-Pro (median) | small | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | Kimi-K3.1-Pro (median) | large | 0 | - | - | - | - | - | - | - | - |
| gcc -O3 | MiMo-V2.6-Pro-RL (median) | small | 8 | 5.13 | 3.07 | 1.66 | 0.211 | 0.905 | 0.537 | 0.593 | 0.322 |
| gcc -O3 | MiMo-V2.6-Pro-RL (median) | large | 8 | 4.44 | 3.13 | 1.42 | 0.121 | 0.333 | 0.944 | 0.982 | 0.725 |
| clang -O3 | Claude Opus 5 (best) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5 (best) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5.5 (best) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5.5 (best) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3 (best) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3 (best) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3.1-Pro (best) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3.1-Pro (best) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | MiMo-V2.6-Pro-RL (best) | small | 8 | 9.21 | 4.91 | 1.85 | 0.0824 | 0.461 | 0.392 | 0.5 | 0.232 |
| clang -O3 | MiMo-V2.6-Pro-RL (best) | large | 8 | 7.49 | 5.11 | 1.47 | 0.0466 | 0.261 | 0.414 | 1 | 0.736 |
| clang -O3 | Claude Opus 5 (median) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5 (median) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5.5 (median) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Claude Opus 5.5 (median) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3 (median) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3 (median) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3.1-Pro (median) | small | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | Kimi-K3.1-Pro (median) | large | 0 | - | - | - | - | - | - | - | - |
| clang -O3 | MiMo-V2.6-Pro-RL (median) | small | 8 | 5.75 | 2.81 | 2.03 | 0.112 | 0.872 | 0.414 | 0.52 | 0.264 |
| clang -O3 | MiMo-V2.6-Pro-RL (median) | large | 8 | 5.09 | 2.98 | 1.71 | 0.198 | 0.332 | 0.926 | 0.979 | 0.713 |

## BLAS-3 at the large size: misses per flop and bandwidth, LLM vs OpenBLAS

Per 1000 flop. L2 = L3 lookups (all L2 misses incl. prefetch); L3->L2 GB/s = 64 B x L3 lookups / time.

| kernel | program | speed vs OpenBLAS | GFLOP/s | IPC | instr/kflop | L1D miss/kflop | L2 miss/kflop | L3 miss/kflop | DRAM B/flop | L3->L2 GB/s | DRAM GB/s |
|---|---|---|---|---|---|---|---|---|---|---|---|
| gemm | MiMo-V2.6-Pro-RL (best) | 0.59 | 26.6 | 3.78 | 456 | 32.1 | 8.58 | 0.177 | 0.0214 | 14.6 | 0.567 |
| gemm | MiMo-V2.6-Pro-RL (median) | 0.31 | 14.1 | 3.6 | 822 | 64.7 | 63.5 | 0.168 | 0.0191 | 57.5 | 0.271 |
| gemm | gcc -O3 | 0.29 | 13.3 | 3.16 | 764 | 64.8 | 63.2 | 0.168 | 0.0194 | 53.7 | 0.258 |
| gemm | OpenBLAS | 1.00 | 45.4 | 3.44 | 243 | 12.7 | 5.32 | 0.234 | 0.0221 | 15.5 | 1 |
| 2mm | MiMo-V2.6-Pro-RL (best) | 0.53 | 23.6 | 3.38 | 458 | 34.2 | 17.2 | 0.227 | 0.0238 | 26 | 0.563 |
| 2mm | MiMo-V2.6-Pro-RL (median) | 0.25 | 11.4 | 4.32 | 1.22e+03 | 64.7 | 62.3 | 0.22 | 0.0223 | 45.4 | 0.255 |
| 2mm | gcc -O3 | 0.05 | 2.1 | 2.62 | 4.01e+03 | 566 | 70.5 | 0.228 | 0.0533 | 9.45 | 0.112 |
| 2mm | OpenBLAS | 1.00 | 45 | 3.4 | 243 | 13.3 | 6.16 | 0.228 | 0.0217 | 17.7 | 0.977 |
| 3mm | MiMo-V2.6-Pro-RL (best) | 0.58 | 25.6 | 3.72 | 467 | 26.3 | 17.3 | 0.228 | 0.024 | 28.3 | 0.615 |
| 3mm | MiMo-V2.6-Pro-RL (median) | 0.34 | 15.3 | 2.72 | 575 | 74.9 | 66 | 0.227 | 0.0242 | 64.6 | 0.369 |
| 3mm | gcc -O3 | 0.05 | 2.07 | 2.6 | 4.01e+03 | 534 | 70.7 | 0.235 | 0.0418 | 9.39 | 0.0868 |
| 3mm | OpenBLAS | 1.00 | 44.3 | 3.37 | 243 | 12.7 | 6.08 | 0.26 | 0.025 | 17.3 | 1.11 |
| syrk | MiMo-V2.6-Pro-RL (best) | 0.46 | 17.2 | 2.46 | 460 | 76.5 | 63.1 | 0.155 | 0.0169 | 69.3 | 0.288 |
| syrk | MiMo-V2.6-Pro-RL (median) | 0.41 | 15.2 | 3.29 | 700 | 64.3 | 62.1 | 0.157 | 0.0168 | 60.4 | 0.255 |
| syrk | gcc -O3 | 0.08 | 3.09 | 1.37 | 1.42e+03 | 479 | 66.5 | 0.173 | 0.0307 | 13.2 | 0.0949 |
| syrk | OpenBLAS | 1.00 | 37.1 | 3.09 | 267 | 11.1 | 7.18 | 0.227 | 0.0211 | 17.1 | 0.785 |
| trmm | MiMo-V2.6-Pro-RL (best) | 0.42 | 17.2 | 1.29 | 239 | 87.9 | 10.3 | 0.132 | 0.0184 | 11.4 | 0.316 |
| trmm | MiMo-V2.6-Pro-RL (median) | 0.31 | 12.8 | 2.76 | 694 | 66.1 | 63.3 | 0.117 | 0.0171 | 51.9 | 0.219 |
| trmm | gcc -O3 | 0.04 | 1.65 | 2.32 | 4.51e+03 | 932 | 69.1 | 0.113 | 0.0277 | 7.28 | 0.0457 |
| trmm | OpenBLAS | 1.00 | 41.1 | 3.25 | 254 | 12.6 | 6.81 | 0.176 | 0.0191 | 17.9 | 0.785 |

Geomean over the BLAS-3 kernels, LLM / OpenBLAS (> 1: more than OpenBLAS; speed < 1: slower).

| model | answer | kernels | speed | instructions | IPC | L1D misses | L2 misses | L3 misses | DRAM bytes |
|---|---|---|---|---|---|---|---|---|---|
| Claude Opus 5 | best | 0 | - | - | - | - | - | - | - |
| Claude Opus 5 | median | 0 | - | - | - | - | - | - | - |
| Claude Opus 5.5 | best | 0 | - | - | - | - | - | - | - |
| Claude Opus 5.5 | median | 0 | - | - | - | - | - | - | - |
| Kimi-K3 | best | 0 | - | - | - | - | - | - | - |
| Kimi-K3 | median | 0 | - | - | - | - | - | - | - |
| Kimi-K3.1-Pro | best | 0 | - | - | - | - | - | - | - |
| Kimi-K3.1-Pro | median | 0 | - | - | - | - | - | - | - |
| MiMo-V2.6-Pro-RL | best | 5 | 0.51 | 1.62 | 0.824 | 3.65 | 2.79 | 0.806 | 0.954 |
| MiMo-V2.6-Pro-RL | median | 5 | 0.322 | 3.1 | 0.995 | 5.36 | 10.1 | 0.775 | 0.907 |

