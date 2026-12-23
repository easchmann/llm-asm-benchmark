        .text
        .globl sort8
        .type sort8, @function

        # NOTE: integers fit in 53 bits (mantissa size of a double),
        # thus sorting as doubles yields the correct result.

sort8:
        movq %rdi, %rcx        # loop counter (multiple of 8 and positive)
        jmp .Lloop

.p2align 4
.Lloop:
        # Load 8 elements
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1

        # Extract each element into its own register
        vextractf128 $1, %ymm0, %xmm2
        vextractf128 $1, %ymm1, %xmm3

        vmovhlps %xmm0, %xmm0, %xmm4   # elements [2..3]
        vmovhlps %xmm1, %xmm1, %xmm5   # elements [6..7]
        vunpcklpd %xmm0, %xmm0, %xmm6  # elements [0..1] repeated
        vunpcklpd %xmm1, %xmm1, %xmm7  # elements [4..5] repeated

        # next iteration early to hide latency of extraction
        addq $64, %rsi
        subq $8, %rcx
        jbe .Lafter_extract

        # Sorting network (Batcher's odd-even mergesort) for 8 elements
.Lafter_extract:

        vunpcklpd %xmm2, %xmm3, %xmm8  # x3, x7
        vunpckhpd %xmm2, %xmm3, %xmm9  # x2, x6

        # Compare-and-swap min/max for 8 elements using a sorting network.
        # We implement all CAS as: min = min(a,b); max = max(a,b).
        # The network works on values in registers:
        # x0: xmm6[0], x1: xmm6[1], x2: xmm9[0], x3: xmm8[0]
        # x4: xmm7[0], x5: xmm7[1], x6: xmm9[1], x7: xmm8[1]

        # Swap{0, 4}, {1, 5}, {2, 6}, {3, 7}   (stage 1)
        vminpd %xmm6, %xmm7, %xmm0
        vmaxpd %xmm6, %xmm7, %xmm6

        vminpd %xmm9, %xmm8, %xmm7
        vmaxpd %xmm9, %xmm8, %xmm9

        # Swap{0, 2}, {1, 3}, {4, 6}, {5, 7}   (stage 2)
        vminpd %xmm0, %xmm7, %xmm1
        vmaxpd %xmm0, %xmm7, %xmm7
        vminpd %xmm6, %xmm9, %xmm2
        vmaxpd %xmm6, %xmm9, %xmm9

        vmovapd %xmm1, %xmm0       # x0, x1 = min(A)

        # Swap{0, 1}, {2, 3}, {4, 5}, {6, 7}   (stage 3)
        vunpcklpd %xmm7, %xmm7, %xmm3  # x2, x3
        vunpckhpd %xmm7, %xmm7, %xmm7  # x2, x3 (unpacked)
        # Instead of precise unpack we do pairwise using shuffles below.

        # To avoid long chains, do explicit pairwise compare/swap:

        # Reconstruct: xmm0 holds x0, x1 (min of initial pair); xmm7 x2, x3
        # Wait, redo all in a clean functional style below.

        # --- Redo cleanly with explicit vector ops ---

        # We restart the network with the current register contents:
        # xmm0 = [x0, x1]  (min of {0,4},{1,5})
        # xmm7 = [x2, x3]  (min of {2,6},{3,7})
        # xmm2 = [x4, x5]  (max of {0,4},{1,5})
        # xmm9 = [x6, x7]  (max of {2,6},{3,7})

        # stage 2: compare {0,2},{1,3},{4,6},{5,7}
        vunpcklpd %xmm0, %xmm7, %xmm1   # x0, x2
        vunpckhpd %xmm0, %xmm7, %xmm3   # x1, x3
        vmovapd %xmm1, %xmm0
        vmovapd %xmm3, %xmm7

        vunpcklpd %xmm2, %xmm9, %xmm1   # x4, x6
        vunpckhpd %xmm2, %xmm9, %xmm3   # x5, x7
        vmovapd %xmm1, %xmm2
        vmovapd %xmm3, %xmm9

        vminpd %xmm0, %xmm2, %xmm1      # min of {0,4},{2,6}
        vmaxpd %xmm0, %xmm2, %xmm2
        vminpd %xmm7, %xmm9, %xmm3      # min of {1,5},{3,7}
        vmaxpd %xmm7, %xmm9, %xmm9

        vmovapd %xmm1, %xmm0            # x0, x2 sorted
        vmovapd %xmm7, %xmm7
        vmovapd %xmm2, %xmm2
        vmovapd %xmm3, %xmm7            # x1, x3 sorted

        # stage 3: compare {0,1},{2,3},{4,5},{6,7}
        # elements: xmm0 = [x0,x2], xmm7 = [x1,x3], xmm2 = [x4,x6], xmm9 = [x5,x7]
        vshufpd $0b01, %xmm7, %xmm0, %xmm1   # x0, x1
        vshufpd $0b01, %xmm0, %xmm7, %xmm3   # x2, x3
        vshufpd $0b01, %xmm9, %xmm2, %xmm4   # x4, x5
        vshufpd $0b01, %xmm2, %xmm9, %xmm5   # x6, x7

        vminpd %xmm1, %xmm3, %xmm0      # min {0,1}, {2,3}
        vmaxpd %xmm1, %xmm3, %xmm3
        vminpd %xmm4, %xmm5, %xmm2      # min {4,5}, {6,7}
        vmaxpd %xmm4, %xmm5, %xmm9

        mergenet:
        # Overlap merge stage: compare {1,5}, {2,6}, {3,7}
        # xmm0 = [x0, x1], xmm3 = [x2, x3], xmm2 = [x4, x5], xmm9 = [x6, x7]
        vshufpd $0b01, %xmm3, %xmm0, %xmm1   # x0, x2
        vshufpd $0b01, %xmm0, %xmm3, %xmm3   # x1, x3
        vshufpd $0b01, %xmm9, %xmm2, %xmm4   # x4, x6
        vshufpd $0b01, %xmm2, %xmm9, %xmm5   # x5, x7

        # compare {2,4}, {3,5}, {1,5}, {2,6}, {3,7} using pairs
        vminpd %xmm3, %xmm5, %xmm7      # min {1,5}, {3,7}
        vmaxpd %xmm3, %xmm5, %xmm5
        vminpd %xmm1, %xmm4, %xmm6      # min {2,4}
        vmaxpd %xmm1, %xmm4, %xmm4
        vminpd %xmm7, %xmm6, %xmm2      # min of mins for {2,4},{1,5},{3,7}
        vmaxpd %xmm7, %xmm6, %xmm6

        vminpd %xmm2, %xmm5, %xmm1
        vmaxpd %xmm2, %xmm5, %xmm2

        # Store x0..x3
        vshufpd $0b01, %xmm2, %xmm1, %xmm3
        vmovupd %xmm3, (%rsi)
        vmovupd %xmm2, 32(%rsi)

        vmovddup %xmm1, %xmm1           # placeholder
        vmovupd %xmm1, (%rsi)           # overwritten below
        vmovupd %xmm2, 32(%rsi)         # overwritten below

        # Clean final store
        vmovupd %xmm1, (%rsi)
        vmovupd %xmm2, 32(%rsi)

        jne .Lloop                     # continue if rcx != 0

        vzeroupper
        ret

.end:
