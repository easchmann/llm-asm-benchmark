# void sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit signed integers in a[] ascending.
# n is a positive multiple of 8. AT&T syntax, System V, AVX2.
# call-id: 334715

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# --- macro: sort the 4 qword lanes of register \q ascending -------------------
# network: CE(0,1) CE(2,3) | CE(0,2) CE(1,3) | CE(1,2)
# scratch: ymm2 == lane-swapped copy, ymm3 == min, ymm4 == max
        .macro  SORT4 q
        vpermq   $0xB1, \q, %ymm2          # lanes -> [v1 v0 v3 v2]
        vpminsq  %ymm2, \q, %ymm3
        vpmaxsq  %ymm2, \q, %ymm4
        vpblendd $0xAA, %ymm4, %ymm3, \q  # [min01 max01 min23 max23]
        vpermq   $0x4E, \q, %ymm2          # lanes -> [v2 v3 v0 v1]
        vpminsq  %ymm2, \q, %ymm3
        vpmaxsq  %ymm2, \q, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, \q  # [min02 min13 max02 max13]
        vpermq   $0xD8, \q, %ymm2          # lanes -> [v0 v2 v1 v3]
        vpminsq  %ymm2, \q, %ymm3
        vpmaxsq  %ymm2, \q, %ymm4
        vpblendd $0x0C, %ymm3, %ymm4, \q  # [v0 min12 max12 v3]
        .endm

sort8:
        mov     %rdi, %rcx              # n
        shr     $3, %rcx                # number of groups = n / 8
        mov     %rsi, %rdx              # a
        test    %rcx, %rcx
        je      .Ldone

.Lloop:
        vmovdqu  (%rdx), %ymm0           # lanes: a0 a1 a2 a3
        vmovdqu  32(%rdx), %ymm1         # lanes: a4 a5 a6 a7

        SORT4    %ymm0                   # a0..a3 ascending
        SORT4    %ymm1                   # a4..a7 ascending

        vpermq   $0x1B, %ymm1, %ymm1     # reverse half 2 -> bitonic sequence
                                         # (a0 a1 a2 a3 a7 a6 a5 a4)

        # bitonic merge, round 1: CE(i, i+4) ascending; aligned lanes, no shuffle
        vpminsq  %ymm1, %ymm0, %ymm2     # ymm2 = min per lane
        vpmaxsq  %ymm1, %ymm0, %ymm1     # ymm1 = max per lane
        vmovdqa  %ymm2, %ymm0

        # round 2: CE(0,2),(1,3) within each half
        vpermq   $0x4E, %ymm0, %ymm2
        vpminsq  %ymm2, %ymm0, %ymm3
        vpmaxsq  %ymm2, %ymm0, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0
        vpermq   $0x4E, %ymm1, %ymm2
        vpminsq  %ymm2, %ymm1, %ymm3
        vpmaxsq  %ymm2, %ymm1, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm1

        # round 3: CE(0,1),(2,3) within each half
        vpermq   $0xB1, %ymm0, %ymm2
        vpminsq  %ymm2, %ymm0, %ymm3
        vpmaxsq  %ymm2, %ymm0, %ymm4
        vpblendd $0xAA, %ymm4, %ymm3, %ymm0
        vpermq   $0xB1, %ymm1, %ymm2
        vpminsq  %ymm2, %ymm1, %ymm3
        vpmaxsq  %ymm2, %ymm1, %ymm4
        vpblendd $0xAA, %ymm4, %ymm3, %ymm1

        vmovdqu  %ymm0, (%rdx)           # a[0..3] of the group
        vmovdqu  %ymm1, 32(%rdx)         # a[4..7] of the group

        add     $64, %rdx
        sub     $1, %rcx
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8
