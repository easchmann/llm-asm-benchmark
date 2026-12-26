/* call-id: 050202 */
/* void sort8(long n, long *a)
 *
 * Sorts each consecutive block of 8 signed 64-bit integers into
 * ascending order, in place, with an AVX2 bitonic sorting network.
 *
 * Per group of 8 the data lives in two ymm registers:
 *     L = a[0..3]   (lanes 0..3 == elements 0..3)
 *     H = a[4..7]   (lanes 0..3 == elements 4..7)
 *
 * Network (all 6 layers, 24 comparators, lane-aligned):
 *   1: (0,1)^ (2,3)v  in L   and  (4,5)^ (6,7)v  in H      stride 1
 *   2: (0,2)^ (1,3)^  in L   and  (4,6)v (5,7)v  in H      stride 2
 *   3: (0,1)^ (2,3)^  in L   and  (4,5)v (6,7)v  in H      stride 1
 *        => L ascending, H descending: a[0..7] is bitonic
 *   4: (0,4)(1,5)(2,6)(3,7) ^   == lanewise min/max of L,H
 *   5: stride-2 ^ inside L and inside H
 *   6: stride-1 ^ inside L and inside H
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* vblendvpd mask, src2, src1, dst :  dst[i] = mask[i].sign ? src2[i] : src1[i] */
/* vpcmpgtq  src2, src1, dst       :  dst[i] = (src1[i] > src2[i]) ? -1 : 0    */
.macro  MINMAX  x, y, mn, mx, t
    vpcmpgtq    \y, \x, \t              /* t  = (x > y)      */
    vblendvpd   \t, \y, \x, \mn         /* mn = t ? y : x    */
    vblendvpd   \t, \x, \y, \mx         /* mx = t ? x : y    */
.endm

/* vblendpd imm, src2, src1, dst   :  dst[i] = imm[i] ? src2[i] : src1[i] */

/* stride-1 compare-exchange inside one ymm; imm marks lanes taking the max */
.macro  STEP1   r, imm, p, mn, mx, t
    vshufpd     $5, \r, \r, \p          /* p = (r1,r0,r3,r2) */
    MINMAX      \r, \p, \mn, \mx, \t
    vblendpd    \imm, \mx, \mn, \r
.endm

/* stride-2 compare-exchange inside one ymm; imm marks lanes taking the max */
.macro  STEP2   r, imm, p, mn, mx, t
    vperm2i128  $0x01, \r, \r, \p       /* p = (r2,r3,r0,r1) */
    MINMAX      \r, \p, \mn, \mx, \t
    vblendpd    \imm, \mx, \mn, \r
.endm

sort8:
    movq    %rdi, %rcx
    shrq    $3, %rcx                    /* number of groups of 8 */
    jz      .Ldone
    movq    %rsi, %rdx                  /* data pointer */

    cmpq    $2, %rcx
    jb      .Ltail

/* ---------------- two groups per iteration ---------------- */
.Lloop2:
    vmovdqu   (%rdx), %ymm0             /* L0 */
    vmovdqu 32(%rdx), %ymm1             /* H0 */
    vmovdqu 64(%rdx), %ymm2             /* L1 */
    vmovdqu 96(%rdx), %ymm3             /* H1 */

    /* layer 1 */
    STEP1   %ymm0, $6,  %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm2, $6,  %ymm8, %ymm9, %ymm10, %ymm11
    STEP1   %ymm1, $6,  %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm3, $6,  %ymm8, %ymm9, %ymm10, %ymm11

    /* layer 2 */
    STEP2   %ymm0, $12, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP2   %ymm2, $12, %ymm8, %ymm9, %ymm10, %ymm11
    STEP2   %ymm1, $3,  %ymm4, %ymm5, %ymm6,  %ymm7
    STEP2   %ymm3, $3,  %ymm8, %ymm9, %ymm10, %ymm11

    /* layer 3 */
    STEP1   %ymm0, $10, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm2, $10, %ymm8, %ymm9, %ymm10, %ymm11
    STEP1   %ymm1, $5,  %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm3, $5,  %ymm8, %ymm9, %ymm10, %ymm11

    /* layer 4 */
    MINMAX  %ymm0, %ymm1, %ymm4, %ymm5, %ymm6
    MINMAX  %ymm2, %ymm3, %ymm8, %ymm9, %ymm10
    vmovdqa %ymm4, %ymm0
    vmovdqa %ymm5, %ymm1
    vmovdqa %ymm8, %ymm2
    vmovdqa %ymm9, %ymm3

    /* layer 5 */
    STEP2   %ymm0, $12, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP2   %ymm2, $12, %ymm8, %ymm9, %ymm10, %ymm11
    STEP2   %ymm1, $12, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP2   %ymm3, $12, %ymm8, %ymm9, %ymm10, %ymm11

    /* layer 6 */
    STEP1   %ymm0, $10, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm2, $10, %ymm8, %ymm9, %ymm10, %ymm11
    STEP1   %ymm1, $10, %ymm4, %ymm5, %ymm6,  %ymm7
    STEP1   %ymm3, $10, %ymm8, %ymm9, %ymm10, %ymm11

    vmovdqu %ymm0,   (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    addq    $128, %rdx
    subq    $2, %rcx
    cmpq    $2, %rcx
    jae     .Lloop2

/* ---------------- leftover single group ---------------- */
.Ltail:
    testq   %rcx, %rcx
    jz      .Lout

    vmovdqu   (%rdx), %ymm0
    vmovdqu 32(%rdx), %ymm1

    STEP1   %ymm0, $6,  %ymm4, %ymm5, %ymm6, %ymm7
    STEP1   %ymm1, $6,  %ymm4, %ymm5, %ymm6, %ymm7

    STEP2   %ymm0, $12, %ymm4, %ymm5, %ymm6, %ymm7
    STEP2   %ymm1, $3,  %ymm4, %ymm5, %ymm6, %ymm7

    STEP1   %ymm0, $10, %ymm4, %ymm5, %ymm6, %ymm7
    STEP1   %ymm1, $5,  %ymm4, %ymm5, %ymm6, %ymm7

    MINMAX  %ymm0, %ymm1, %ymm4, %ymm5, %ymm6
    vmovdqa %ymm4, %ymm0
    vmovdqa %ymm5, %ymm1

    STEP2   %ymm0, $12, %ymm4, %ymm5, %ymm6, %ymm7
    STEP2   %ymm1, $12, %ymm4, %ymm5, %ymm6, %ymm7

    STEP1   %ymm0, $10, %ymm4, %ymm5, %ymm6, %ymm7
    STEP1   %ymm1, $10, %ymm4, %ymm5, %ymm6, %ymm7

    vmovdqu %ymm0,   (%rdx)
    vmovdqu %ymm1, 32(%rdx)

.Lout:
    vzeroupper
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
