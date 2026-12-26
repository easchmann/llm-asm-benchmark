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
 *     B = a1 a3 a5 a7]   (odd positions)
 *
 * so each adjacent element pair (2i, 2i+1) is lane i of A/B and much of the
 * network runs straight across the lanes.  AVX2 has no 64-bit min/max and we
 * avoid blends-by-mask; a compare-exchange is built from boolean algebra:
 *
 *     m  = vpcmpgtq(X, Y)        per-lane all-ones / all-zero mask (X > Y)
 *     t  = X ^ Y
 *     d  = t & m
 *     mn = X ^ d                 == min(X, Y)
 *     mx = Y ^ d                 == max(X, Y)
 *
 * (if X>Y: mn = X^(X^Y) = Y, mx = Y^(X^Y) = X; otherwise X and Y unchanged.
 *  Works for any bit pattern, incl. INT64_MIN; only signedness of the compare
 *  matters.)
 *
 * Comparator schedule (classic bitonic network for arbitrary input),
 * ^ = ascending, v = descending:
 *
 *   stage 1  dist 1 : (0,1)^ (2,3)v (4,5)^ (6,7)v
 *   stage 2  dist 2 : (0,2)^ (1,3)^ (4,6)v (5,7)v
 *   stage 3  dist 1 : (0,1)^ (2,3)^ (4,5)v (6,7)v
 *   stage 4  dist 4 : (0,4)^ (1,5)^ (2,6)^ (3,7)^
 *   stage 5  dist 2 : (0,2)^ (1,3)^ (4,6)^ (5,7)^
 *   stage 6  dist 1 : (0,1)^ (2,3)^ (4,5)^ (6,7)^
 *
 * Registers: %ymm4 = A, %ymm5 = B, %ymm0-%ymm3 scratch — only caller-saved
 * vector registers (ymm0-5) are used, so ymm6-15 are preserved.  GPRs:
 * %rcx = group counter, %rsi = running pointer.
 * ===========================================================================*/

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4, 0x90
sort8:                                  /* rdi = n, rsi = a               */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* groups = n / 8                 */
        testq   %rcx, %rcx
        je      .Ldone

        .p2align 4, 0x90
