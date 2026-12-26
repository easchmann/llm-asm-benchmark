/* sort8.S -- sort each consecutive group of 8 signed 64-bit elements
 *            ("long") into ascending order, in place.
 *
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (array of n longs)
 *
 * Algorithm: Batcher's bitonic sorting network for 8 elements
 * (6 comparator layers, 24 compare-exchanges), applied independently
 * to each consecutive 8-element block, i.e. every 64 bytes:
 *
 *      ymm0 = a0 a1 a2 a3      ymm1 = a4 a5 a6 a7
 *
 * Layer structure:
 *   L1: (0,1)^ (2,3)v      | (4,5)^ (6,7)v
 *   L2: (0,2)^ (1,3)^      | (4,6)v (5,7)v
 *   L3: (0,1)^ (2,3)^      | (4,5)v (6,7)v     -> first 4 ascending,
 *                                                last 4 descending
 *   L4: (0,4)^ (1,5)^ (2,6)^ (3,7)^
 *   L5: (0,2)^ (1,3)^      | (4,6)^ (5,7)^
 *   L6: (0,1)^ (2,3)^      | (4,5)^ (6,7)^    -> fully ascending
 *
 * '^'/'v' denote ascending/descending comparators (min->lower lane,
 * max->upper lane).  Each layer is executed with AVX2 ops:
 *   vpermilpd/vpermq to align pairs, vpminsq/vpmaxsq do the compare,
 *   vpblendd writes the results back (immediates select whole qwords,
 *   so 64-bit values are never mixed across halves).
 *
 * Only AVX/AVX2 instructions are used (no AVX-512).  Leaf function:
 * no calls, no stack frame, no callee-saved registers touched.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        shrq    $3, %rdi                /* number of 8-element blocks    */
        je      .Ldone                  /* safety: degenerate n == 0     */

        .p2align 4
.Lblock:
        vmovdqu (%rsi),  %ymm0          /* ymm0 = a0 a1 a2 a3            */
        vmovdqu 32(%rsi), %ymm1         /* ymm1 = a4 a5 a6 a7            */

        /* ---- L1: (0,1)^ (2,3)v  (4,5)^ (6,7)v ---------------------- */
        vpermilpd $0x55, %ymm0, %ymm2   /* ymm2 = (a1, a0, a3, a2)       */
        vpminsq   %ymm2, %ymm0, %ymm3   /* ymm3 = (m01, m01, m23, m23)   */
        vpmaxsq   %ymm2, %ymm0, %ymm4   /* ymm4 = (M01, M01, M23, M23)   */
        vpblendd  $0x3C, %ymm4, %ymm3, %ymm0   /* (m01, M01, M23, m23)   */
        vpermilpd $0x55, %ymm1, %ymm2
        vpminsq   %ymm2, %ymm1, %ymm3
        vpmaxsq   %ymm2, %ymm1, %ymm4
        vpblendd  $0x3C, %ymm4, %ymm3, %ymm1   /* (m45, M45, M67, m67)   */

        /* ---- L2: (0,2)^ (1,3)^  (4,6)v (5,7)v ---------------------- */
        vpermq  $0x4E, %ymm0, %ymm2     /* ymm2 = (a2, a3, a0, a1)       */
        vpminsq %ymm2, %ymm0, %ymm3     /* ymm3 = (m02, m13, m02, m13)   */
        vpmaxsq %ymm2, %ymm0, %ymm4     /* ymm4 = (M02, M13, M02, M13)   */
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0    /* (m02, m13, M02, M13)   */
        vpermq  $0x4E, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm4
        vpblendd $0x0F, %ymm4, %ymm3, %ymm1    /* (M46, M57, m46, m57)   */

        /* ---- L3: (0,1)^ (2,3)^  (4,5)v (6,7)v ----------------------
           first four now sorted ascending, last four descending      */
        vpermilpd $0x55, %ymm0, %ymm2
        vpminsq   %ymm2, %ymm0, %ymm3
        vpmaxsq   %ymm2, %ymm0, %ymm4
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm0   /* (m01, M01, m23, M23)   */
        vpermilpd $0x55, %ymm1, %ymm2
        vpminsq   %ymm2, %ymm1, %ymm3
        vpmaxsq   %ymm2, %ymm1, %ymm4
        vpblendd  $0x33, %ymm4, %ymm3, %ymm1   /* (M45, m45, M67, m67)   */

        /* ---- L4: (0,4)^ (1,5)^ (2,6)^ (3,7)^ ----------------------- */
        vmovdqa %ymm0, %ymm2
        vpminsq %ymm1, %ymm0, %ymm0     /* ymm0 = row of pairwise minima */
        vpmaxsq %ymm1, %ymm2, %ymm1     /* ymm1 = row of pairwise maxima */

        /* ---- L5: (0,2)^ (1,3)^  (4,6)^ (5,7)^ ---------------------- */
        vpermq  $0x4E, %ymm0, %ymm2
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0
        vpermq  $0x4E, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm1

        /* ---- L6: (0,1)^ (2,3)^  (4,5)^ (6,7)^ ---------------------- */
        vpermilpd $0x55, %ymm0, %ymm2
        vpminsq   %ymm2, %ymm0, %ymm3
        vpmaxsq   %ymm2, %ymm0, %ymm4
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm0
        vpermilpd $0x55, %ymm1, %ymm2
        vpminsq   %ymm2, %ymm1, %ymm3
        vpmaxsq   %ymm2, %ymm1, %ymm4
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm1

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi
        decq    %rdi
        jne     .Lblock

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
