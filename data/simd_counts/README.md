# Dynamic SIMD label

Written 2026-12-04 13:26 JST on supercomp02a before any per-model result existed. The definitions below are fixed. Changes after
this point are recorded in the section "Changes after the first run".

## Definitions

- **Compute instruction.** Floating-point arithmetic (add, sub, mul, div, sqrt, rsqrt, rcp, FMA, min/max, round, compares,
  horizontal add/sub, dot product), integer arithmetic, logic, shifts, compares and min/max, and blends. Packed = an instruction
  on XMM/YMM/ZMM registers that operates on all lanes; scalar = `*ss`/`*sd` (and `comis*`).
  General-purpose integer arithmetic/logic/compare/`cmov` instructions count as scalar compute only for kernels whose data are
  integers: `histogram, lower_bound, popcount, prefix_sum, sort8` (derived from `harness/kernels/*/bench.c`: these use only `larr`, no `darr`;
  `spmv` also has integer index arrays but its data are doubles, so it counts as a floating-point kernel).
  In the floating-point kernels general-purpose instructions are address arithmetic and loop control and are not counted.
- **Not counted.** Loads, stores, register moves (`mov*`, `vmov*`), broadcasts, shuffles and permutes (`pshuf*`, `vperm*`,
  `unpck*`, `pack*`, `palignr`, `vinsert*`, `vextract*`), conversions (`cvt*`), `pmovmskb`/`movmsk*`, `vzeroupper`, zeroing idioms
  (`xorps/xorpd/pxor/psub*/pandn` with identical registers, `xor r,r`, `sub r,r`), the all-ones idiom (`pcmpeq*`/`pcmpgt*` with
  identical registers), `lea`, branches, calls/returns, push/pop, `add/sub` on `%rsp`. In integer kernels also the
  `cmp/test/inc/dec/add/sub` that only feed a loop's backward branch: the last flag-setting instruction before a conditional
  jump whose target is lower than the jump (looking back at most 8 instructions, not past a branch, call, `cmov`, `set*`,
  `adc`, `sbb`), and `add/sub/inc/dec` in the same stretch whose destination register is read by that instruction (the
  induction update). Everything is one table in `scripts/time/simd_label.py` (`VECTOR_TABLE`, `GPR_COMPUTE`, `INTEGER_KERNELS`).
- **Dynamic packed share.** packed / (packed + scalar) compute instructions, each weighted by its execution count from callgrind,
  over the requested function only: callees that live in the answer's own object are inside, libc, the driver
  and the reference are not (the collection mechanism is described under "Changes after the first run"). Only instructions inside the text sections of the answer's object file in the linked executable count
  (`outside` in `counts.jsonl` records collected instructions elsewhere). A program with no executed compute instruction has no share
  and is not vectorised.
- **Vectorised.** Dynamic packed share >= 0.5. The share itself and the widest register of a packed compute instruction that executed
  at least once (`width`: 128, 256 or 512) are recorded as well.
- **Static label (for comparison).** `simd_profile()` of `scripts/analyze/desc_perf.py`, unchanged: vectorised = at least one packed arithmetic
  instruction anywhere in the object file (`packed > 0`).

## Opcode table (vector instructions)

Matched on the mnemonic without the leading `v` of VEX forms, on instructions with an XMM/YMM/ZMM operand (or a VEX mnemonic).

| mnemonic (regex, anchored) | kind |
|---|---|
| `(add|sub|mul|div|sqrt|rsqrt|rcp|max|min|round)(ps|pd|ss|sd)` | by suffix: ps/pd packed, ss/sd scalar |
| `(hadd|hsub|addsub|subadd|dp)(ps|pd)` | packed |
| `cmp[a-z_]*(ps|pd|ss|sd)` | by suffix: ps/pd packed, ss/sd scalar |
| `f(n?m)(add|sub)(132|213|231)(ps|pd|ss|sd)` | by suffix: ps/pd packed, ss/sd scalar |
| `fm(addsub|subadd)(132|213|231)(ps|pd)` | packed |
| `u?comis(s|d)` | scalar |
| `(and|andn|or|xor)(ps|pd)` | packed |
| `(blend|blendv)(ps|pd)` | packed |
| `pblend(vb|w|d)` | packed |
| `p(add|sub)(b|w|d|q)` | packed |
| `p(adds|subs|addus|subus)(b|w)` | packed |
| `pmul(lw|ld|lq|hw|huw|hrsw|udq|dq)` | packed |
| `pmadd(wd|ubsw)` | packed |
| `p(avg|abs|sign)(b|w|d|q)` | packed |
| `p(max|min)(s|u)(b|w|d|q)` | packed |
| `pcmp(eq|gt)(b|w|d|q)` | packed |
| `(pand|pandn|por|pxor|ptest|psadbw|pternlog[dq]|popcnt[bwdq])` | packed |
| `ps(ll|rl|ra)(w|d|q)` | packed |
| `ps(ll|rl|ra)v(w|d|q)` | packed |
| `ph(add|sub)(w|d|sw)` | packed |

General-purpose instructions (integer kernels only), optional size suffix b/w/l/q: `^(add|sub|adc|sbb|inc|dec|neg|not|imul|mul|idiv|div|and|or|xor|andn|shl|shr|sar|sal|shld|shrd|rol|ror|rcl|rcr|shlx|shrx|sarx|rorx|mulx|bextr|blsi|blsmsk|blsr|popcnt|lzcnt|tzcnt|bsf|bsr|bswap|cmp|test|cmov[a-z]+)[bwlq]?$`

## What is measured

