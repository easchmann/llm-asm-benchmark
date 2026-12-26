# =============================================================================
# sort8(long n, long *a)  --  sort each consecutive group of 8 longs ascending.
#
# System V AMD64: n -> %rdi, a -> %rsi.  Returns void.
# Pure AVX2 (VEX, ymm).  No calls, no stack, no callee-saved registers.
#
# Sorting network: Batcher odd-even mergesort, 19 compare-exchanges (CE):
#
#   sort lower half : CE(0,1) CE(2,3) CE(0,2) CE(1,3) CE(1,2)
#   sort upper half : CE(4,5) CE(6,7) CE(4,6) CE(5,7) CE(5,6)
#   odd-even merge  : CE(0,4) CE(2,6) | CE(1,5) CE(3,7) | CE(2,4) CE(3,5)
#                     | CE(1,2) CE(3,4) CE(5,6)
#   (comparators listed per dependency layer; disjoint CEs are fused)
#
# 64-bit signed min/max is emulated with AVX2:
#   mask = vpcmpgtq  A, B        (1 where A > B, per qword)
#   min  = vblendvpd mask, B, A  (per qword: mask ? B : A)
#   max  = vblendvpd mask, A, B
# The mask lives in its own register (ymm3) so it is never clobbered
# before both blends consume it.
#
# Position map: p0..p3 = %ymm0 lanes 0..3,  p4..p7 = %ymm1 lanes 0..3.
# Scratch: %ymm2 (permuted copy / max), %ymm3 (mask), %ymm4 (min), %ymm5 (max).
# =============================================================================

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        sarq    $3, %rdi                # %rdi = n/8 groups (n > 0, multiple of 8)

.Lgroup_loop:
        vmovdqu (%rsi),  %ymm0          # %ymm0 = p0 p1 p2 p3
        vmovdqu 32(%rsi), %ymm1         # %ymm1 = p4 p5 p6 p7

        # ---- CE(0,1) + CE(2,3): adjacent-qword swap inside %ymm0 ----
        vpermq  $0xB1, %ymm0, %ymm2     # ymm2 = [p1,p0,p3,p2]
        vpcmpgtq %ymm2, %ymm0, %ymm3    # mask = ymm0 > ymm2
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4   # ymm4 = per-lane min
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm2   # ymm2 = per-lane max
        vpblendd $0x33, %ymm4, %ymm2, %ymm0    # lane0 <- min ; lane1 <- max
                                              # lane2 <- min ; lane3 <- max

        # ---- CE(0,2) + CE(1,3): swap qword pairs 0/1 <-> 2/3 in %ymm0 ----
        vpermq  $0x4E, %ymm0, %ymm2     # ymm2 = [p2,p3,p0,p1]
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm2
        vpblendd $0x0F, %ymm4, %ymm2, %ymm0    # lanes 0,1 <- min ; lanes 2,3 <- max

        # ---- CE(1,2): swap middle qwords of %ymm0 ----
        vpermq  $0xD8, %ymm0, %ymm2     # ymm2 = [p0,p2,p1,p3]
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4   # ymm4 = min in lanes 1,2
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm2   # ymm2 = [p0,max,max,p3]
        vpblendd $0x0C, %ymm4, %ymm2, %ymm0    # lane1 <- min ; lane2 <- max

        # ---- CE(4,5) + CE(6,7) in %ymm1 ----
        vpermq  $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
        vblendvpd %ymm3, %ymm1, %ymm2, %ymm2
        vpblendd $0x33, %ymm4, %ymm2, %ymm1

        # ---- CE(4,6) + CE(5,7) in %ymm1 ----
        vpermq  $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
        vblendvpd %ymm3, %ymm1, %ymm2, %ymm2
        vpblendd $0x0F, %ymm4, %ymm2, %ymm1

        # ---- CE(5,6) in %ymm1 ----
        vpermq  $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
        vblendvpd %ymm3, %ymm1, %ymm2, %ymm2
        vpblendd $0x0C, %ymm4, %ymm2, %ymm1    # lane1 <- min ; lane2 <- max

        # ================= merge the two sorted halves =================

        # ---- CE(0,4) + CE(2,6): aligned cross-register compare (lanes 0,2) ----
        vpcmpgtq %ymm1, %ymm0, %ymm3    # mask = ymm0 > ymm1
        vblendvpd %ymm3, %ymm1, %ymm0, %ymm4   # min
        vblendvpd %ymm3, %ymm0, %ymm1, %ymm5   # max
        vpblendd $0x33, %ymm4, %ymm0, %ymm0    # ymm0 lanes 0,2 <- min
        vpblendd $0x33, %ymm5, %ymm1, %ymm1    # ymm1 lanes 0,2 <- max

        # ---- CE(1,5) + CE(3,7): aligned cross-register compare (lanes 1,3) ----
        vpcmpgtq %ymm1, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm1, %ymm0, %ymm4
        vblendvpd %ymm3, %ymm0, %ymm1, %ymm5
        vpblendd $0xCC, %ymm4, %ymm0, %ymm0    # ymm0 lanes 1,3 <- min
        vpblendd $0xCC, %ymm5, %ymm1, %ymm1    # ymm1 lanes 1,3 <- max

        # ---- CE(2,4): ymm0 lane2 <-> ymm1 lane0 ----
        vpermq  $0x00, %ymm1, %ymm2     # broadcast p4 to all lanes (lane2 = p4)
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4   # lane2 = min(p2,p4)
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm5   # lane2 = max(p2,p4)
        vpblendd $0x30, %ymm4, %ymm0, %ymm0    # lane2 <- min
        vpermq  $0x02, %ymm5, %ymm2     # put max into lane0
        vpblendd $0x03, %ymm2, %ymm1, %ymm1    # ymm1 lane0 <- max

        # ---- CE(3,5): ymm0 lane3 <-> ymm1 lane1 ----
        vpermq  $0x55, %ymm1, %ymm2     # broadcast p5 (lane3 = p5)
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4   # lane3 = min(p3,p5)
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm5   # lane3 = max(p3,p5)
        vpblendd $0xC0, %ymm4, %ymm0, %ymm0    # lane3 <- min
        vpermq  $0x0C, %ymm5, %ymm2     # put max into lane1
        vpblendd $0x0C, %ymm2, %ymm1, %ymm1    # ymm1 lane1 <- max

        # ---- CE(1,2) in %ymm0 ----
        vpermq  $0xD8, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm2
        vpblendd $0x0C, %ymm4, %ymm2, %ymm0    # lane1 <- min ; lane2 <- max

        # ---- CE(3,4): ymm0 lane3 <-> ymm1 lane0 ----
        vpermq  $0x00, %ymm1, %ymm2     # broadcast current p4 (lane3 = p4)
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm0, %ymm4   # lane3 = min(p3,p4)
        vblendvpd %ymm3, %ymm0, %ymm2, %ymm5   # lane3 = max(p3,p4)
        vpblendd $0xC0, %ymm4, %ymm0, %ymm0    # lane3 <- min
        vpermq  $0x03, %ymm5, %ymm2     # put max into lane0
        vpblendd $0x03, %ymm2, %ymm1, %ymm1    # ymm1 lane0 <- max

        # ---- CE(5,6) in %ymm1 ----
        vpermq  $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
        vblendvpd %ymm3, %ymm1, %ymm2, %ymm2
        vpblendd $0x0C, %ymm4, %ymm2, %ymm1    # lane1 <- min ; lane2 <- max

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
