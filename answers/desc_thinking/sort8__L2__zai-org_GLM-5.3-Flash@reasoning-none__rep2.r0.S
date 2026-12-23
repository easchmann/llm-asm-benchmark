/* ===========================================================================
 * sort8(long n, long *a)  — x86-64 System V ABI, GNU assembler, AT&T syntax.
 *
 * Sorts every group of 8 consecutive 64-bit signed integers of `a`
 * (n is a positive multiple of 8) into ascending order, in place.
 *
 * Method: vectorised bitonic sorting network.  The 8 values live in two
 * 256-bit registers in "even/odd" form:
 *
 *     A = [a0 a2 a4 a6]   (even positions)
 *     B = [a1 a3 a5 a7]   (odd positions)
 *
 * Each network stage is one vectorised compare-exchange.  Since AVX2 has no
 * 64-bit min/max, min and max are built from vpcmpgtq + vpblendvpd:
 *     mask = (x > y)   ->   lo = mask ? y : x ,   hi = mask ? x : y
 * (the compare yields per-lane all-ones/zero, which matches the per-qword
 * MSB select of vpblendvpd even when the data hold integer bit patterns).
 *
 * Comparator schedule (classic bitonic network, compare directions as in the
 * standard iterative formulation; output is ascending overall):
 *
 *     stage :  1   2   3   4   5   6
 *     dist  :  1   2   1   4   2   1
 *     dir   :  ^v  ^^  ^^  ^^  ^^  ^^     (v = descending pair)
 *
 *	loop over groups of 8 (64 bytes), registers: ymm4/ymm5 carry the
 *	network state, ymm8-ymm13 are temporaries; GPRs rsi/rcx only.
 * =========================================================================== */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4, 0x90
sort8:
        /* rdi = n (positive multiple of 8), rsi = a */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* number of 8-element groups = n/8 */
        testq   %rcx, %rcx
        je      .Ldone

        .p2align 4, 0x90