The harness's own benchmark build (`scripts/time/perf_run.py` `Builder`: `gcc -c` of the answer; `bench.c` and `ref.c` with `gcc -O2 -I harness/common`;
`gcc bench.o ref.o answer.o -o exe -lm`) is run under `valgrind --tool=callgrind --dump-instr=yes` (whole process, instructions filtered to the answer's text sections; the first run used `--toggle-collect=<function>`, see below) as
`exe large check`. The harness's `check` mode calls the answer once on the benchmark input of the large size (through its ABI
trampoline) and stops before any timing, so the executed code path of the function is the one that is timed; the repeated calls of the
timed mode only multiply the counts.

## Changes after the first run

**2026-12-07, counting fix (technical, no change to the definitions).** The first full run used `--toggle-collect=<function>`. Callgrind only
matches a symbol that is `STT_FUNC` with a size, and 1,533 distinct programs (1,552 of the 8,205 cells) define the function without `.type <name>,@function`
or `.size` (1,107 neither, 368 no `.size`, 29 no `.type`, 29 with both but placed so that the symbol has no size). For these, callgrind collected nothing and the counter
recorded packed = scalar = 0, which entered the first `rates.md` as "not vectorised" (most of the unmeasured programs belong to Haiku 4.5, 93-99% of its programs; also MiMo without reasoning 43%, DeepSeek with reasoning 38%, Qwen with reasoning 35%).
Found by hand inspection of the random sample (9 of 30 programs had no counts). Fix: the whole process is collected (no `--toggle-collect`) and only instructions inside the text
sections of the answer's object file in the linked executable count (the address ranges come from the linker map), which is the same scope as before: the requested function and callees in the same object,
not the driver, the reference or libc. A run with no collected instruction inside the answer is an error (`no_count`), not scalar, and `scripts/analyze/simd_report.py` refuses to run when a passing program has none.
Only the affected programs were recounted (not all 8,200): `data/simd_counts/counts_range.jsonl` holds the 1,533 recounted programs and 300 control programs that had been counted correctly (random, seed 20261204).
Packed and scalar counts of all 300 controls are identical in both modes, and no recounted program is empty. If you want a full rerun in the new mode anyway, it is
`python3 scripts/time/simd_count.py --programs data/simd_counts/programs_unique.jsonl --out data/simd_counts/counts_range_all.jsonl --size large --jobs 8` (about 3.5 hours).
The size-agreement sample and the one slow program counted at the small size were recounted in the new mode as well (the first versions had the same error).
`rates.md`, `per_kernel.md` and `programs.jsonl` were regenerated; the numbers of the first run are not kept.

## Commands (niced, at most 8 processes, host supercomp02a, 2026-12-04 to 2026-12-07)

```
python3 scripts/time/simd_programs.py --endpoint results/correctness/strict_endpoint/strict_endpoint.jsonl --out data/simd_counts/programs_in.jsonl
python3 scripts/time/simd_reference.py --out data/simd_counts/reference.jsonl
nice -n 19 python3 scripts/time/simd_count.py --programs data/simd_counts/programs_unique.jsonl --out data/simd_counts/counts_large.jsonl --size large --jobs 8 --collect function   # first run, toggled
nice -n 19 python3 scripts/time/simd_count.py --programs data/simd_counts/programs_range.jsonl  --out data/simd_counts/counts_range.jsonl --size large --jobs 8 --collect range      # recount + controls
nice -n 19 python3 scripts/time/simd_count.py --programs data/simd_counts/programs_small200.jsonl --out data/simd_counts/counts_small_range.jsonl --size small --jobs 8 --collect range
nice -n 19 python3 scripts/time/simd_count.py --programs data/simd_counts/programs_slow.jsonl --out data/simd_counts/counts_small_range.jsonl --size small --jobs 1 --collect range   # the slow lower_bound program
python3 scripts/analyze/simd_report.py --endpoint results/correctness/strict_endpoint/strict_endpoint.jsonl --programs data/simd_counts/programs_in.jsonl --counts data/simd_counts/counts_large.jsonl --override data/simd_counts/counts_range.jsonl --fallback data/simd_counts/counts_small_range.jsonl --out results/simd
```
(The unique-program list is the 8,200 distinct kernel+source pairs of `programs_in.jsonl`.)
The 200 and 300 program samples use `random.Random(20261204)`. The static label is `simd_profile()` of `scripts/analyze/desc_perf.py`, unchanged.

## Inputs (SHA-256)

- strict_endpoint.jsonl: 2a3af9d7fea6ede9949628a499670293b28527505af3ba348e79c71047bd3f45
- answer_code/answers.csv: 4bce3baea6c1d6181dcf7d60f6f4fe1aaed95afb62c5829ce7bafb84337ed606
- data/simd_counts/programs_in.jsonl: 786d0bca9d0fc3dfeb5ed00fa5ccb2f543f1b13885006a8b94c30c59b1aa02e6
- data/simd_counts/counts_large.jsonl: c0e3365724aa0471e18a22f11160b27213ad1932c7d28bb979e3f027b2073bc4
- data/simd_counts/counts_range.jsonl: 74fe99e9b96e921af5f6415862061dbcf8cb73def23d4c480c3d67bf7582c9d0
- data/simd_counts/counts_small_range.jsonl: 13dbee739ab1f2a8fc24bda75bf89f0a78a95e51d7649b8c584e826240e7dd7a
- scripts (`scripts/`): simd_label.py 12a838984926319e01dba5ab95d89e58336319cf355e7b9e5eee22ea0333b9ad, simd_count.py 3a703f1fc3c5d668927d011918d16901a6b90596ba434bb6cabc4e025526f583, simd_report.py 594f04b7dfe2ac21abf8cdaee2db93337d079806398caf1638c65c68a05913b9
- tools: valgrind 3.25.1, gcc and objdump of the host.

Strict endpoint used as it stands (its library part is provisional; the textbook part used here is not affected).
