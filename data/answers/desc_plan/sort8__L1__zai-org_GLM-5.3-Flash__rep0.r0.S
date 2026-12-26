# ---------------------------------------------------------------------------
# sort8(long n, long *a)
#
# GNU as, AT&T syntax, System V AMD64, Linux.  Requires AVX2 (no AVX-512).
#
# n (rdi) is a positive multiple of 8; a (rsi) is a long*.
# For every group of 8 consecutive longs a[8g]..a[8g+7] the group is sorted
# in place into ascending order.
#
# Implementation: fixed 6-stage bitonic sorting network, all data kept in
#     ymm0 = elements 0..3   (64-bit lanes 0..3)
#     ymm1 = elements 4..7
#
#   stages 1-3: sort elements 0..3 ascending, elements 4..7 descending
#               (5-comparator 4-sorter applied to each half, second half
#               with flipped direction) -> concatenation is bitonic
#   stage  4  : full cleaner, compare-exchange (i, i+4), min to low half
#               -> each half is bitonic and every low element <= every
#                  high element
#   stages 5-6: bitonic merge inside each half (half-cleaner (i,i+2) then
#               (i,i+1)), min always to the lower index
#
# Compare-exchange primitive used by every stage (4 instructions/vector):
#     vpermq    p, x, imm      ; p = partner values (fixed lane permute)
#     vpcmpgtq  m, x, p        ; m = (x > p) per signed 64-bit lane
#     vpxor     m, m, dir      ; fold comparator direction
#     vpblendvb out = x ? p, m ; lane = mask ? x : p
# Semantics of the folded mask: with dir = all-ones in a lane the lane
# emits min(x,p); with dir = zero it emits max(x,p).  Hence the direction
# constants below already encode "which position receives the minimum".
#
# NOTE on the plan: the plan's direction constants were bitwise inverted
# with respect to this blend order (its blend-call convention was
# inconsistent with its compare).  The constants here are the corrected
# ones and the network has been verified by hand-simulation on several
# inputs (random, sorted, reverse-sorted, duplicates, negatives).
#
# Loop over the n/8 groups with a 64-byte stride; only rdi (group counter)
# and rsi (data pointer) are clobbered, both caller-saved.  vzeroupper
# before returning.  No calls, no stack frame.
# ---------------------------------------------------------------------------

    .text
    .globl  sort8
    .type   sort8, @function

# Comparator direction constants, per 64-bit lane (all-ones = the lane must
# output the minimum of its pair, zero = it must output the maximum).
# Written as a bitmask over 4 lanes: bit i = lane i takes the minimum.
#     0x5  = lanes 0,2   0xA = lanes 1,3
#     0x3  = lanes 0,1   0xC = lanes 2,3
#     0x2  = lane 1      0x4 = lane 2
    .section .rodata
    .align  32
.Ldir5:  .quad -1, 0, -1, 0     # 0x5 : stage 1 A, stage 6 (both)
.Ldir10: .quad 0, -1, 0, -1     # 0xA : stage 1 B
.Ldir3:  .quad -1, -1, 0, 0     # 0x3 : stage 2 A, stage 5 (both)
.Ldir12: .quad 0, 0, -1, -1     # 0xC : stage 2 B
.Ldir2:  .quad 0, -1, 0, 0      # 0x2 : stage 3 A
.Ldir4:  .quad 0, 0, -1, 0      # 0x4 : stage 3 B

    .text
sort8:
    shrq    $3, %rdi             # group count = n / 8 (n is a multiple of 8)

    # keep all six direction constants live across the whole loop
    vmovdqa .Ldir5(%rip),  %ymm5
    vmovdqa .Ldir10(%rip), %ymm6
    vmovdqa .Ldir3(%rip),  %ymm7
    vmovdqa .Ldir12(%rip), %ymm8
    vmovdqa .Ldir2(%rip),  %ymm9
    vmovdqa .Ldir4(%rip),  %ymm10

.Lgroup:
    # ---- load the group (only 'long' alignment guaranteed -> unaligned) --
    vmovdqu (%rsi),    %ymm0        # a[g*8 + 0..3]
    vmovdqu 32(%rsi),  %ymm1        # a[g*8 + 4..7]

    # ---------------- stage 1 : permute (1,0,3,2) ------------------------
    # A: pairs (0,1),(2,3) ascending ; B: pairs (4,5),(6,7) descending
    vpermq    $0xB1, %ymm0, %ymm2          # partner values
    vpcmpgtq  %ymm2, %ymm0, %ymm3          # (x > partner)
    vpxor     %ymm5, %ymm3, %ymm3          # fold direction (0x5)
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0   # per-lane compare-exchange

    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpxor     %ymm6, %ymm3, %ymm3          # fold direction (0xA)
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    # ---------------- stage 2 : permute (2,3,0,1) ------------------------
    # A: pairs (0,2),(1,3) ascending ; B: pairs (4,6),(5,7) descending
    vpermq    $0x4E, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpxor     %ymm7, %ymm3, %ymm3          # 0x3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpxor     %ymm8, %ymm3, %ymm3          # 0xC
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    # ---------------- stage 3 : permute (0,2,1,3) ------------------------
    # A: pair (1,2) ascending ; B: pair (5,6) descending (max -> element 4)
    vpermq    $0xD8, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3          # lanes 0,3 compare x>x: no-op
    vpxor     %ymm9, %ymm3, %ymm3          # 0x2
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    vpermq    $0xD8, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpxor     %ymm10, %ymm3, %ymm3         # 0x4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    # ---- stage 4 : full cleaner, pairs (i, i+4), min -> low half ---------
    vmovdqa   %ymm0, %ymm2                 # save original A
    vpcmpgtq  %ymm1, %ymm0, %ymm3          # mask = (A > B)
    vpblendvb %ymm3, %ymm1, %ymm0, %ymm0   # A = min(A, B)
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1   # B = max(A, B)

    # ---------------- stage 5 : permute (2,3,0,1), min->low --------------
    # A: (0,2),(1,3) ; B: (4,6),(5,7) ; identical shape for both halves
    vpermq    $0x4E, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpxor     %ymm7, %ymm3, %ymm3          # 0x3
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpxor     %ymm7, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    # ---------------- stage 6 : permute (1,0,3,2), min->low --------------
    # A: (0,1),(2,3) ; B: (4,5),(6,7) ; identical shape for both halves
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpxor     %ymm5, %ymm3, %ymm3          # 0x5
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm0

    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpxor     %ymm5, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm1

    # ---- store the sorted group and advance to the next one --------------
    vmovdqu  %ymm0, (%rsi)
    vmovdqu  %ymm1, 32(%rsi)
    addq     $64, %rsi
    dec      %rdi
    jne      .Lgroup

    vzeroupper
    ret
    .size   sort8, .-sort8