.Lloop:
        /* ---- load and transpose into even/odd lanes -------------------- */
        vmovdqu   (%rsi), %ymm2                 /* X = a0 a1 a2 a3        */
        vmovdqu   32(%rsi), %ymm3               /* Y = a4 a5 a6 a7        */
        vpunpcklqdq %ymm3, %ymm2, %ymm0         /*    = a0 a4 a2 a6       */
        vpunpckhqdq %ymm3, %ymm2, %ymm1         /*    = a1 a5 a3 a7       */
        vpermq    $0xd8, %ymm0, %ymm4           /* A = a0 a2 a4 a6 (even) */
        vpermq    $0xd8, %ymm1, %ymm5           /* B = a1 a3 a5 a7 (odd)  */

        /* ---- stage 1: dist 1, dirs ^ v ^ v (parallel per lane) --------- */
        vpxor     %ymm5, %ymm4, %ymm0           /* t  = A ^ B             */
        vpcmpgtq  %ymm5, %ymm4, %ymm1           /* m  = A > B             */
        vpand     %ymm1, %ymm0, %ymm1           /* d  = t & m             */
        vpxor     %ymm1, %ymm4, %ymm2           /* mn = min               */
        vpxor     %ymm1, %ymm5, %ymm3           /* mx = max               */
        vpblendd  $0xcc, %ymm3, %ymm2, %ymm4    /* A = [mn mx mn mx]      */
        vpblendd  $0xcc, %ymm2, %ymm3, %ymm5    /* B = [mx mn mx mn]      */

        /* ---- stage 2: dist 2, dirs ^ ^ v v ----------------------------- */
        vpunpcklqdq %ymm5, %ymm4, %ymm0         /* E1 = a0 a1 a4 a5       */
        vpunpckhqdq %ymm5, %ymm4, %ymm1         /* E2 = a2 a3 a6 a7       */
        vpxor     %ymm1, %ymm0, %ymm2           /* t                      */
        vpcmpgtq  %ymm1, %ymm0, %ymm3           /* m = E1 > E2            */
        vpand     %ymm3, %ymm2, %ymm3           /* d                      */
        vpxor     %ymm3, %ymm0, %ymm0           /* l = min                */
        vpxor     %ymm3, %ymm1, %ymm1           /* h = max                */
        vpunpcklqdq %ymm1, %ymm0, %ymm2         /* [l0 h0 l2 h2]          */
        vpermq    $0xb4, %ymm2, %ymm4           /* A = [l0 h0 h2 l2]      */
        vpunpckhqdq %ymm1, %ymm0, %ymm2         /* [l1 h1 l3 h3]          */
        vpermq    $0xb4, %ymm2, %ymm5           /* B = [l1 h1 h3 l3]      */

        /* ---- stage 3: dist 1, dirs ^ ^ v v ----------------------------- */
        vpxor     %ymm5, %ymm4, %ymm0           /* t  = A ^ B             */
        vpcmpgtq  %ymm5, %ymm4, %ymm1           /* m  = A > B             */
        vpand     %ymm1, %ymm0, %ymm1           /* d                      */
        vpxor     %ymm1, %ymm4, %ymm2           /* mn = min               */
        vpxor     %ymm1, %ymm5, %ymm3           /* mx = max               */
        vpblendd  $0xf0, %ymm3, %ymm2, %ymm4    /* A = [mn mn mx mx]      */
        vpblendd  $0xf0, %ymm2, %ymm3, %ymm5    /* B = [mx mx mn mn]      */

        /* ---- stage 4: dist 4, all ascending ---------------------------- */
        vpermq    $0x44, %ymm4, %ymm0           /* [a0 a2 a0 a2]          */
        vpermq    $0xee, %ymm4, %ymm1           /* [a4 a6 a4 a6]          */
        vpxor     %ymm1, %ymm0, %ymm2           /* t                      */
        vpcmpgtq  %ymm1, %ymm0, %ymm3           /* m                      */
        vpand     %ymm3, %ymm2, %ymm3           /* d                      */
        vpxor     %ymm3, %ymm0, %ymm0           /* lE = min (lo lanes)    */
        vpxor     %ymm3, %ymm1, %ymm1           /* hE = max (lo lanes)    */
        vperm2i128 $0x20, %ymm1, %ymm0, %ymm4   /* A = [lE.lo | hE.lo]    */

        vpermq    $0x44, %ymm5, %ymm0           /* [a1 a3 a1 a3]          */
        vpermq    $0xee, %ymm5, %ymm1           /* [a5 a7 a5 a7]          */
        vpxor     %ymm1, %ymm0, %ymm2
        vpcmpgtq  %ymm1, %ymm0, %ymm3
        vpand     %ymm3, %ymm2, %ymm3
        vpxor     %ymm3, %ymm0, %ymm0           /* lO = min (lo lanes)    */
        vpxor     %ymm3, %ymm1, %ymm1           /* hO = max (lo lanes)    */
        vperm2i128 $0x20, %ymm1, %ymm0, %ymm5   /* B = [lO.lo | hO.lo]    */

        /* ---- stage 5: dist 2, all ascending ---------------------------- */
        vpunpcklqdq %ymm5, %ymm4, %ymm0         /* E1 = a0 a1 a4 a5       */
        vpunpckhqdq %ymm5, %ymm4, %ymm1         /* E2 = a2 a3 a6 a7       */
        vpxor     %ymm1, %ymm0, %ymm2
        vpcmpgtq  %ymm1, %ymm0, %ymm3
        vpand     %ymm3, %ymm2, %ymm3
        vpxor     %ymm3, %ymm0, %ymm0           /* l = min                */
        vpxor     %ymm3, %ymm1, %ymm1           /* h = max                */
        vpunpcklqdq %ymm1, %ymm0, %ymm4         /* A = [l0 h0 l2 h2]      */
        vpunpckhqdq %ymm1, %ymm0, %ymm5         /* B = [l1 h1 l3 h3]      */

        /* ---- stage 6: dist 1, all ascending (final) -------------------- */
        vpxor     %ymm5, %ymm4, %ymm0           /* t                      */
        vpcmpgtq  %ymm5, %ymm4, %ymm1            /* m = A > B            */
        vpand     %ymm1, %ymm0, %ymm1           /* d                      */
        vpxor     %ymm1, %ymm4, %ymm2           /* final even lanes       */
        vpxor     %ymm1, %ymm5, %ymm3           /* final odd lanes        */

        /* ---- transpose back to contiguous order and store -------------- */
        vpunpcklqdq %ymm3, %ymm2, %ymm4         /* P = a0 a1 a4 a5        */
        vpunpckhqdq %ymm3, %ymm2, %ymm5         /* Q = a2 a3 a6 a7        */
        vperm2i128 $0x20, %ymm5, %ymm4, %ymm0   /* a0 a1 a2 a3            */
        vmovdqu   %ymm0, (%rsi)
        vperm2i128 $0x31, %ymm5, %ymm4, %ymm0   /* a4 a5 a6 a7            */
        vmovdqu   %ymm0, 32(%rsi)

        addq     $64, %rsi
        decq     %rcx
        jne      .Lloop

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack, "", @progbits
