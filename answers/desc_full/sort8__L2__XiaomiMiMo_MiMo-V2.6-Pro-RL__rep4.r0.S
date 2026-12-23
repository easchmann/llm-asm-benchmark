/*
 * void sort8(long n, long *a);
 *
 * System V ABI:   %rdi = n (a positive multiple of 8), %rsi = &a[0]
 *
 * The 8 elements of each group are processed with two 256 bit registers
 *     %ymm0 = (a0 a1 a2 a3)      %ymm1 = (a4 a5 a6 a7)
 * and a sorting network:
 *
 *   sort the two halves (4 element sorting network)
 *       (0,1) (2,3) ; (0,2) (1,3) ; (1,2)          [and the same for 4..7]
 *   bitonic merge of the two sorted halves
 *       (0,7) (1,6) (2,5) (3,4)  ("half cleaner", second half taken reversed)
 *       (0,2) (1,3) (4,6) (5,7)
 *       (0,1) (2,3) (4,5) (6,7)
 *
 * Every stage of the network consists of disjoint comparators, so the whole
 * stage is evaluated lane wise with
 *      vpermq    : align the two members of each pair into the same lane
 *      vpcmpgtq  : 64 bit signed comparison (AVX2)
 *      vpxor     : flip the polarity where the *maximum* has to be kept
 *      vpblendvb : select the sorted value
 */

        .macro  PSORT  R, T, C, POL, P
        vpermq          $\P,   %\R,   %\T      /* partner of every lane      */
        vpcmpgtq        %\R,   %\T,   %\C      /* set iff partner > value    */
        vpxor           %\POL, %\C,   %\C      /* flip lanes that need max   */
        vpblendvb       %\C,   %\R,   %\T, %\R /* keep the right one         */
        .endm

        .text
        .p2align 4
        .globl  sort8
        .type   sort8, @function
sort8:
        /* lane polarity masks (all-ones in the lanes that must keep max) */
        vmovdqu         .LpolA(%rip), %ymm6     /* lanes 1,3 -> maximum */
        vmovdqu         .LpolC(%rip), %ymm7     /* lanes 2,3 -> maximum */
        vmovdqu         .Lpol4(%rip), %ymm8     /* lane  2   -> maximum */

        leaq            (%rsi,%rdi,8), %rdi     /* one byte past the end   */

        .p2align 4
.Lloop:
        vmovdqu         (%rsi),   %ymm0         /* a0 a1 a2 a3 */
        vmovdqu         32(%rsi), %ymm1         /* a4 a5 a6 a7 */

        /* ---- sort the low half ---- */
        PSORT           ymm0, ymm2, ymm3, ymm6, 0xb1   /* (0,1)(2,3) */
        PSORT           ymm0, ymm2, ymm3, ymm7, 0x4e   /* (0,2)(1,3) */
        PSORT           ymm0, ymm2, ymm3, ymm8, 0xd8   /* (1,2)      */

        /* ---- sort the high half ---- */
        PSORT           ymm1, ymm2, ymm3, ymm6, 0xb1   /* (4,5)(6,7) */
        PSORT           ymm1, ymm2, ymm3, ymm7, 0x4e   /* (4,6)(5,7) */
        PSORT           ymm1, ymm2, ymm3, ymm8, 0xd8   /* (5,6)      */

        /* ---- bitonic half cleaner: compare a_i with a_{7-i} ---- */
        vpermq          $0x1b, %ymm1, %ymm2     /* a7 a6 a5 a4           */
        vpcmpgtq        %ymm0, %ymm2, %ymm3     /* set iff a_i < a_{7-i} */
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm5   /* the maxima      */
        vpermq          $0x1b, %ymm5, %ymm1     /* a4 a5 a6 a7           */
        vpblendvb       %ymm3, %ymm0, %ymm2, %ymm0   /* the minima      */

        /* ---- remaining two levels of the bitonic merge ---- */
        PSORT           ymm0, ymm2, ymm3, ymm7, 0x4e   /* (0,2)(1,3) */
        PSORT           ymm1, ymm2, ymm3, ymm7, 0x4e   /* (4,6)(5,7) */
        PSORT           ymm0, ymm2, ymm3, ymm6, 0xb1   /* (0,1)(2,3) */
        PSORT           ymm1, ymm2, ymm3, ymm6, 0xb1   /* (4,5)(6,7) */

        vmovdqu         %ymm0, (%rsi)
        vmovdqu         %ymm1, 32(%rsi)

        addq            $64, %rsi
        cmpq            %rdi, %rsi
        jb              .Lloop

        vzeroupper
        ret
        .size   sort8, .-sort8


        .section        .rodata
        .align  32
.LpolA: .quad   0, -1, 0, -1            /* (0,1)(2,3): max in lanes 1,3 */
.LpolC: .quad   0, 0, -1, -1            /* (0,2)(1,3): max in lanes 2,3 */
.Lpol4: .quad   0, 0, -1, 0             /* (1,2)     : max in lane   2  */
