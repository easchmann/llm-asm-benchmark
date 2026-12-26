# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Sorts each consecutive group of 8 int64 elements of a[] into ascending
# order, in place.  n is a positive multiple of 8.
#
# Strategy: a completely branch-free bitonic sorting network on 8 elements,
# evaluated in two AVX2 ymm registers (lo = a[0..3], hi = a[4..7]):
#
#   1. sort lo ascending, sort hi ascending          (full 4-element bitonic sort)
#   2. reverse the qword lanes of hi                 ([lo|hi] becomes a bitonic
#                                                     "mountain" of 8 elements)
#   3. half-cleaner at distance 4                    (min->lo, max->hi elementwise;
#                                                     all lo <= all hi afterwards,
#                                                     each half bitonic)
#   4. bitonic merge of lo (dist 2, dist 1) and of hi (dist 2, dist 1)
#   5. store lo, hi back
#
# A per-vector compare-exchange pair is realised with
#   t = permuted copy, m = vpcmpgtq(x,t), u = min = blend(x,t,m),
#   v = max = blend(t,x,m), final = vpblendvb(mask, u, v, x)
# where the mask constants (below) decide which lanes take the minimum and
# which the maximum.  Only signed 64-bit compares and unconditional selects
# are used, so no overflow can occur and control flow is data-independent.
#
# Registers: SysV -> n in %rdi, a in %rsi.  %rsi walks the array in 64-byte
# steps, %rcx is the group counter n/8.  All used registers are caller-saved.
# ---------------------------------------------------------------------------

    .text

    .globl  sort8
    .type   sort8, @function

# ---- macro: sort the 4 qword lanes of \v ascending (bitonic network) ----
# clobbers %ymm2 (temp), %ymm3 (compare mask), %ymm4 (min), %ymm5 (max)
    .macro SORT4 v

        # s1: distance 1 -- lanes (0,1) ascending, lanes (2,3) descending
        vpermq    $0xb1, \v, %ymm2              # t = [x1,x0,x3,x2]
        vpcmpgtq  %ymm2, \v, %ymm3              # m = (x > t), signed
        vpblendvb %ymm3, %ymm2, \v, %ymm4       # u = min(x,t)
        vpblendvb %ymm3, \v, %ymm2, %ymm5       # v = max(x,t)
        vpblendvb %ymm8, %ymm4, %ymm5, \v       # [min01, max01, max23, min23] (bitonic)

        # s2: distance 2 -- min goes to the lower lane
        vpermq    $0x4e, \v, %ymm2              # t = [x2,x3,x0,x1]
        vpcmpgtq  %ymm2, \v, %ymm3
        vpblendvb %ymm3, %ymm2, \v, %ymm4
        vpblendvb %ymm3, \v, %ymm2, %ymm5
        vpblendvb %ymm7, %ymm4, %ymm5, \v       # [min02, min13, max02, max13]

        # s3: distance 1 -- min goes to the lower lane
        vpermq    $0xb1, \v, %ymm2              # t = [x1,x0,x3,x2]
        vpcmpgtq  %ymm2, \v, %ymm3
        vpblendvb %ymm3, %ymm2, \v, %ymm4
        vpblendvb %ymm3, \v, %ymm2, %ymm5
        vpblendvb %ymm6, %ymm4, %ymm5, \v       # fully ascending
    .endm

# ---- macro: bitonic merge of a bitonic 4-lane vector, ascending ----
    .macro MERGE4 v
        vpermq    $0x4e, \v, %ymm2
        vpcmpgtq  %ymm2, \v, %ymm3
        vpblendvb %ymm3, %ymm2, \v, %ymm4
        vpblendvb %ymm3, \v, %ymm2, %ymm5
        vpblendvb %ymm7, %ymm4, %ymm5, \v       # distance 2

        vpermq    $0xb1, \v, %ymm2
        vpcmpgtq  %ymm2, \v, %ymm3
        vpblendvb %ymm3, %ymm2, \v, %ymm4
        vpblendvb %ymm3, \v, %ymm2, %ymm5
        vpblendvb %ymm6, %ymm4, %ymm5, \v       # distance 1
    .endm

sort8:
    # %rdi = n (positive multiple of 8), %rsi = a
    mov       %rdi, %rcx
    shr       $3, %rcx                      # number of groups = n/8
    test      %rcx, %rcx
    jz        .Ldone                        # defensive: n == 0 -> nothing to do

    vmovdqa   .LmA(%rip), %ymm6             # final-selection mask for s3 (u at lanes 0,2)
    vmovdqa   .LmB(%rip), %ymm7             # final-selection mask for s2 (u at lanes 0,1)
    vmovdqa   .LmC(%rip), %ymm8             # final-selection mask for s1 (u at lanes 0,3)

.Lloop:
    vmovdqu   (%rsi), %ymm0                 # lo = a[8k .. 8k+3]
    vmovdqu   32(%rsi), %ymm1               # hi = a[8k+4 .. 8k+7]

    SORT4     %ymm0                         # sort lo  ascending
    SORT4     %ymm1                         # sort hi  ascending

    vpermq    $0x1b, %ymm1, %ymm1           # reverse hi -> [lo|hi] is a bitonic mountain

    # half-cleaner, distance 4: elementwise min -> lo, max -> hi
    vpcmpgtq  %ymm1, %ymm0, %ymm3           # m = (lo > hi)
    vpblendvb %ymm3, %ymm1, %ymm0, %ymm2    # t = min(lo, hi)
    vpblendvb %ymm3, %ymm0, %ymm1, %ymm4    # u = max(lo, hi)
    vmovdqa   %ymm2, %ymm0                  # lo = minima
    vmovdqa   %ymm4, %ymm1                  # hi = maxima

    MERGE4    %ymm0                         # bitonic merge of lo (ascending)
    MERGE4    %ymm1                         # bitonic merge of hi (ascending)

    vmovdqu   %ymm0, (%rsi)                 # store a[8k .. 8k+3]
    vmovdqu   %ymm1, 32(%rsi)               # store a[8k+4 .. 8k+7]

    add       $64, %rsi                     # next group
    dec       %rcx
    jnz       .Lloop

.Ldone:
    vzeroupper
    ret

    .size     sort8, .-sort8

# Selection-mask constants for vpblendvb (uses the MSB of each byte).
# A: "u" (minima) survive at qword lanes 0 and 2 -- s3: [min, max, min, max]
# B: "u" survives at lanes 0 and 1           -- s2: [min, min, max, max]
# C: "u" survives at lanes 0 and 3           -- s1: [min, max, max, min]
    .section .rodata
    .balign  32
.LmA:
    .quad 0xFFFFFFFFFFFFFFFF, 0x0000000000000000
    .quad 0xFFFFFFFFFFFFFFFF, 0x0000000000000000
.LmB:
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF
    .quad 0x0000000000000000, 0x0000000000000000
.LmC:
    .quad 0xFFFFFFFFFFFFFFFF, 0x0000000000000000
    .quad 0x0000000000000000, 0xFFFFFFFFFFFFFFFF
