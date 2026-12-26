/* sort8.S -- sort consecutive groups of 8 longs in place with the
 *            odd-even-merge sorting network for 8 elements.
 *
 * void sort8(long n, long *a)      rdi = n (> 0, multiple of 8), rsi = a
 *
 * The 19 comparators of the network
 *    c0..c3   : (0,1)(2,3)(4,5)(6,7)
 *    c4..c7   : (0,2)(1,3)(4,6)(5,7)
 *    c8..c9   : (1,2)(5,6)
 *    c10..c11 : (0,4)(3,7)
 *    c12..c13 : (1,5)(2,6)
 *    c14..c15 : (1,4)(3,6)
 *    c16..c17 : (2,4)(3,5)
 *    c18      : (3,4)
 * are applied in exactly the same order as the C reference.  Comparators
 * inside a stage act on disjoint pairs, so a whole stage is done with one
 * vectorised compare/swap pass over
 *        %ymm0 = x0 x1 x2 x3      %ymm1 = x4 x5 x6 x7     (signed qwords)
 *
 * Each stage builds the "partner" vectors pA/pB (p[i] = the element lane i
 * is compared with), computes the mask  m = A >s pA  (vpcmpgtq) and
 * updates with the standard conditional-swap trick
 *        A' = A ^ ((A ^ pA) & m)     -> min side,
 *        B' = B ^ ((B ^ pB) & m)     -> max side.
 * For cross-register stages A always holds the lower index of a pair, so
 * both updates reuse the very same mask m.  For intra-register stages the
 * mask is inverted in the "max" lanes (constant pattern) first, so a single
 * pass produces min/max in the correct lanes.
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.  Uses only AVX2 (no
 * SSE mixing, no AVX-512), leaf function, no calls.  Handles any n that is
 * a positive multiple of 8 at run time.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        /* rdx = one-past-the-end byte pointer = a + n * 8 */
        lea     (%rsi,%rdi,8), %rdx
        cmp     %rdx, %rsi
        jae     .Ldone

        /* min/max lane patterns for the intra-register stages */
        vmovdqa .LcA(%rip), %ymm8       /* stage A/B/C: invert qword lanes */
        vmovdqa .LcB(%rip), %ymm9
        vmovdqa .LcC(%rip), %ymm10

        .p2align 4
.Lloop:
        vmovdqu (%rsi),  %ymm0          /* A = x0 x1 x2 x3 */
        vmovdqu 32(%rsi), %ymm1         /* B = x4 x5 x6 x7 */

        /* ---- c0..c3: (0,1)(2,3) | (4,5)(6,7) -------------------------- */
        vpermq  $0xB1, %ymm0, %ymm2     /* pA = x1 x0 x3 x2 */
        vpermq  $0xB1, %ymm1, %ymm3     /* pB = x5 x4 x7 x6 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpxor   %ymm8, %ymm4, %ymm4     /* invert "max" lanes 1,3 */
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* A:  min max min max */
        vpcmpgtq %ymm3, %ymm1, %ymm4
        vpxor   %ymm3, %ymm1, %ymm5
        vpxor   %ymm8, %ymm4, %ymm4
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c4..c7: (0,2)(1,3) | (4,6)(5,7) -------------------------- */
        vpermq  $0x4E, %ymm0, %ymm2     /* pA = x2 x3 x0 x1 */
        vpermq  $0x4E, %ymm1, %ymm3     /* pB = x6 x7 x4 x5 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpxor   %ymm9, %ymm4, %ymm4     /* invert "max" lanes 2,3 */
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* A:  min min max max */
        vpcmpgtq %ymm3, %ymm1, %ymm4
        vpxor   %ymm3, %ymm1, %ymm5
        vpxor   %ymm9, %ymm4, %ymm4
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c8..c9: (1,2) | (5,6) ------------------------------------ */
        vpermq  $0xD8, %ymm0, %ymm2     /* pA = x0 x2 x1 x3 */
        vpermq  $0xD8, %ymm1, %ymm3     /* pB = x4 x6 x5 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpxor   %ymm10, %ymm4, %ymm4    /* invert "max" lane 2 (lanes 0,3 self) */
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* A:  keep min max keep */
        vpcmpgtq %ymm3, %ymm1, %ymm4
        vpxor   %ymm3, %ymm1, %ymm5
        vpxor   %ymm10, %ymm4, %ymm4
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c10..c11: (0,4)(3,7)  -> A = mins, B = maxs --------------- */
        vpblendd $0x09, %ymm1, %ymm0, %ymm2 /* pA = x4 x1 x2 x7 */
        vpblendd $0x09, %ymm0, %ymm1, %ymm3 /* pB = x0 x5 x6 x3 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c12..c13: (1,5)(2,6) ------------------------------------- */
        vpblendd $0x06, %ymm1, %ymm0, %ymm2 /* pA = x0 x5 x6 x3 */
        vpblendd $0x06, %ymm0, %ymm1, %ymm3 /* pB = x4 x1 x2 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c14..c15: (1,4)(3,6) ------------------------------------- */
        vpunpcklqdq %ymm1, %ymm0, %ymm2 /* pA = x0 x4 x2 x6 */
        vpunpckhqdq %ymm1, %ymm0, %ymm3 /* pB = x1 x5 x3 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c16..c17: (2,4)(3,5) ------------------------------------- */
        vperm2i128 $0x20, %ymm1, %ymm0, %ymm2 /* pA = x0 x1 x4 x5 */
        vperm2i128 $0x13, %ymm1, %ymm0, %ymm3 /* pB = x6 x7 x2 x3 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- c18: (3,4) ----------------------------------------------- */
        vpermq  $0x00, %ymm1, %ymm2     /* x4 in every lane */
        vpermq  $0xFF, %ymm0, %ymm3     /* x3 in every lane */
        vpblendd $0x08, %ymm2, %ymm0, %ymm4 /* pA = x0 x1 x2 x4 */
        vpcmpgtq %ymm4, %ymm0, %ymm5    /* m = [0,0,0,(x3>x4)] */
        vpxor   %ymm4, %ymm0, %ymm6     /* d = [0,0,0,x3^x4] */
        vpand   %ymm5, %ymm6, %ymm6
        vpxor   %ymm6, %ymm0, %ymm0     /* A lane3 = min(x3,x4) */
        vpxor   %ymm3, %ymm1, %ymm6     /* d lane0 = x4^x3 */
        vpermq  $0x03, %ymm5, %ymm5     /* m' = [(x3>x4),0,0,0] */
        vpand   %ymm5, %ymm6, %ymm6
        vpxor   %ymm6, %ymm1, %ymm1     /* B lane0 = max(x3,x4) */

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        add     $64, %rsi
        cmp     %rdx, %rsi
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .rodata
        .p2align 5
.LcA:   .quad   0, -1, 0, -1            /* stage A: invert qword lanes 1,3 */
.LcB:   .quad   0, 0, -1, -1            /* stage B: invert qword lanes 2,3 */
.LcC:   .quad   0, 0, -1, 0             /* stage C: invert qword lane  2   */

        .section .note.GNU-stack,"",@progbits