.Lloop:
        /* --------------------------------------------------------------
         * Load the 8 values and transpose into even/odd lanes.
         */
        vmovdqu   (%rsi), %ymm12                 /* X = a0 a1 a2 a3        */
        vmovdqu   32(%rsi), %ymm13               /* Y = a4 a5 a6 a7        */
        vpunpcklqdq %ymm13, %ymm12, %ymm8        /*    = a0 a4 a2 a6       */
        vpunpckhqdq %ymm13, %ymm12, %ymm9        /*    = a1 a5 a3 a7       */
        vpermq    $0xd8, %ymm8, %ymm4            /* A = a0 a2 a4 a6 (even) */
        vpermq    $0xd8, %ymm9, %ymm5            /* B = a1 a3 a5 a7 (odd)  */

        /* --------------------------------------------------------------
         * Stage 1 — dist 1:  (0,1)^ (2,3)v (4,5)^ (6,7)v ; lanes are the
         * pairs (a0,a1) (a2,a3) (a4,a5) (a6,a7), i.e. lanes of A vs B.
         */
        vpcmpgtq  %ymm5, %ymm4, %ymm10           /* mask = A > B           */
        vpblendvpd %ymm10, %ymm5, %ymm4, %ymm8   /* l = min(A,B) per lane  */
        vpblendvpd %ymm10, %ymm4, %ymm5, %ymm9   /* h = max(A,B) per lane  */
        vpblendd  $0xcc, %ymm9, %ymm8, %ymm4     /* A = [ l0  h1  l2  h3 ] */
        vpblendd  $0xcc, %ymm8, %ymm9, %ymm5     /* B = [ h0  l1  h2  l3 ] */

        /* --------------------------------------------------------------
         * Stage 2 — dist 2:  (0,2)^ (1,3)^ (4,6)v (5,7)v
         */
        vpunpcklqdq %ymm5, %ymm4, %ymm8          /* E1 = a0 a1 a4 a5       */
        vpunpckhqdq %ymm5, %ymm4, %ymm9          /* E2 = a2 a3 a6 a7       */
        vpcmpgtq  %ymm9, %ymm8, %ymm10           /* mask = E1 > E2         */
        vpblendvpd %ymm10, %ymm9, %ymm8, %ymm11  /* l = min(E1,E2)         */
        vpblendvpd %ymm10, %ymm8, %ymm9, %ymm12  /* h = max(E1,E2)         */
        vpunpcklqdq %ymm12, %ymm11, %ymm8        /*     = [l0 h0 l2 h2]    */
        vpermq    $0xb4, %ymm8, %ymm4            /* A = [l0 h0 h2 l2]      */
        vpunpckhqdq %ymm12, %ymm11, %ymm9        /*     = [l1 h1 l3 h3]    */
        vpermq    $0xb4, %ymm9, %ymm5            /* B = [l1 h1 h3 l3]      */

        /* --------------------------------------------------------------
         * Stage 3 — dist 1:  (0,1)^ (2,3)^ (4,5)v (6,7)v
         */
        vpcmpgtq  %ymm5, %ymm4, %ymm10           /* mask = A > B           */
        vpblendvpd %ymm10, %ymm5, %ymm4, %ymm8   /* l = min(A,B)           */
        vpblendvpd %ymm10, %ymm4, %ymm5, %ymm9   /* h = max(A,B)           */
        vpblendd  $0xf0, %ymm9, %ymm8, %ymm4     /* A = [ l0  l1  h2  h3 ] */
        vpblendd  $0xf0, %ymm8, %ymm9, %ymm5     /* B = [ h0  h1  l2  l3 ] */

        /* --------------------------------------------------------------
         * Stage 4 — dist 4:  (0,4)^ (2,6)^  and  (1,5)^ (3,7)^
         * (even-index pairs live inside A, odd-index pairs inside B)
         */
        vpermq    $0x44, %ymm4, %ymm8            /* [a0 a2 a0 a2]          */
        vpermq    $0xee, %ymm4, %ymm9            /* [a4 a6 a4 a6]          */
        vpcmpgtq  %ymm9, %ymm8, %ymm10           /* mask = W1 > W2         */
        vpblendvpd %ymm10, %ymm9, %ymm8, %ymm11  /* lA = min               */
        vpblendvpd %ymm10, %ymm8, %ymm9, %ymm12  /* hA = max               */
        vperm2i128 $0x20, %ymm12, %ymm11, %ymm4  /* A = [lA.l0 | hA.l0]    */

        vpermq    $0x44, %ymm5, %ymm8            /* [a1 a3 a1 a3]          */
        vpermq    $0xee, %ymm5, %ymm9            /* [a5 a7 a5 a7]          */
        vpcmpgtq  %ymm9, %ymm8, %ymm10           /* mask = W3 > W4         */
        vpblendvpd %ymm10, %ymm9, %ymm8, %ymm11  /* lB = min               */
        vpblendvpd %ymm10, %ymm8, %ymm9, %ymm12  /* hB = max               */
        vperm2i128 $0x20, %ymm12, %ymm11, %ymm5  /* B = [lB.l0 | hB.l0]    */

        /* --------------------------------------------------------------
         * Stage 5 — dist 2:  (0,2)^ (1,3)^ (4,6)^ (5,7)^
         */
        vpunpcklqdq %ymm5, %ymm4, %ymm8          /* E1 = a0 a1 a4 a5       */
        vpunpckhqdq %ymm5, %ymm4, %ymm9          /* E2 = a2 a3 a6 a7       */
        vpcmpgtq  %ymm9, %ymm8, %ymm10           /* mask = E1 > E2         */
        vpblendvpd %ymm10, %ymm9, %ymm8, %ymm11  /* l = min(E1,E2)         */
        vpblendvpd %ymm10, %ymm8, %ymm9, %ymm12  /* h = max(E1,E2)         */
        vpunpcklqdq %ymm12, %ymm11, %ymm4        /* A = [l0 h0 l2 h2]      */
        vpunpckhqdq %ymm12, %ymm11, %ymm5        /* B = [l1 h1 l3 h3]      */

        /* --------------------------------------------------------------
         * Stage 6 — dist 1:  (0,1)^ (2,3)^ (4,5)^ (6,7)^   (final)
         */
        vpcmpgtq  %ymm5, %ymm4, %ymm10           /* mask = A > B           */
        vpblendvpd %ymm10, %ymm5, %ymm4, %ymm11  /* final a0 a2 a4 a6      */
        vpblendvpd %ymm10, %ymm4, %ymm5, %ymm5   /* final a1 a3 a5 a7      */
        vmovdqa   %ymm11, %ymm4

        /* --------------------------------------------------------------
         * Transpose back to contiguous order and store.
         */
        vpunpcklqdq %ymm5, %ymm4, %ymm8          /* P = a0 a1 a4 a5        */
        vpunpckhqdq %ymm5, %ymm4, %ymm9          /* Q = a2 a3 a6 a7        */
        vperm2i128 $0x20, %ymm9, %ymm8, %ymm12   /* a0 a1 a2 a3            */
        vmovdqu   %ymm12, (%rsi)
        vperm2i128 $0x31, %ymm9, %ymm8, %ymm13   /* a4 a5 a6 a7            */
        vmovdqu   %ymm13, 32(%rsi)

        addq     $64, %rsi
        decq     %rcx
        jne      .Lloop

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
