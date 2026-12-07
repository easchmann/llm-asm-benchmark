# Counter table against the paper

55 rows in the paper, 55 in this run, 55 in both; missing here: []; only here: []

| column | cells | median |rel. diff| | 90th percentile | max | beyond 10% |
|---|---|---|---|---|---|
| speed | 55 | 0.3% | 1.4% | 3.1% | 0 |
| instr. | 55 | 0.0% | 0.0% | 0.0% | 0 |
| IPC | 55 | 0.5% | 1.7% | 4.7% | 0 |
| br. miss | 55 | 0.1% | 7.6% | 51.2% | 5 |
| L1D miss | 55 | 0.0% | 0.5% | 4.9% | 0 |
| L2 miss | 55 | 0.3% | 1.2% | 2.2% | 0 |
| L3 miss | 55 | 0.0% | 2.1% | 37.4% | 2 |
| DRAM B | 55 | 1.8% | 12.3% | 20.8% | 12 |

| kernel | program | column | this run | paper | rel. diff |
|---|---|---|---|---|---|
| gemm | clang -O3 | br. miss | 7.91e-06 | 1.62e-05 | 51% |
| trmm | Kimi-K3.1-Pro | L3 miss | 0.000127 | 9.24e-05 | 37% |
| sort8 | Kimi-K3 | br. miss | 2.5e-06 | 3.31e-06 | 24% |
| trmm | Claude Opus 5.5 | DRAM B | 0.0171 | 0.0216 | 21% |
| trmm | clang -O3 | DRAM B | 0.0314 | 0.0395 | 21% |
| sort8 | Claude Opus 5.5 | br. miss | 2.5e-06 | 3.07e-06 | 19% |
| gemm | gcc -O3 | DRAM B | 0.0188 | 0.0224 | 16% |
| gemm | Claude Opus 5.5 | DRAM B | 0.0186 | 0.0219 | 15% |
| sort8 | Claude Opus 5 | br. miss | 1.82e-06 | 2.12e-06 | 14% |
| 3mm | gcc -O3 | DRAM B | 0.0409 | 0.0469 | 13% |
| 2mm | Kimi-K3 | DRAM B | 0.0324 | 0.037 | 12% |
| gemm | clang -O3 | DRAM B | 0.0192 | 0.0219 | 12% |
| 3mm | clang -O3 | DRAM B | 0.0445 | 0.0506 | 12% |
| 3mm | Kimi-K3.1-Pro | DRAM B | 0.035 | 0.0397 | 12% |
| 2mm | OpenBLAS | br. miss | 3.36e-06 | 3.01e-06 | 12% |
| syrk | gcc -O3 | DRAM B | 0.0299 | 0.0337 | 11% |
| syrk | clang -O3 | DRAM B | 0.0319 | 0.0356 | 10% |
| trmm | Kimi-K3 | DRAM B | 0.0216 | 0.0241 | 10% |
| trmm | clang -O3 | L3 miss | 0.000142 | 0.000129 | 10% |
