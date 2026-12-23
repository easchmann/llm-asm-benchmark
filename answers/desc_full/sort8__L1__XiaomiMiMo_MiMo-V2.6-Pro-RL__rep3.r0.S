/*  void sort8(long n, long *a);
 *
 *  Every group of 8 consecutive elements is sorted in place (ascending).
 *  n is a positive multiple of 8, therefore no remainder handling is needed.
 *
 *  Implementation:
 *  8 x 64-bit values are kept in two 256-bit AVX2 registers
 *      ymm0 = a[8g+0 .. 8g+3]      ymm1 = a[8g+4 .. 8g+7]
 *  and a sorting network is executed on them:
 *      - sort the lower 4 with a 5-comparator network
 *      - sort the upper 4 with a 5-comparator network
 *      - reverse the upper register  -> bitonic sequence
 *      - 12-comparator bitonic merge (stage 1 is lane-wise min/max
 *        across the two registers, stages 2 and 3 are inside the
 *        registers)
 *
 *  A comparator between two lanes of one register is realised as
 *      P = swap(reg)                       (vpermq)
 *      M = (reg > P)                       (vpcmpgtq, signed 64 bit)
 *      G = reg ^ P
 *      M = M ^ msk                         (msk marks the lanes that
 *                                           must end up with the larger
 *                                           value)
 *      reg ^= G & M
 *  which puts the smaller value in the lower lane and the larger
 *  value in the higher lane of every compared transposition.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* One round of disjoint comparator pairs on a 4-lane vector.
   shf : vpermq permutation that transposes the compared lanes
   msk : all-ones qword in every lane that must receive the larger value */
.macro  ROUND reg, shf, tmp, cm, msk
        vpermq   $\shf,  %\reg, %\tmp
        vpcmpgtq %\tmp,  %\reg, %\cm
        vpxor    %\tmp,  %\reg, %\tmp
        vpxor    %\msk,  %\cm,  %\cm
        vpand    %\cm,  %\tmp, %\tmp
        vpxor    %\tmp,  %\reg, %\reg
.endm

/* lane-wise minimum into lo, lane-wise maximum into hi */
.macro  MINMAX lo, hi, t, cm
        vpcmpgtq %\hi, %\lo, %\cm
        vpxor    %\hi, %\lo, %\t
        vpand    %\cm, %\t,  %\t
        vpxor    %\t,  %\lo, %\lo
        vpxor    %\t,  %\hi, %\hi
.endm

sort8:                                  /* rdi = n, rsi = a */
        shl     $3, %rdi                /* rdi = 8*n (byte count)          */
        lea     (%rsi,%rdi), %rdx       /* one past the last group         */

        vmovdqu .Lmax13(%rip), %ymm4    /* lanes 1 and 3 = larger value    */
        vmovdqu .Lmax23(%rip), %ymm5    /* lanes 2 and 3 = larger value    */
        vmovdqu .Lmax2(%rip),  %ymm6    /* lane  2     = larger value      */

.Lgroup:
        vmovdqu (%rsi),   %ymm0         /* a[8g+0 .. 8g+3]                 */
        vmovdqu 32(%rsi), %ymm1         /* a[8g+4 .. 8g+7]                 */

        /* ---- sort the 4 lower elements ---- */
        ROUND   ymm0, 0xb1, ymm2, ymm3, ymm4    /* (0,1),(2,3)            */
        ROUND   ymm0, 0x4e, ymm2, ymm3, ymm5    /* (0,2),(1,3)            */
        ROUND   ymm0, 0xd8, ymm2, ymm3, ymm6    /* (1,2)                  */

        /* ---- sort the 4 upper elements ---- */
        ROUND   ymm1, 0xb1, ymm2, ymm3, ymm4
        ROUND   ymm1, 0x4e, ymm2, ymm3, ymm5
        ROUND   ymm1, 0xd8, ymm2, ymm3, ymm6

        /* ---- reverse the upper half -> bitonic sequence ---- */
        vpermq  $0x1b, %ymm1, %ymm1

        /* ---- bitonic merge ---- */
        MINMAX  ymm0, ymm1, ymm2, ymm3          /* (i,i+4), min -> ymm0    */
        ROUND   ymm0, 0x4e, ymm2, ymm3, ymm5    /* (0,2),(1,3)            */
        ROUND   ymm1, 0x4e, ymm2, ymm3, ymm5    /* (0,2),(1,3)            */
        ROUND   ymm0, 0xb1, ymm2, ymm3, ymm4    /* (0,1),(2,3)            */
        ROUND   ymm1, 0xb1, ymm2, ymm3, ymm4    /* (0,1),(2,3)            */

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        add     $64, %rsi
        cmp     %rdx, %rsi
        jb      .Lgroup

        ret
        .size   sort8, .-sort8

        .section .rodata
        .align  32
.Lmax13:                                /* larger value in lanes 1 and 3  */
        .quad   0, -1, 0, -1
.Lmax23:                                /* larger value in lanes 2 and 3  */
        .quad   0, 0, -1, -1
.Lmax2:                                 /* larger value in lane 2         */
        .quad   0, 0, -1, 0

        .section .note.GNU-stack,"",@progbits
