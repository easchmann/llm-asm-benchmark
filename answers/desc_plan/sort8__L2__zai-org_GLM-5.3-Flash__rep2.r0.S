# =============================================================================
# sort8(long n, long *a)
#
# Sorts each consecutive group of 8 signed 64-bit elements of a[] ascending,
# in place.  n is a positive multiple of 8 (runtime value).
#
# System V AMD64:  n -> %rdi,  a -> %rsi.  Returns void.
# Uses only AVX2 (VEX-encoded, ymm).  No calls, no stack, no callee-saved
# registers touched.
#
# Sort per group: Batcher odd-even merge sorting network, exactly 19
# compare-exchange (CE) comparators, fully unrolled, data-independent:
#
#   sort lower half : CE(0,1) CE(2,3) CE(0,2) CE(1,3) CE(1,2)
#   sort upper half : CE(4,5) CE(6,7) CE(4,6) CE(5,7) CE(5,6)
#   merge           : CE(0,4) CE(2,6) CE(1,5) CE(3,7) CE(2,4)
#                     CE(3,5) CE(1,2) CE(3,4) CE(5,6)
#   (comparators on disjoint position sets are freely reordered)
#
# Position map: positions 0..3 live in %ymm0 lanes 0..3,
#               positions 4..7 live in %ymm1 lanes 0..3.
# Scratch:      %ymm2 (permute / blend source), %ymm3 (min), %ymm4 (max).
# =============================================================================

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        sarq    $3, %rdi                # %rdi = number of 8-element groups (n/8)

.Lgroup_loop:
        vmovdqu (%rsi),  %ymm0          # %ymm0 = p0 p1 p2 p3   (low 32 bytes)
        vmovdqu 32(%rsi), %ymm1         # %ymm1 = p4 p5 p6 p7   (high 32 bytes)

        # ---- CE(0,1) and CE(2,3): adjacent-qword swap inside %ymm0 ----
        vpermq  $0xB1, %ymm0, %ymm2     # swap qword lanes 0<->1, 2<->3
        vpminsq %ymm2, %ymm0, %ymm3     # %ymm3 = per-lane min
        vpmaxsq %ymm2, %ymm0, %ymm0     # %ymm0 = per-lane max (destructive)
        vpblendd $0xCC, %ymm0, %ymm3, %ymm0   # lane0,2 <- min ; lane1,3 <- max

        # ---- CE(0,2) and CE(1,3): swap low/high qword pairs inside %ymm0 ----
        vpermq  $0x4E, %ymm0, %ymm2     # lanes become 2,3,0,1
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm0
        vpblendd $0xF0, %ymm0, %ymm3, %ymm0   # lane0,1 <- min ; lane2,3 <- max

        # ---- CE(1,2): swap middle qwords inside %ymm0 ----
        vpermq  $0xD8, %ymm0, %ymm2     # lanes become 0,2,1,3
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm0
        vpblendd $0x30, %ymm0, %ymm3, %ymm0   # lane1 <- min ; lane2 <- max

        # ---- CE(4,5) and CE(6,7) ----
        vpermq  $0xB1, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm1
        vpblendd $0xCC, %ymm1, %ymm3, %ymm1

        # ---- CE(4,6) and CE(5,7) ----
        vpermq  $0x4E, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm1
        vpblendd $0xF0, %ymm1, %ymm3, %ymm1

        # ---- CE(5,6) ----
        vpermq  $0xD8, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm1
        vpblendd $0x30, %ymm1, %ymm3, %ymm1

        # ---- merge ----
        # ---- CE(0,4) and CE(2,6): aligned cross-register lanes 0 and 2 ----
        vpminsq %ymm1, %ymm0, %ymm2     # %ymm2 = min(%ymm0, %ymm1)
        vpmaxsq %ymm1, %ymm0, %ymm3     # %ymm3 = max(%ymm0, %ymm1)
        vpblendd $0x33, %ymm2, %ymm0, %ymm0   # lanes 0,2 <- min
        vpblendd $0x33, %ymm3, %ymm1, %ymm1   # lanes 0,2 <- max

        # ---- CE(1,5) and CE(3,7): aligned cross-register lanes 1 and 3 ----
        vpminsq %ymm1, %ymm0, %ymm2
        vpmaxsq %ymm1, %ymm0, %ymm3
        vpblendd $0xCC, %ymm2, %ymm0, %ymm0   # lanes 1,3 <- min
        vpblendd $0xCC, %ymm3, %ymm1, %ymm1   # lanes 1,3 <- max

        # ---- CE(2,4): misaligned cross-register, ymm0 lane2 <-> ymm1 lane0 ----
        vpermq  $0xC0, %ymm1, %ymm2     # bring p4 into lane 2 of %ymm2
        vpminsq %ymm2, %ymm0, %ymm3     # lane2 = min(p2, p4)
        vpmaxsq %ymm2, %ymm0, %ymm4     # lane2 = max(p2, p4)
        vpblendd $0x30, %ymm3, %ymm0, %ymm0   # p2 <- min
        vpermq  $0xE6, %ymm4, %ymm2     # move max result to lane 0
        vpblendd $0x03, %ymm2, %ymm1, %ymm1   # p4 <- max

        # ---- CE(3,5): misaligned cross-register, ymm0 lane3 <-> ymm1 lane1 ----
        vpermq  $0x6C, %ymm1, %ymm2     # bring p5 into lane 3 of %ymm2
        vpminsq %ymm2, %ymm0, %ymm3     # lane3 = min(p3, p5)
        vpmaxsq %ymm2, %ymm0, %ymm4     # lane3 = max(p3, p5)
        vpblendd $0xC0, %ymm3, %ymm0, %ymm0   # p3 <- min
        vpermq  $0xEC, %ymm4, %ymm2     # move max result to lane 1
        vpblendd $0x0C, %ymm2, %ymm1, %ymm1   # p5 <- max

        # ---- CE(1,2) ----
        vpermq  $0xD8, %ymm0, %ymm2
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm0
        vpblendd $0x30, %ymm0, %ymm3, %ymm0

        # ---- CE(3,4): misaligned cross-register, ymm0 lane3 <-> ymm1 lane0 ----
        vpermq  $0x2C, %ymm1, %ymm2     # bring p4 into lane 3 of %ymm2
        vpminsq %ymm2, %ymm0, %ymm3     # lane3 = min(p3, p4)
        vpmaxsq %ymm2, %ymm0, %ymm4     # lane3 = max(p3, p4)
        vpblendd $0xC0, %ymm3, %ymm0, %ymm0   # p3 <- min
        vpermq  $0xE7, %ymm4, %ymm2     # move max result to lane 0
        vpblendd $0x03, %ymm2, %ymm1, %ymm1   # p4 <- max

        # ---- CE(5,6) ----
        vpermq  $0xD8, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm1
        vpblendd $0x30, %ymm1, %ymm3, %ymm1

        # ---- store the sorted group and advance ----
        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi               # next group (8 longs = 64 bytes)

        dec     %rdi
        jnz     .Lgroup_loop

        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
