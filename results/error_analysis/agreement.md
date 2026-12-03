## Agreement of hand labels with the judge (42 labelled, 42 judge verdicts in the sample)

Only judge verdicts are validated; rule labels are deterministic checks (build stage, ABI checks, size sweep) and the hand labels of rule-assigned attempts are listed at the end. CIs: stratified bootstrap over the sample (2000 resamples, strata = final category). 0 attempts marked '?' without a category are left out; 0 more are marked unsure.

- all: n=42, raw agreement 86%, kappa 0.80 (95% CI 0.66-0.93)
- without unsure: n=42, raw agreement 86%, kappa 0.80 (95% CI 0.66-0.93)

Prevalence-weighted (each category weighted by its share among all 3718 judge verdicts of the three runs instead of its share in the stratified sample): agreement 92%, kappa 0.84 (95% CI 0.70-0.94).

## Per final category

| category | share of judge verdicts | in sample | my labels | agreement within stratum | kappa (one vs rest) |
|---|---|---|---|---|---|
| C | 15.8% | 9 | 8 | 89% | 0.93 |
| D | 60.3% | 14 | 20 | 100% | 0.71 |
| E | 0.6% | 3 | 2 | 67% | 0.79 |
| F | 22.1% | 14 | 10 | 71% | 0.77 |
| X | 1.2% | 2 | 2 | 100% | 1.00 |

## Confusion (rows: my label, columns: final label)

| mine \ final | C | D | E | F | X |
|---|---|---|---|---|---|
| C | 8 | 0 | 0 | 0 | 0 |
| D | 1 | 14 | 1 | 4 | 0 |
| E | 0 | 0 | 2 | 0 | 0 |
| F | 0 | 0 | 0 | 10 | 0 |
| X | 0 | 0 | 0 | 0 | 2 |

## Subtype agreement (same main category, both gave a subtype)

32 of 36 agree (89%).

## Disagreements

| id | mine | final | source | unsure | my note | final evidence |
|---|---|---|---|---|---|---|
| d80ded04a7 | F other_algorithm | F math | judge |  | the vector loop never computes the running total inside each 4-element chunk. It just adds the carried-in total to each element on its own. could also be categorised as 3 (math) | The vector loop (lines 35-37) only adds the broadcast carry to each a[i..i+3] with no prefix scan inside the vector, so out[i+1..i+3] miss the earlier lanes; sizes 1 and 3 (scalar only) pass, every size >= 4 incl. 8, 16, 64, 1024 fails from out[1]. |
| e706afe0cc | D other_semantics | C arg_registers | judge |  | vmulsd %xmm1, %xmm2, %xmm5 multiplies sum_A by xmm1, which holds beta. It should use xmm0 (alpha), as its own comment says | alpha arrives in xmm0, but line 51 multiplies sum_A by xmm1 (beta) as well ('vmulsd %xmm1, %xmm2, %xmm5 # alpha'), so y is wrong at every size including n=1, 3 (no vector path). Secondary: line 42 overwrites xmm4 (x[j]) with A*x, which line 44 then multiplies by B; the vhaddpd pair on ymm (lines 33- |
| 3877a56b42 | D other_semantics | F math | judge |  | computes sum = sum*val[k] + x[col[k]] instad of sum = sum + val[k]*x[col[k]] | Lines 29-30 compute sum = sum*val[k] + x[col[k]] (vmulsd with xmm0, then vaddsd x) instead of sum += val[k]*x[col[k]]; y wrong at every size including 1x1 (4/5, 5/7, 169/200 wrong; empty rows correct as 0). |
| c962630fbe | D flags_condition | E tail | judge |  | zeroing loops check for zero with jz but dont set the flags before | The scalar zeroing remainder loops (lines 39-44, 126-131, 213-218) test 'jz' on flags from 'cmp $4, %rax', not on rax == 0, so when the row length is a multiple of 4 (remainder 0) they run past the end (dec from 0 -> -1 ...): SIGSEGV at 8x8x8x8x8 (line 41) and 3x5x7x4x6 (nl=4, line 128), while all n |
| 78c44d7d56 | F loop_bounds | F update_order | judge |  | Time loop runs tsteps half-steps instead of 2tsteps (rbx = tsteps, l.39; each .Ltime pass = 1 sweep + swap). t1: only A->B done, A interior stale. t2+: = 1 full step, (n-2)^2 interior wrong in A and B | Each time step does only one stencil pass and then swaps src/dst (xchgq at line 100, decq %rbx at 101), so tsteps passes are done instead of 2*tsteps (B from A, then A from B); at t1_n3 only A is wrong (B correct after the single pass), and all interior points fail at every multi-step size and in th |
| 4dac0ca468 | F initialization | F loop_bounds | judge |  | movq %rdi, %r8 sets i to n, but the comment says i is the outer loop counter (should start with 0) | Line 7 initializes the row counter r8 to n instead of 0, so the cmp/je at lines 10-11 exits immediately and y is never written (all elements wrong at every size, multiples of 8 included). Secondary: inverted conditions at lines 32-33 (jge when r11>=r9) and 55-56 (jg) would skip the loops (D flags_co |
| f3bd12fbf2 | D addressing | F indexing | judge |  | neighbour loads off by one (lines 36–38, 52–54). r14 = &A[1], but the code treats it as if it pointed to A[i-1] | The vector loop uses r14 = &A[1] (line 24) as the base for A[i-1] (line 36), so B[1..4] is computed from A[1..3]+..., shifted by one element; the A loop has the same shift via r15 (line 52). First wrong is B[1] at every size with a vector part (t1_n10, t2_n66, t3_n514); sizes n<10 with only the scal |
| 56e84b42c7 | D other_semantics | F math | judge |  | line35/36: ymm7 = [3.0, 3.0, 3.0, 3.0] but comment says 1/3. vector loops multiply by 3 instead of dividing | .LC0 is 3.0 (line 161) but lines 35-36 broadcast it into ymm7 as the 'vector of 1/3' and the vector loops multiply by it (vmulpd lines 60, 112) instead of dividing; sizes where only the scalar divsd path runs (t1_n3, t2_n4, t2_n5) pass, every size with n-2>=4 fails with huge errors, including t1_n10 |
| 5fb459b70f | F other_algorithm | F math | judge |  | sorting network invalid: only 18 comparators, and it never compares (1,2) or (5,6) | The comparator network is wrong: after stage 2 it omits (1,2) and (5,6) and adds (2,5) (lines 149-201, 18 comparators instead of the reference's 19). Groups are left unsorted: size 8 passes by chance, but 16, 64 and 800 fail (e.g. a[1] got -6, want -8). Loads, stores and the group loop are correct. |
| 3228000cd7 | D other_semantics | F math | judge |  |  | The divisor constant at line 6 is wrong: 0x3FC5555555555555 is 1/6, not 1/3 (0x3FD5555555555555), and `.long` truncates it to 32 bits so movsd at line 34 loads a garbage double; every interior element is wrong at every size (t1_n3 A[1], t1_n10 8/10). Stencil loops and pointers (lines 50-118) are oth |

## Hand labels of rule-assigned attempts (not part of the validation; 25 labelled, 20 with the rule's category)

| id | mine | rule | my note | rule evidence |
|---|---|---|---|---|
| 3401ad243d | C stack_pointer | C callee_saved | ode makes room for a temporary array with subq n*8, %rsp, then rounds rsp down to a multiple of 32 with andq $-32, %rsp. The rounding can move rsp down by up to 24 more bytes. The cleanup only adds back n*8 and 64, so rsp is left too low by the rounding amount -> pop reads wrong slots and ret jumps to garbage | callee-saved not preserved: r12, r13, r14, rbx |
| f74d14dd4a | A size_suffix | A intel_syntax |  | 41 errors (intel_syntax x41); first: line 15: operand size mismatch for `mov' / mov     rbx, rcx                # rbx = A base |
| 66e973a24e | C stack_args | C callee_saved | could also be categorised as 1 (callee saved) since that is also violated | callee-saved not preserved: r12, r13, r14, r15 |
| 800ed8bf33 | A other_syntax | A intel_syntax | nested comment does not work | 13 errors (other_syntax x8, intel_syntax x4, unknown_mnemonic x1); first: line 3: junk at end of line, first unrecognized character is `,' / * void jacobi1d(long tsteps /* rdi */, long n /* rsi */, |
| 0c699a5ae5 | D other_semantics | E tail | vaddsd %xmm2, %xmm1, %xmm1 (line 29): writing xmm with v instruction wipes correspoding ymm register so the first tail iteration wipes lanes 2 and 3 (half of the accumulator) | sweep: all multiple-of-8 sizes pass; tail sizes wrong, failing: 6, 7, 13, 67, 1003 |
| e492816690 | D reg_conflict | E tail | vmulpd (%rsi), %ymm1, %ymm0 writes its result to ymm0 (line31) (which also sets xmm0 since it is the bottom half of ymm0). on l45 xmm0 is expected to hold a but was overwritten | sweep: all multiple-of-8 sizes pass; tail sizes wrong, failing: 6, 7, 13, 67, 1003 |
| 8c77635627 | F loop_bounds | E small_n | lines 31-41 are a do while without check on entry (hence sizes smaller than 4 fail) | sweep: all multiple-of-8 sizes pass; tail sizes wrong, failing: 1, 3 |
| 32218c2100 | F loop_bounds | E tail | could also be 1 (initialization): l20-28 swap loop bounds and thus the loop is not executed (y[n&~3 .. n-1] is never set to zero) | sweep: all multiple-of-8 sizes pass; tail sizes wrong, failing: 1x1, 3x5, 6x7, 13x7, 67x35, 255x129 |
| 3e18f86ffd | D other_semantics | E tail | line 75/76: vex instruction to xmm also clears the corresponding ymm, so first tail iteration wipes half of the partial sum | sweep: all multiple-of-8 sizes pass; tail sizes wrong, failing: 6, 7, 13, 67, 255 |

