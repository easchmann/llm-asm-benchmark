#
# sort8(long n, long *a)  --  System V x86-64, GNU/AT&T syntax, AVX2
#
# Sorts the array in place, 8 elements at a time, using an in-register
# bitonic sorting network that runs entirely in two YMM registers:
#
#   YMM0 low  : a[g*8+0 .. g*8+3]      (positions 0..3)
#   YMM1 high : a[g*8+4 .. g*8+7]      (positions 4..7)
#
# Phase 1 (per register): bitonic 4-sort, ascending for YMM0,
# descending for YMM1 -> the 8-element sequence is bitonic.
#   stage 1 : CE(0,1)asc CE(2,3)desc       [YMM0]   CE(4,5)desc CE(6,7)asc [YMM1]
#   stage 2 : CE(0,2)asc CE(1,3)asc        [YMM0]   CE(4,6)desc CE(5,7)desc [YMM1]
#   stage 3 : CE(0,1)asc CE(2,3)asc        [YMM0]   CE(4,5)desc CE(6,7)desc [YMM1]
#
# Phase 2 (bitonic merge, all comparators ascending, min -> low half):
#   merge 1 : CE(i, i+4)                    cross-register pair (YMM0 lane i, YMM1 lane i)
#   merge 2 : CE(j, j+2) inside each register
#   merge 3 : CE(j, j+1) inside each register
#
# Compare-exchange primitive per stage:
#   T   = vpermq(R, imm)        lane-swapped view of R
#   C   = vpcmpgtq(R, T)        signed qword compare, all-ones/all-zeros mask
#   MN  = vpblendvb(R, T, C)    pairwise minima
#   MX  = vpblendvb(T, R, C)    pairwise maxima
#   R   = vpblendd(MN, MX, imm) select min/max per lane to realize the
#                               required direction (asc/desc) of this stage
#
    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    # %rdi = n (positive multiple of 8), %rsi = a
    sarq    $3, %rdi                # group count = n / 8

.Lgroup_loop:
    vmovdqu   (%rsi), %ymm0         # X = a[8g .. 8g+3]
    vmovdqu  32(%rsi), %ymm1        # Y = a[8g+4 .. 8g+7]

    # ---------- Phase 1, stage 1 ----------
    vpermq   $0xB1, %ymm0, %ymm4    # T = [x1,x0,x3,x2]
    vpcmpgtq %ymm4, %ymm0, %ymm5    # C = X > T
    vpblendvb %ymm4, %ymm0, %ymm5, %ymm2   # MN = pairwise minima
    vpblendvb %ymm0, %ymm4, %ymm5, %ymm3   # MX = pairwise maxima
    vpblendd $0x3C, %ymm3, %ymm2, %ymm0    # [min01,max01,max23,min23] asc(0,1)/desc(2,3)

    vpermq   $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm4, %ymm1, %ymm5, %ymm2
    vpblendvb %ymm1, %ymm4, %ymm5, %ymm3
    vpblendd $0xC3, %ymm3, %ymm2, %ymm1    # [max01,min01,min23,max23] desc(0,1)/asc(2,3)

    # ---------- Phase 1, stage 2 (distance 2) ----------
    vpermq   $0x4E, %ymm0, %ymm4    # T = [x2,x3,x0,x1]
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm4, %ymm0, %ymm5, %ymm2
    vpblendvb %ymm0, %ymm4, %ymm5, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0    # [min02,min13,max02,max13] ascending

    vpermq   $0x4E, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm4, %ymm1, %ymm5, %ymm2
    vpblendvb %ymm1, %ymm4, %ymm5, %ymm3
    vpblendd $0x0F, %ymm3, %ymm2, %ymm1    # [max02,max13,min02,min13] descending

    # ---------- Phase 1, stage 3 ----------
    vpermq   $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm4, %ymm0, %ymm5, %ymm2
    vpblendvb %ymm0, %ymm4, %ymm5, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0    # [min01,max01,min23,max23] ascending -> X sorted

    vpermq   $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm4, %ymm1, %ymm5, %ymm2
    vpblendvb %ymm1, %ymm4, %ymm5, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm1    # [max01,min01,max23,min23] descending -> Y sorted

    # ---------- Merge, stage 1 (distance 4, cross-register) ----------
    vpcmpgtq %ymm1, %ymm0, %ymm5           # C = X > Y (lane-aligned pairs (i, i+4))
    vpblendvb %ymm0, %ymm1, %ymm5, %ymm2   # B = C ? X : Y = maxima     -> YMM2
    vpblendvb %ymm1, %ymm0, %ymm5, %ymm0   # A = C ? Y : X = minima     -> YMM0

    # ---------- Merge, stage 2 (distance 2, ascending, both halves) ----------
    vpermq   $0x4E, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm4, %ymm0, %ymm5, %ymm1
    vpblendvb %ymm0, %ymm4, %ymm5, %ymm3
    vpblendd $0xF0, %ymm3, %ymm1, %ymm0    # min -> lanes 0,1 ; max -> lanes 2,3

    vpermq   $0x4E, %ymm2, %ymm4
    vpcmpgtq %ymm4, %ymm2, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm5, %ymm1
    vpblendvb %ymm2, %ymm4, %ymm5, %ymm3
    vpblendd $0xF0, %ymm3, %ymm1, %ymm2

    # ---------- Merge, stage 3 (distance 1, ascending, both halves) ----------
    vpermq   $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm4, %ymm0, %ymm5, %ymm1
    vpblendvb %ymm0, %ymm4, %ymm5, %ymm3
    vpblendd $0xCC, %ymm3, %ymm1, %ymm0    # [min01, max01, min23, max23]

    vpermq   $0xB1, %ymm2, %ymm4
    vpcmpgtq %ymm4, %ymm2, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm5, %ymm1
    vpblendvb %ymm2, %ymm4, %ymm5, %ymm3
    vpblendd $0xCC, %ymm3, %ymm1, %ymm2

    # ---------- store the sorted group ----------
    vmovdqu  %ymm0,   (%rsi)               # 4 smallest, ascending
    vmovdqu  %ymm2, 32(%rsi)               # 4 largest,  ascending
    addq     $64, %rsi
    decq     %rdi
    jne      .Lgroup_loop

    vzeroupper
    ret
    .size   sort8, .-sort8
