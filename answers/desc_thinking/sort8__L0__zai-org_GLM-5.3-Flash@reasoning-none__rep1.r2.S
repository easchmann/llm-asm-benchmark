/* sort8.S -- in-place sort of consecutive groups of 8 longs using the
 *            19-comparator odd-even-merge network of the C reference.
 *
 * void sort8(long n, long *a);     rdi = n (positive multiple of 8), rsi = a
 *
 * The comparators, in the exact C order, are grouped into 8 stages whose
 * comparators touch disjoint pairs, so each stage runs in parallel on
 *      ymm0 = x0 x1 x2 x3      ymm1 = x4 x5 x6 x7   (signed qwords)
 *   stage 1  (0,1)(2,3) | (4,5)(6,7)      in-register
 *   stage 2  (0,2)(1,3) | (4,6)(5,7)      in-register
 *   stage 3  (1,2) | (5,6)                in-register
 *   stage 4  (0,4)(3,7)                   cross, lanes A0<->B0, A3<->B3
 *   stage 5  (1,5)(2,6)                   cross, lanes A1<->B1, A2<->B2
 *   stage 6  (1,4)(3,6)                   cross, A lanes 1,3 <-> B lanes 0,2
 *   stage 7  (2,4)(3,5)                   cross, A lanes 2,3 <-> B lanes 0,1
 *   stage 8  (3,4)                        cross, A lane 3 <-> B lane 0
 *
 * In-register stages: partner vector p (p[i]=v[j], p[j]=v[i]) plus
 *      v' = v ^ ((v ^ p) & (m ^ P)),  m = (v > p) per lane,
 * with constant P flipping the mask on the "max" lanes.  Lanes paired
 * with themselves have (v^p)=0 and stay untouched.
 *
 * Cross stages: partner vectors pA (partners of the low side) and pB
 * (partners of the high side).  Note that for (3,4) the pairing is NOT
 * lane aligned (A lane 3 pairs with B lane 0), so pA/pB are built with
 * vpermq broadcasts + vpblendd:
 *      pA = x0 x1 x2 x4        pB = x3 x5 x6 x7
 *      mA = A > pA ; A' = A ^ ((A ^ pA) & mA)    -> min side
 *      mB = pB > B ; B' = B ^ ((B ^ pB) & mB)    -> max side
 * For the lane-aligned stages 4-5, A^pA equals B^pB and mA equals mB,
 * so one shared mask/xor pair updates both vectors.
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.  AVX2 only (no
 * AVX-512), leaf function, no calls, n handled at run time.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        lea     (%rsi,%rdi,8), %rdx     /* one past the end of the array */
        cmp     %rdx, %rsi
        jae     .Ldone

        /* mask-flip patterns for the in-register stages */
        vmovdqa .LcA(%rip), %ymm8       /* stage 1: flip max lanes 1,3 */
        vmovdqa .LcB(%rip), %ymm9       /* stage 2: flip max lanes 2,3 */
        vmovdqa .LcC(%rip), %ymm10      /* stage 3: flip max lane  2   */

        .p2align 4
