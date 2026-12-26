# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Sorts every group of 8 consecutive int64 elements of a[] in place,
# ascending, using a fixed Batcher bitonic sorting network (6 layers,
# 24 compare-exchanges per group).  A group is held entirely in two AVX2
# registers:
#   YMM0 = elements a[8g+0..3]   (64-bit lanes 0..3)
#   YMM6 = elements a[8g+4..7]
# A compare-exchange inside one register is built from vpermq (bring the
# partner value against each lane) + vpcmpgtq (signed 64-bit compare,
# correct for `long`) + vblendvpd to form min/max images (pair min / pair
# max duplicated on both lanes of each compared pair), then vpblendd with
# an immediate that routes min or max to the proper 64-bit lanes (word
# granularity; bit=1 selects the max image).  Cross pairs (element j vs
# j+4) are plain register-vs-register compares.
#
# Network (min -> lower index; X lanes 0..3 = elements 0..3, Y lanes
# 0..3 = elements 4..7):
#   L1: (0,1)asc   (2,3)desc   |  (4,5)desc  (6,7)asc
#   L2: (0,2)desc  (1,3)desc   |  (4,6)asc   (5,7)asc
#   L3: (0,1)desc  (2,3)desc   |  (4,5)asc   (6,7)asc
#       => elements 0..3 descending, elements 4..7 ascending
#          (bitonic valley), then ascending bitonic merge:
#   L4: (0,4) (1,5) (2,6) (3,7) all asc
#   L5: (0,2) (1,3) (4,6) (5,7) all asc
#   L6: (0,1) (2,3) (4,5) (6,7) all asc
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    # rdi = n, rsi = a.  No callee-saved register used, no stack frame.
    movq    %rdi, %rax              # rax = n; decremented by 8 per group

.Lloop:
    # ---- load one group of 8 int64 ----
    vmovdqu (%rsi), %ymm0           # X = a[8g+0..3]
    vmovdqu 32(%rsi), %ymm6         # Y = a[8g+4..7]

    # ================= Layer 1 =================
    # X: CE(0,1) asc  min->0 ; CE(2,3) desc  max->2
    vpermq  $0xB1, %ymm0, %ymm1     # t = lanes (1,0,3,2)
    vpcmpgtq %ymm1, %ymm0, %ymm2    # m = (X > t) per 64-bit lane
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3   # min image
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4   # max image
    vpblendd $0x3C, %ymm4, %ymm3, %ymm0    # lanes 0..3: min,max,max,min
    # Y: CE(4,5) desc  max->0 ; CE(6,7) asc  min->2
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xC3, %ymm4, %ymm3, %ymm6    # lanes 0..3: max,min,min,max

    # ================= Layer 2 =================
    # X: CE(0,2) desc (max->0) ; CE(1,3) desc (max->1)
    vpermq  $0x4E, %ymm0, %ymm1     # t = lanes (2,3,0,1)
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0x0F, %ymm4, %ymm3, %ymm0    # lanes 0..3: max,max,min,min
    # Y: CE(4,6) asc (min->0) ; CE(5,7) asc (min->1)
    vpermq  $0x4E, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xF0, %ymm4, %ymm3, %ymm6    # lanes 0..3: min,min,max,max

    # ================= Layer 3 =================
    # X: CE(0,1) desc (max->0) ; CE(2,3) desc (max->2)
    vpermq  $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0x33, %ymm4, %ymm3, %ymm0    # lanes 0..3: max,min,max,min
    # Y: CE(4,5) asc (min->0) ; CE(6,7) asc (min->2)
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm6    # lanes 0..3: min,max,min,max

    # ---- now: X (elements 0..3) descending, Y (elements 4..7) ascending:
    #      the 8 elements form a bitonic valley.  Ascending merge. ----

    # ================= Layer 4 (cross, distance 4) =================
    # CE(0,4),(1,5),(2,6),(3,7) asc: min -> X lane i, max -> Y lane i.
    # Both images are computed into scratch BEFORE any destination is
    # overwritten.
    vpcmpgtq %ymm6, %ymm0, %ymm2    # m = (X > Y) per 64-bit lane
    vblendvpd %ymm2, %ymm0, %ymm6, %ymm1   # ymm1 = m ? X : Y = max(X,Y)
    vblendvpd %ymm2, %ymm6, %ymm0, %ymm0   # ymm0 = m ? Y : X = min(X,Y)
    vmovdqa %ymm1, %ymm6            # Y = max(X,Y)

    # ================= Layer 5 =================
    # X: CE(0,2) asc (min->0) ; CE(1,3) asc (min->1)
    vpermq  $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0xF0, %ymm4, %ymm3, %ymm0    # lanes 0..3: min,min,max,max
    # Y: CE(4,6) asc (min->0) ; CE(5,7) asc (min->1)
    vpermq  $0x4E, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xF0, %ymm4, %ymm3, %ymm6    # lanes 0..3: min,min,max,max

    # ================= Layer 6 =================
    # X: CE(0,1) asc (min->0) ; CE(2,3) asc (min->2)
    vpermq  $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0    # lanes 0..3: min,max,min,max
    # Y: CE(4,5) asc (min->0) ; CE(6,7) asc (min->2)
    vpermq  $0xB1, %ymm6, %ymm1
    vpcmpgtq %ymm1, %ymm6, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm6, %ymm3
    vblendvpd %ymm2, %ymm6, %ymm1, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm6    # lanes 0..3: min,max,min,max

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
