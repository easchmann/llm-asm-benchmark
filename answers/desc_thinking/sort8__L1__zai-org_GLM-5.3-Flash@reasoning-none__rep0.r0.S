# ---------------------------------------------------------------------------
# sort8.S
#
# void sort8(long n, long *a)
#
#   %rdi = n : positive, multiple of 8
#   %rsi = a : pointer to long[n]; sorted in place
#
# Sorts every group g of 8 consecutive elements a[8g] .. a[8g+7] into
# ascending order.
#
# Method: each group of 8 elements is held in two AVX2 ymm registers
# (%ymm0 = low half = elements 0..3, %ymm1 = high half = elements 4..7)
# and sorted with a bitonic sorting network:
#
#   phase 1: sort low half ascending, high half descending
#            (5 comparators each, batched pairs per stage)
#   phase 2: compare-exchange (i, i+4) for i = 0..3
#            (one compare + two blends for all four comparators)
#   phase 3: bitonic-merge each half ascending
#
# A stage containing a batch of comparators {(p,q), (r,s)} on one 4-qword
# register R is implemented with 4 instructions:
#
#     vpermq    T, R, SWAP-IMM   # T = R with the involved lane pairs exchanged
#     vpcmpgtq  m, T/R, R        # m = per-lane swap flag (all-0 / all-1 qwords)
#     vpermq    mu, m, DUP-IMM   # mu = flag duplicated to both lanes of every
#                                #       pair, 0 in all untouched lanes
#     vpblendvb R, T, R, mu      # min -> lower lane, max -> upper lane
#
# All comparisons are signed 64-bit (vpcmpgtq), blends are unconditional
# control flow, so the network is branch-free and data-independent.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Instructions used: AVX (vmovdqu) + AVX2 (vpermq, vpcmpgtq, vpblendvb).
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
#       %rdi = n, %rsi = a
        shr     $3, %rdi                # number of groups (n / 8)

.Lgroup:
        vmovdqu (%rsi), %ymm0           # %ymm0 = a[g*8+0 .. g*8+3] (low half)
        vmovdqu 32(%rsi), %ymm1         # %ymm1 = a[g*8+4 .. g*8+7] (high half)

        # ---- sort low half ascending ----
        # comparator batch {(0,1),(2,3)} ascending
        vpermq    $0xB1, %ymm0, %ymm2   # T = [a1,a0,a3,a2]
        vpcmpgtq  %ymm2, %ymm0, %ymm3   # m = (L > T)
        vpermq    $0xA0, %ymm3, %ymm3   # mu = [m0,m0,m2,m2]
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        # comparator batch {(0,2),(1,3)} ascending
        vpermq    $0x4E, %ymm0, %ymm2   # T = [a2,a3,a0,a1]
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0x44, %ymm3, %ymm3   # mu = [m0,m1,m0,m1]
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        # comparator (1,2) ascending
        vpermq    $0xD8, %ymm0, %ymm2   # T = [a0,a2,a1,a3]
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpermq    $0xD4, %ymm3, %ymm3   # mu = [0,m1,m1,0]
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0

        # ---- sort high half descending ----
        # comparator batch {(4,5),(6,7)} descending (local pairs (0,1),(2,3))
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm1, %ymm2, %ymm3   # m = (T > H)   -> descending sense
        vpermq    $0xA0, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        # comparator batch {(4,6),(5,7)} descending (local pairs (0,2),(1,3))
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm1, %ymm2, %ymm3
        vpermq    $0x44, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        # comparator (5,6) descending (local pair (1,2))
        vpermq    $0xD8, %ymm1, %ymm2
        vpcmpgtq  %ymm1, %ymm2, %ymm3
        vpermq    $0xD4, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

        # ---- bitonic merge: pairwise half exchange (i, i+4), i = 0..3 ----
        # after this, all low-half values <= all high-half values and each
        # half is itself a bitonic sequence
        vpcmpgtq  %ymm1, %ymm0, %ymm3   # m = (L > H)
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm4    # %ymm4 = min(L,H) per lane
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm5    # %ymm5 = max(L,H) per lane

        # ---- merge low half (now bitonic) ascending ----
        # comparator batch {(0,2),(1,3)} ascending
        vpermq    $0x4E, %ymm4, %ymm2
        vpcmpgtq  %ymm2, %ymm4, %ymm3
        vpermq    $0x44, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm4, %ymm4
        # comparator batch {(0,1),(2,3)} ascending
        vpermq    $0xB1, %ymm4, %ymm2
        vpcmpgtq  %ymm2, %ymm4, %ymm3
        vpermq    $0xA0, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm4, %ymm4

        # ---- merge high half (now bitonic) ascending ----
        # comparator batch {(4,6),(5,7)} ascending
        vpermq    $0x4E, %ymm5, %ymm2
        vpcmpgtq  %ymm2, %ymm5, %ymm3
        vpermq    $0x44, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm5, %ymm5
        # comparator batch {(4,5),(6,7)} ascending
        vpermq    $0xB1, %ymm5, %ymm2
        vpcmpgtq  %ymm2, %ymm5, %ymm3
        vpermq    $0xA0, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm5, %ymm5

        vmovdqu %ymm4, (%rsi)
        vmovdqu %ymm5, 32(%rsi)

        add     $64, %rsi               # next group of 8 longs
        dec     %rdi
        jne     .Lgroup

        vzeroupper
        ret
        .size   sort8, .-sort8

# --------------------------------------------------------------------------
# Notes:
#  * vpcmpgtq is signed-greater-than per 64-bit element: exact `long` semantics
#    (handles LONG_MIN / LONG_MAX / duplicates correctly; no arithmetic, so no
#    overflow hazards).
#  * vpblendvb masks are all-0 / all-1 qwords, hence blending is effectively
#    per-qword.
#  * Correctness of the fixed comparator network follows from Batcher's
#    bitonic sorting network and the zero-one principle; every group is fully
#    sorted because the merges place the smaller half low and then sort each
#    half ascending.
#  * Works for any runtime n that is a positive multiple of 8; nothing is
#    assumed about pointer alignment (vmovdqu).
# --------------------------------------------------------------------------
