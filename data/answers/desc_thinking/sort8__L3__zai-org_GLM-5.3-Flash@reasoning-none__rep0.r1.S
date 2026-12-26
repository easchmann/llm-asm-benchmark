/* sort8.S -- sort every consecutive group of 8 signed 64-bit elements
 *            of a[] ("long") into ascending order, in place.
 *
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (n longs)
 *
 * Algorithm: Batcher's bitonic sorting network for 8 elements
 * (6 comparator layers, 24 compare-exchanges), applied independently
 * to each consecutive 8-element block (64 bytes at a time):
 *
 *      ymm0 = a0 a1 a2 a3      ymm1 = a4 a5 a6 a7
 *
 * Layer structure ('^' ascending, 'v' descending comparator):
 *   L1: (0,1)^ (2,3)v  |  (4,5)^ (6,7)v
 *   L2: (0,2)^ (1,3)^  |  (4,6)v (5,7)v
 *   L3: (0,1)^ (2,3)^  |  (4,5)v (6,7)v   -> [0..3] ascending,
 *                                            [4..7] descending
 *   L4: (0,4)^ (1,5)^ (2,6)^ (3,7)^
 *   L5: (0,2)^ (1,3)^  |  (4,6)^ (5,7)^
 *   L6: (0,1)^ (2,3)^  |  (4,5)^ (6,7)^   -> whole block ascending
 *
 * IMPORTANT FIX: the previous version used vpminsq/vpmaxsq, which are
 * AVX-512-only (EVEX) instructions -> SIGILL on non-AVX512 machines.
 * Here a 64-bit branchless compare-exchange is built purely from
 * AVX2 primitives: vpcmpgtq (creates an all-1/all-0 qword mask for
 * a > partner) followed by two vpblendvb variants producing the
 * element-wise min and the max.  vpblendvb blends per byte using the
 * sign bit of each mask byte; since vpcmpgtq yields FF/00 per whole
 * qword, the blend acts exactly at 64-bit granularity.  All remaining
 * instructions (vpermilpd, vpermq, vpblendd, vmovdqu/vmovdqa,
 * vzeroupper) are AVX or AVX2.  No AVX-512 anywhere.  Leaf function:
 * no calls, no stack frame, only caller-saved registers used.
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
        vmovdqu   (%rsi),   %ymm0       /* ymm0 = a0 a1 a2 a3            */
        vmovdqu   32(%rsi), %ymm1       /* ymm1 = a4 a5 a6 a7            */

        /* ---- L1: (0,1)^ (2,3)v  (4,5)^ (6,7)v ---------------------- */
        vpermilpd $0x55, %ymm0, %ymm2   /* ymm2 = (a1, a0, a3, a2)       */
        vpcmpgtq  %ymm2, %ymm0, %ymm5   /* mask5 = (ymm0 > ymm2)         */
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* min = (m01,m01,m23,m23)*/
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* max = (M01,M01,M23,M23)*/
        vpblendd  $0x3C, %ymm4, %ymm3, %ymm0   /* (m01, M01, M23, m23)   */
        vpermilpd $0x55, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3   /* (m45,m45,m67,m67)      */
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4   /* (M45,M45,M67,M67)      */
        vpblendd  $0x3C, %ymm4, %ymm3, %ymm1   /* (m45, M45, M67, m67)   */

        /* ---- L2: (0,2)^ (1,3)^  (4,6)v (5,7)v ---------------------- */
        vpermq    $0x4E, %ymm0, %ymm2   /* ymm2 = (a2, a3, a0, a1)       */
        vpcmpgtq  %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* (m02,m13,m02,m13)      */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* (M02,M13,M02,M13)      */
        vpblendd  $0xF0, %ymm4, %ymm3, %ymm0   /* (m02, m13, M02, M13)   */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3   /* (m46,m57,m46,m57)      */
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4   /* (M46,M57,M46,M57)      */
        vpblendd  $0x0F, %ymm4, %ymm3, %ymm1   /* (M46, M57, m46, m57)   */

        /* ---- L3: (0,1)^ (2,3)^  (4,5)v (6,7)v ----------------------
           now: first four ascending, last four descending            */
        vpermilpd $0x55, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* (m01,m01,m23,m23)      */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* (M01,M01,M23,M23)      */
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm0   /* (m01, M01, m23, M23)   */
        vpermilpd $0x55, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3   /* (m45,m45,m67,m67)      */
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4   /* (M45,M45,M67,M67)      */
        vpblendd  $0x33, %ymm4, %ymm3, %ymm1   /* (M45, m45, M67, m67)   */

        /* ---- L4: (0,4)^ (1,5)^ (2,6)^ (3,7)^ ---------------------- */
        vpcmpgtq  %ymm1, %ymm0, %ymm5   /* mask5 = (ymm0 > ymm1)         */
        vmovdqa   %ymm0, %ymm2          /* save current low half         */
        vpblendvb %ymm5, %ymm1, %ymm0, %ymm0   /* ymm0 = row of minima   */
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm1   /* ymm1 = row of maxima   */

        /* ---- L5: (0,2)^ (1,3)^  (4,6)^ (5,7)^ ---------------------- */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* (m02,m13,m02,m13)      */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* (M02,M13,M02,M13)      */
        vpblendd  $0xF0, %ymm4, %ymm3, %ymm0
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd  $0xF0, %ymm4, %ymm3, %ymm1

        /* ---- L6: (0,1)^ (2,3)^  (4,5)^ (6,7)^ ---------------------- */
        vpermilpd $0x55, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm0
        vpermilpd $0x55, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd  $0xCC, %ymm4, %ymm3, %ymm1

        vmovdqu   %ymm0, (%rsi)
        vmovdqu   %ymm1, 32(%rsi)
        addq      $64, %rsi
        decq      %rdi
        jne       .Lblock

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
