# Passing programs the main timings never collected

Session 20261204T122224: supercomp01a.r-ccs27.riken.jp core 20, kernel 6.12.0-264.21.1.el10_3.x86_64, gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5), clang version 21.1.8 (RESF 21.1.8-1.el10), microcode 0x830107c, boost 1, governor performance

| run | cell | kernel | small | large | small ms | large ms | speed over gcc -O2 small / large | over gcc -O3 small / large |
|---|---|---|---|---|---|---|---|---|
| desc_thinking | sort8__L0__zai-org_GLM-5.3-Flash@reasoning-none__rep0.r0 | sort8 | ok | ok | 0.01403 | 30.42 | 7.32 / 7.27 | 7.32 / 7.27 |
| desc_thinking | trmm__L0__zai-org_GLM-5.3-Flash@reasoning-none__rep4.r2 | trmm | ok | ok | 0.046 | 144.8 | 8.40 / 7.84 | 8.37 / 7.85 |
| desc_thinking | trmm__L1__zai-org_GLM-5.3-Flash@reasoning-none__rep4.r0 | trmm | ok | ok | 0.04362 | 146.3 | 8.85 / 7.76 | 8.82 / 7.77 |
| desc_thinking | trmm__L3__zai-org_GLM-5.3-Flash@reasoning-none__rep4.r1 | trmm | ok | ok | 0.04329 | 145.5 | 8.92 / 7.80 | 8.89 / 7.82 |

4 programs, 4 timed ok at both sizes.

## Timed passing programs

| set | main timings | with the programs of this session |
|---|---|---|
| textbook (assembly cells of desc_claude, desc_full, desc_thinking without the desc_thinking cells that repeat a desc_full variant) | 8201 | 8205 |

All passing asm cells of the three textbook runs, duplicates included: 8860.
