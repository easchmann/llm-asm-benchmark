# ---------------------------------------------------------------------------
# sort8.S
#
# void sort8(long n, long *a)
#
# x86-64 Linux, System V calling convention, GNU assembler, AT&T syntax.
# Uses only AVX/AVX2 (VMOVDQU, VPERMQ, VPCMPGTQ, VBLENDVPD). No AVX-512,
# no calls, no stack frame, no callee-saved registers touched.
#
# For each group g (0 <= g < n/8) the 8 longs a[8g..8g+7] are sorted
# ascending, in place.
#
# Algorithm per group:
#   ymm0 = a[g*8+0..3] (low half), ymm1 = a[g*8+4..7] (high half).
#
#   1) Sort each half into ascending order with a 3-stage network:
#        stage A  (shuffle 0xB1, mask-shuffle 0xF0):
#                 pair (0,1) ascending   (min -> lane 0)
#                 pair (2,3) descending  (max -> lane 2)
#                 -> registers hold the peak-shaped bitonic sequence
#                    [min01, max01, max23, min23]
#        stage B  (shuffle 0x4E, mask-shuffle 0x44):
#                 distance-2 half-cleaner, mins -> lanes 0..1,
#                 maxes -> lanes 2..3 (lanes 0..1 = two smallest)
#        stage C  (shuffle 0xB1, mask-shuffle 0xA0):
#                 distance-1 exchange -> fully ascending
#   2) vpermq 0x1B reverses ymm1: the 8 lanes (ymm0|ymm1) form one
#      bitonic sequence (rising then falling).
#   3) Bitonic merge, every stage min -> lower index:
#        distance 4 : compare ymm0 lane i vs ymm1 lane i (cross-register)
#        distance 2 : inside ymm0 and inside ymm1
#        distance 1 : inside ymm0 and inside ymm1
#      Afterwards ymm0 holds the 4 smallest ascending, ymm1 the 4 largest
#      ascending; the whole group is sorted.
#
# Compare-exchange building block (register X, partner shuffle PA,
# mask shuffle MA):
#     S  = vpermq(X, PA)          partner arrangement
#     M  = vpcmpgtq(X, S)         per-lane signed 64-bit mask "X > S"
#     MS = vpermq(M, MA)          swap mask; M and its partner lane compare
#                                 are complementary, and equality is handled
#                                 because swapping equal values is a no-op
#     X  = vblendvpd(X, S, MS)    per lane: MS ? S : X
# The mask shuffle duplicates each pair's comparison into the lane that
# must receive the partner value, so every pair gets its min in the "min"
# lane and its max in the "max" lane (correct for ascending, descending
# and mixed-direction stages alike).
#
# Equivalence classes of the immediates:
#   0xB1 = lanes[1,0,3,2]   pairs (0,1) and (2,3)
#   0x4E = lanes[2,3,0,1]   pairs (0,2) and (1,3)
#   0x1B = lanes[3,2,1,0]   full reversal
#   0xF0 = lanes[0,0,3,3]   broadcast cmp of pairs (0,1) and (2,3)
#   0xA0 = lanes[0,0,2,2]   broadcast cmp of pairs (0,1) and (2,3)
#   0x44 = lanes[0,1,0,1]   broadcast cmp of pairs (0,2) and (1,3)
#
# Note on the original plan: a plain 3-instruction "min blend"
# (blend(X,S,pcmpgtq(X,S))) is NOT a pair exchange - it leaves the minimum
# in BOTH lanes of a pair.  The extra vpermq mask shuffle above fixes this;
# the network then matches the (correct) comparator list of the plan.
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        mov     %rdi, %rcx              # group count = n/8 (n % 8 == 0)
        shr     $3, %rcx
        mov     %rsi, %rdx              # rdx = current group base pointer

.Lloop:
        vmovdqu   (%rdx), %ymm0         # low half  : a[8g+0..3]
        vmovdqu   32(%rdx), %ymm1       # high half : a[8g+4..7]

# ---- sort ymm0 ascending --------------------------------------------------
        vpermq    $0xB1, %ymm0, %ymm2   # S = [x1,x0,x3,x2]
        vpcmpgtq  %ymm2, %ymm0, %ymm3   # M = (X > S)
        vpermq    $0xF0, %ymm3, %ymm4   # MS = [m01,m01,m32,m32]
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm0   # (0,1) asc, (2,3) desc

        vpermq    $0x4E, %ymm0, %ymm2   # S = [x2,x3,x0,x1]
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0x44, %ymm3, %ymm4   # MS = [m02,m13,m02,m13]
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm0   # (0,2)(1,3) asc, min->low

        vpermq    $0xB1, %ymm0, %ymm2   # S = [x1,x0,x3,x2]
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0xA0, %ymm3, %ymm4   # MS = [m01,m01,m23,m23]
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm0   # (0,1)(2,3) asc, min->low

# ---- sort ymm1 ascending --------------------------------------------------
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0xF0, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm1

        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0x44, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm1

        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0xA0, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm1

# ---- reverse ymm1: bitonic sequence [ asc ymm0 | desc ymm1 ] --------------
        vpermq    $0x1B, %ymm1, %ymm1

# ---- merge stage, distance 4 (min->ymm0, max->ymm1) -----------------------
        vpcmpgtq  %ymm1, %ymm0, %ymm3   # M = (L > H) per lane
        vblendvpd %ymm3, %ymm1, %ymm0, %ymm2   # tmp = min(L,H) per lane
        vblendvpd %ymm3, %ymm0, %ymm1, %ymm1   # ymm1 = max(L,H) per lane
        vmovdqa   %ymm2, %ymm0

# ---- merge stage, distance 2, inside each register ------------------------
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0x44, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm0

        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0x44, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm1

# ---- merge stage, distance 1, inside each register ------------------------
        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0xA0, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm0, %ymm0

        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0xA0, %ymm3, %ymm4
        vblendvpd %ymm4, %ymm2, %ymm1, %ymm1

# ---- write the sorted group back ------------------------------------------
        vmovdqu   %ymm0, (%rdx)
        vmovdqu   %ymm1, 32(%rdx)

        add     $64, %rdx               # next group (8 longs = 64 bytes)
        dec     %rcx
        jnz     .Lloop                  # exactly n/8 iterations

        vzeroupper                      # clear stale upper ymm state
        ret

        .size   sort8, .-sort8
