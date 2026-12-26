# sort8.S — void sort8(long n, long *a), SysV AMD64, GNU as AT&T syntax.
# Sorts each consecutive group of 8 `long`s of `a` into ascending order, in place.
# Uses AVX2 only (no AVX-512, no calls, no stack frame).
#
# Per group: two ymm registers hold the 8 qwords; a fully unrolled bitonic
# network runs in registers:
#   Phase 1: bitonic-sort V1 = a[0..3] ascending, V2 = a[4..7] descending
#            (3 stages: mixed d1, d2, d1)
#   Phase 2: half-cleaner (distance 4), element-wise min into V1 / max into V2
#   Phase 3: bitonic-merge each half ascending (d2, d1)
#
# Compare-exchange stage primitive (per ymm, qword pairs swapped by vpermq):
#     t = vpermq(y)                 ; swap both pairs of the stage
#     c = vpcmpgtq(y, t)            ; signed 64-bit compare, all-ones/zero qwords
#     c = c XOR DIR                 ; DIR: ones on lanes that must receive the max
#     y = vpblendvb(c, t, y, y)     ; y = c ? t : y
# With DIR=0 on a lane it yields min(y_i, t_i); with DIR=1, max(y_i, t_i).
# (The raw mask alone is NOT a compare-exchange; the DIR XOR is essential,
#  because plain blending with (y > t) gives min on BOTH lanes of a pair.)
#
# Stage direction masks:
#   asc d1 : {0,1,0,1}   asc d2 : {0,0,1,1}   asc mixed d1 : {0,1,1,0}
#     (mixed asc = CE(0,1) ascending, CE(2,3) descending)
#   desc masks are the complements:
#   desc d1: {1,0,1,0}   desc d2: {1,1,0,0}   desc mixed d1: {1,0,0,1}

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        # rdi = n, rsi = a
        movq     %rdi, %rcx             # group count = n / 8 (exact)
        shrq     $3, %rcx
        jz       .Ldone                 # n is guaranteed positive; harmless guard

        # Direction masks (loop-invariant)
        vmovdqa  .LDIR_A1(%rip), %ymm6  # d1 ascending : {0,1,0,1}
        vmovdqa  .LDIR_A2(%rip), %ymm7  # d2 ascending : {0,0,1,1}
        vmovdqa  .LDIR_AM(%rip), %ymm8  # d1 mixed-asc : {0,1,1,0}
        vmovdqa  .LDIR_D1(%rip), %ymm9  # d1 descending: {1,0,1,0}
        vmovdqa  .LDIR_D2(%rip), %ymm10 # d2 descending: {1,1,0,0}
        vmovdqa  .LDIR_DM(%rip), %ymm11 # d1 mixed-desc: {1,0,0,1}

.Lloop:
        vmovdqu   (%rsi), %ymm0         # ymm0 = V1 = a[0..3]
        vmovdqu 32(%rsi), %ymm3         # ymm3 = V2 = a[4..7]

        # ---- Phase 1a: bitonic-sort V1 ascending ----
        # stage d1: CE (0,1) asc, (2,3) desc  (mixed)
        vpermq   $0xB1, %ymm0, %ymm1    # t = [y1,y0,y3,y2]
        vpcmpgtq %ymm1, %ymm0, %ymm2    # c = y > t
        vpxor    %ymm8, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm0

        # stage d2: CE (0,2) asc, (1,3) asc
        vpermq   $0x4E, %ymm0, %ymm1    # t = [y2,y3,y0,y1]
        vpcmpgtq %ymm1, %ymm0, %ymm2
        vpxor    %ymm7, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm0

        # stage d1: CE (0,1) asc, (2,3) asc
        vpermq   $0xB1, %ymm0, %ymm1
        vpcmpgtq %ymm1, %ymm0, %ymm2
        vpxor    %ymm6, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm0

        # ---- Phase 1b: bitonic-sort V2 descending ----
        # stage d1: CE (0,1) desc, (2,3) asc  (mixed)
        vpermq   $0xB1, %ymm3, %ymm1
        vpcmpgtq %ymm1, %ymm3, %ymm2
        vpxor    %ymm11, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm3, %ymm3

        # stage d2: CE (0,2) desc, (1,3) desc
        vpermq   $0x4E, %ymm3, %ymm1
        vpcmpgtq %ymm1, %ymm3, %ymm2
        vpxor    %ymm10, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm3, %ymm3

        # stage d1: CE (0,1) desc, (2,3) desc
        vpermq   $0xB1, %ymm3, %ymm1
        vpcmpgtq %ymm1, %ymm3, %ymm2
        vpxor    %ymm9, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm3, %ymm3

        # ---- Phase 2: half-cleaner, distance 4, ascending ----
        vpcmpgtq %ymm3, %ymm0, %ymm2    # c = V1 > V2 (element-wise, lanes pair up)
        vpblendvb %ymm2, %ymm3, %ymm0, %ymm4  # mins = c ? V2 : V1
        vpblendvb %ymm2, %ymm0, %ymm3, %ymm5  # maxs = c ? V1 : V2

        # ---- Phase 3a: bitonic-merge mins ascending ----
        # stage d2: CE (0,2) asc, (1,3) asc
        vpermq   $0x4E, %ymm4, %ymm1
        vpcmpgtq %ymm1, %ymm4, %ymm2
        vpxor    %ymm7, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm4, %ymm4

        # stage d1: CE (0,1) asc, (2,3) asc
        vpermq   $0xB1, %ymm4, %ymm1
        vpcmpgtq %ymm1, %ymm4, %ymm2
        vpxor    %ymm6, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm4, %ymm4

        # ---- Phase 3b: bitonic-merge maxs ascending ----
        vpermq   $0x4E, %ymm5, %ymm1
        vpcmpgtq %ymm1, %ymm5, %ymm2
        vpxor    %ymm7, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm5, %ymm5

        vpermq   $0xB1, %ymm5, %ymm1
        vpcmpgtq %ymm1, %ymm5, %ymm2
        vpxor    %ymm6, %ymm2, %ymm2
        vpblendvb %ymm2, %ymm1, %ymm5, %ymm5

        # ---- Store the sorted group ----
        vmovdqu  %ymm4,   (%rsi)        # a[0..3] = the 4 smallest, ascending
        vmovdqu  %ymm5, 32(%rsi)        # a[4..7] = the 4 largest, ascending

        addq     $64, %rsi              # next group (8 longs)
        decq     %rcx
        jnz      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

# ---------------------------------------------------------------------------
# Direction masks: all-ones qwords mark the lane receiving the max of its pair.
# ---------------------------------------------------------------------------
        .section .rodata
        .balign 32
.LDIR_A1: .quad 0, -1, 0, -1        # {0,1,0,1}
.LDIR_A2: .quad 0, 0, -1, -1        # {0,0,1,1}
.LDIR_AM: .quad 0, -1, -1, 0        # {0,1,1,0}
.LDIR_D1: .quad -1, 0, -1, 0        # {1,0,1,0}
.LDIR_D2: .quad -1, -1, 0, 0        # {1,1,0,0}
.LDIR_DM: .quad -1, 0, 0, -1        # {1,0,0,1}

        .text
