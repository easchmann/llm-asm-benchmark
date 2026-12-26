/* sort8.S -- sort8(long n, long *a)
 *
 * Sorts each block of 8 consecutive 64-bit signed integers (long)
 * into ascending order, in place.  n is a positive multiple of 8.
 *
 * AVX2 bitonic network over two 256-bit registers per group:
 *   A = a[0..3], B = a[4..7].
 * Each compare-exchange uses vpcmpgtq and a lane blend built from
 * vpand/vpandn/vpor:  out = (src & mu) | (other & ~mu).
 *
 * Network (22 comparators):
 *   sort A ascending :  (0,1)(2,3)   (0,2)(1,3)   (1,2)
 *   sort B descending:  (4,5)(6,7)   (4,6)(5,7)   (5,6)
 *   merge            :  (0,4)(1,5)(2,6)(3,7)
 *                       (0,2)(1,3)(4,6)(5,7)
 *                       (0,1)(2,3)(4,5)(6,7)
 *
 * mu = d XOR const, where the const carries all-ones on the lanes that
 * must receive the max; d_i = (my value > partner value).
 * For the single middle comparator (1,2) the pair condition is broadcast
 * with vpermq imm 0xD4 (selectors [0,1,1,3]).
 *
 * GNU assembler, AT&T syntax, System V ABI: rdi = n, rsi = a.
 */
        .text
        .p2align 5
        .globl  sort8
        .type   sort8, @function
sort8:
        lea     .Lmasks(%rip), %rax
        vmovdqu (%rax), %ymm5           /* P13: ones in lanes 1,3 */
        vmovdqu 32(%rax), %ymm6         /* P23: ones in lanes 2,3 */
        vmovdqu 64(%rax), %ymm7         /* P01: ones in lanes 0,1 */
        vmovdqu 96(%rax), %ymm8         /* P02: ones in lanes 0,2 */
        vmovdqu 128(%rax), %ymm9        /* P1 : ones in lane  1   */
        lea     (%rsi,%rdi,8), %rdx     /* one past last byte: a + 8n */
        cmpq    %rdx, %rsi
        jae     .Ldone

.Lloop:
        vmovdqu (%rsi), %ymm0           /* A = a[0..3] */
        vmovdqu 32(%rsi), %ymm1         /* B = a[4..7] */

        /* ---- sort A ascending ---- */
        /* (0,1)(2,3): mins at lanes 0,2 -> flip max lanes 1,3 */
        vpermq  $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor   %ymm5, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm0, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm0

        /* (0,2)(1,3): mins at lanes 0,1 -> flip lanes 2,3 */
        vpermq  $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor   %ymm6, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm0, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm0

        /* (1,2): single middle comparator */
        vpermq  $0xD8, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpermq  $0xD4, %ymm3, %ymm3     /* broadcast pair condition */
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm0, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm0

        /* ---- sort B descending ---- */
        /* (4,5)(6,7): maxes at lanes 0,2 -> flip lanes 0,2 */
        vpermq  $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor   %ymm8, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm1, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm1

        /* (4,6)(5,7): maxes at lanes 0,1 -> flip lanes 0,1 */
        vpermq  $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor   %ymm7, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm1, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm1

        /* (5,6): max at lane 1 -> flip lane 1 */
        vpermq  $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor   %ymm9, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm1, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm1

        /* ---- bitonic merge stage 1: pairs (i, i+4), min -> low half ---- */
        vpcmpgtq %ymm1, %ymm0, %ymm3    /* d = A > B, per lane */
        vpand   %ymm3, %ymm0, %ymm4     /* A & d */
        vpand   %ymm3, %ymm1, %ymm2     /* B & d */
        vpandn  %ymm1, %ymm3, %ymm1     /* B & ~d */
        vpandn  %ymm0, %ymm3, %ymm0     /* A & ~d */
        vpor    %ymm2, %ymm0, %ymm0     /* A = mins */
        vpor    %ymm1, %ymm4, %ymm1     /* B = maxes */

        /* ---- merge stage 2: (0,2)(1,3) / (4,6)(5,7), ascending ---- */
        vpermq  $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor   %ymm6, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm0, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm0

        vpermq  $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor   %ymm6, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm1, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm1

        /* ---- merge stage 3: (0,1)(2,3) / (4,5)(6,7), ascending ---- */
        vpermq  $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor   %ymm5, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm0, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm0

        vpermq  $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor   %ymm5, %ymm3, %ymm3
        vpand   %ymm3, %ymm2, %ymm4
        vpandn  %ymm1, %ymm3, %ymm2
        vpor    %ymm4, %ymm2, %ymm1

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

/* qword lane constants (first quad = lane 0) */
        .section .rodata
        .p2align 5
.Lmasks:
        .quad   0, -1, 0, -1    /* P13 */
        .quad   0, 0, -1, -1    /* P23 */
        .quad   -1, -1, 0, 0    /* P01 */
        .quad   -1, 0, -1, 0    /* P02 */
        .quad   0, -1, 0, 0     /* P1  */
        .section        .note.GNU-stack,"",@progbits