.Lloop:
        vmovdqu (%rsi),  %ymm0          /* A = x0 x1 x2 x3 */
        vmovdqu 32(%rsi), %ymm1         /* B = x4 x5 x6 x7 */

        /* ---- stage 1: (0,1)(2,3) | (4,5)(6,7) ------------------------- */
        vpermq  $0xB1, %ymm0, %ymm2     /* pA = x1 x0 x3 x2 */
        vpcmpgtq %ymm2, %ymm0, %ymm4    /* mA = A > pA */
        vpxor   %ymm8, %ymm4, %ymm4     /* flip max lanes 1,3 */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* mins at lanes 0,2 / maxes 1,3 */
        vpermq  $0xB1, %ymm1, %ymm2     /* pB = x5 x4 x7 x6 */
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpxor   %ymm8, %ymm4, %ymm4
        vpxor   %ymm2, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- stage 2: (0,2)(1,3) | (4,6)(5,7) ------------------------- */
        vpermq  $0x4E, %ymm0, %ymm2     /* pA = x2 x3 x0 x1 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm9, %ymm4, %ymm4     /* flip max lanes 2,3 */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpermq  $0x4E, %ymm1, %ymm2     /* pB = x6 x7 x4 x5 */
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpxor   %ymm9, %ymm4, %ymm4
        vpxor   %ymm2, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- stage 3: (1,2) | (5,6) ----------------------------------- */
        vpermq  $0xD8, %ymm0, %ymm2     /* pA = x0 x2 x1 x3 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm10, %ymm4, %ymm4    /* flip max lane 2 */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpermq  $0xD8, %ymm1, %ymm2     /* pB = x4 x6 x5 x7 */
        vpcmpgtq %ymm2, %ymm1, %ymm4
        vpxor   %ymm10, %ymm4, %ymm4
        vpxor   %ymm2, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- stage 4: (0,4)(3,7) -- lane aligned (0,3) ----------------- */
        vpblendd $0xC3, %ymm1, %ymm0, %ymm2 /* pA = x4 x1 x2 x7 */
        vpblendd $0xC3, %ymm0, %ymm1, %ymm3 /* pB = x0 x5 x6 x3 */
        vpcmpgtq %ymm2, %ymm0, %ymm4    /* m = A > pA  (== pB > B) */
        vpxor   %ymm2, %ymm0, %ymm5     /* d = A ^ pA  (== B ^ pB) */
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* mins */
        vpxor   %ymm5, %ymm1, %ymm1     /* maxes */

        /* ---- stage 5: (1,5)(2,6) -- lane aligned (1,2) ----------------- */
        vpblendd $0x3C, %ymm1, %ymm0, %ymm2 /* pA = x0 x5 x6 x3 */
        vpblendd $0x3C, %ymm0, %ymm1, %ymm3 /* pB = x4 x1 x2 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0
        vpxor   %ymm5, %ymm1, %ymm1

        /* ---- stage 6: (1,4)(3,6) -- A lanes 1,3 <-> B lanes 0,2 -------- */
        vpunpcklqdq %ymm1, %ymm0, %ymm2 /* pA = x0 x4 x2 x6 */
        vpermq  $0xF5, %ymm0, %ymm3     /* t  = x1 x1 x3 x3 */
        vpblendd $0x33, %ymm3, %ymm1, %ymm3 /* pB = x1 x5 x3 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4    /* mA = A > pA */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* mins  -> A lanes 1,3 */
        vpcmpgtq %ymm1, %ymm3, %ymm4    /* mB = pB > B */
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1     /* maxes -> B lanes 0,2 */

        /* ---- stage 7: (2,4)(3,5) -- A lanes 2,3 <-> B lanes 0,1 -------- */
        vperm2i128 $0x20, %ymm1, %ymm0, %ymm2 /* pA = x0 x1 x4 x5 */
        vperm2i128 $0x31, %ymm1, %ymm0, %ymm3 /* pB = x2 x3 x6 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4    /* mA = A > pA */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* mins  -> A lanes 2,3 */
        vpcmpgtq %ymm1, %ymm3, %ymm4    /* mB = pB > B */
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1     /* maxes -> B lanes 0,1 */

        /* ---- stage 8: (3,4) -- A lane 3 <-> B lane 0 (NOT lane aligned) - */
        vpermq  $0x00, %ymm1, %ymm2     /* t  = x4 x4 x4 x4  (B lane 0) */
        vpblendd $0xC0, %ymm2, %ymm0, %ymm2 /* pA = x0 x1 x2 x4 */
        vpermq  $0xFF, %ymm0, %ymm3     /* t  = x3 x3 x3 x3  (A lane 3) */
        vpblendd $0x03, %ymm3, %ymm1, %ymm3 /* pB = x3 x5 x6 x7 */
        vpcmpgtq %ymm2, %ymm0, %ymm4    /* mA = A > pA : lane 3 = x3 > x4 */
        vpxor   %ymm2, %ymm0, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm0, %ymm0     /* A lane 3 = min(x3, x4) */
        vpcmpgtq %ymm1, %ymm3, %ymm4    /* mB = pB > B : lane 0 = x3 > x4 */
        vpxor   %ymm3, %ymm1, %ymm5
        vpand   %ymm4, %ymm5, %ymm5
        vpxor   %ymm5, %ymm1, %ymm1     /* B lane 0 = max(x3, x4) */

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
.LcA:   .quad 0, -1, 0, -1              /* stage 1: flip mask lanes 1,3 */
.LcB:   .quad 0, 0, -1, -1              /* stage 2: flip mask lanes 2,3 */
.LcC:   .quad 0, 0, -1, 0               /* stage 3: flip mask lane  2   */

        .section .note.GNU-stack,"",@progbits
