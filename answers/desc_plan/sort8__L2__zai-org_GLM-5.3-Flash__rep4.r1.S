# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Sorts every group of 8 consecutive int64 elements of a[] in place,
# ascending, using a fixed bitonic sorting network (6 layers, 24
# compare-exchanges per group).  A group is held in two AVX2 registers:
#   YMM0 = elements a[8g+0..3]   (64-bit lanes 0..3)
#   YMM6 = elements a[8g+4..7]
# A compare-exchange inside a register is built from vpermq (to bring the
# partner value against each lane) + vpcmpgtq (signed 64-bit compare,
# correct for `long`) + vblendvpd to form min/max images (pair min/max
# duplicated on both lanes of each compared pair), then vpblendd with an
# immediate (AVX2 immediate dword blend) that routes min or max to the
# proper lanes.  Cross pairs (element j vs j+4) are simple
# register-vs-register compares.
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a.  No callee-saved registers used, no stack frame.
    movq    %rdi, %rax              # rax = n; decremented by 8 per group

.Lloop:
    # ---- load one group of 8 int64 ----
    vmovdqu (%rsi), %ymm0           # X = a[8g+0..3]
    vmovdqu 32(%rsi), %ymm6         # Y = a[8g+4..7]

    # ================= Layer 1 =================
    # X: pairs (0,1) min->lane0, (2,3) max->lane2  (adjacent pairs, perm 0xB1)
    vpermq  $0xB1, %ymm0, %ymm1            # t = lanes (1,0,3,2)
    vpcmpgtq %ymm1, %ymm0, %ymm2           # m = (X > t) per 64-bit lane
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3   # min image: (min01,min01,min23,min23)
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4   # max image: (max01,max01,max23,max23)
    vpblendd $0x3C, %ymm4, %ymm3, %ymm0    # min,max,max,min on lanes 0..3
    # Y: pairs (4,5) max->lane0, (6,7) min->lane2  (descending half)
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xC3, %ymm4, %ymm3, %ymm6    # max,min,min,max on lanes 0..3

    # ================= Layer 2 =================
    # X: pairs (0,2) min->lane0, (1,3) min->lane1  (distance-2, perm 0x4E)
    vpermq  $0x4E, %ymm0, %ymm1            # t = lanes (2,3,0,1)
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3   # min image: (min02,min13,min02,min13)
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4   # max image
    vpblendd $0xF0, %ymm4, %ymm3, %ymm0    # min,min,max,max
    # Y: pairs (4,6) max->lane0, (5,7) max->lane1  (descending merge)
    vpermq  $0x4E, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0x0F, %ymm4, %ymm3, %ymm6    # max,max,min,min

    # ================= Layer 3 =================
    # X: pairs (0,1) min->lane0, (2,3) min->lane2  -> first half ascending
    vpermq  $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0    # min,max,min,max
    # Y: pairs (4,5) max->lane0, (6,7) max->lane2 -> second half descending
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0x33, %ymm4, %ymm3, %ymm6    # max,min,max,min

    # ================= Layer 4 (cross, distance 4) =================
    # pairs (0,4),(1,5),(2,6),(3,7): min -> X lane i, max -> Y lane i
    vpcmpgtq %ymm6, %ymm0, %ymm2           # m = (X > Y) per lane
    vblendvpd %ymm2, %ymm6, %ymm0, %ymm0   # X = X>Y ? Y : X = min(X, Y)
    vblendvpd %ymm2, %ymm0, %ymm6, %ymm6   # Y = X>Y ? X : Y = max(X, Y)

    # ================= Layer 5 =================
    # X: pairs (0,2) min->lane0, (1,3) min->lane1
    vpermq  $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0xF0, %ymm4, %ymm3, %ymm0
    # Y: pairs (4,6) min->lane0, (5,7) min->lane1
    vpermq  $0x4E, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xF0, %ymm4, %ymm3, %ymm6

    # ================= Layer 6 =================
    # X: pairs (0,1) min->lane0, (2,3) min->lane2
    vpermq  $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0
    # Y: pairs (4,5) min->lane0, (6,7) min->lane2
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm6

    # ---- store the sorted group back ----
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm6, 32(%rsi)

    addq    $64, %rsi               # next group
    subq    $8, %rax
    jnz     .Lloop                  # runs exactly n/8 times (n multiple of 8)

    vzeroupper
    ret
.Lend_sort8:
    .size sort8, .Lend_sort8-sort8
