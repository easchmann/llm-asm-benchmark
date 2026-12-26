        .text
        .globl sort8
        .type sort8, @function

sort8:
        # rcx = number of elements remaining
        movq %rdi, %rcx

.Lloop:
        # Process two groups of 8 elements per iteration (128 bytes).
        # We operate on 2 copies of the 8-element group loaded in ymmregs
        # (ymm0 = elements 0..3 of group, ymm1 = 4..7 of group), use the
        # same sorting code path twice (one per group) using registers
        # ymm8..ymm15 for holding values (no other register is touched).

        # ----------- group 0 (offset 0) -----------
        vmovdqu 0(%rsi), %ymm0          # x0 x1 x2 x3
        vmovdqu 32(%rsi), %ymm1         # x4 x5 x6 x7

        # ---- preliminary sorting network on (ymm0, ymm1) ----
        # Stage A: compare {0,4} {1,5} {2,6} {3,7}
        vminpd %ymm1, %ymm0, %ymm2
        vmaxpd %ymm1, %ymm0, %ymm3

        # Stage B: compare {0,2} {1,3} {4,6} {5,7}
        # ymm3 currently holds lows of {0,4} {1,5} {2,6} {3,7}
        # ymm2 = the other mjolnir of each pair - wait it's min(ymm1,ymm0) which is lows at positions where? -- it's just elementwise min of the two lanes arrays:
        # lane i: ymm2[i] = min(ymm0[i], ymm1[i])  = min(x_i, x_{i+4}) - but we want to gather all lanes equal values.
        # It doesn't overlap as we want. Before, note the register pairs should be lanes of different pair sets.

        # Let me do this: let ymm0 stay, ymm1 stay, then produce min/max pair arrays and shuffle later.

        vminpd %ymm1, %ymm0, %ymm2   # element i = min(x_i, x_{i+4}) (aligned lane i) -- but NOT what we want; we want min(x_i, x_{i+4}) meaning compare (0,4),(1,5),(2,6),(3,7) corresponds ymm0[i] vs ymm1[i], i=0..3.
