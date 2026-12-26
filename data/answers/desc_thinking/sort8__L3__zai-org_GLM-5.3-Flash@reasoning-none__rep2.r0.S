/* call-id: 558819 */
/*
 * sort8 - sort consecutive groups of 8 64-bit signed integers into
 *         ascending order, in place.
 *
 * C signature:  void sort8(long n, long *a)
 * ABI:          System V x86-64,  %rdi = n (positive multiple of 8),
 *                                 %rsi = a
 * ISA:          AVX2 (no AVX-512, no calls, leaf function).
 *
 * Method:
 *   One loop iteration handles one 8-element group (64 bytes).
 *   The group is kept in two YMM registers ("rows"):
 *       row A = elements e0 e1 e2 e3,  row B = elements e4 e5 e6 e7.
 *   A fully unrolled bitonic sorting network of 24 compare-exchanges,
 *   organized in 6 dependency levels of 4 independent gates each:
 *       G1..G24 (a = min goes to lower index, d = max goes to lower index):
 *         s1: (0,1)a (2,3)d (4,5)a (6,7)d        horizontal
 *         s2: (0,2)a (1,3)a (4,6)d (5,7)d        horizontal
 *         s3: (0,1)a (2,3)a (4,5)d (6,7)d        horizontal
 *         s4: (0,4)a (1,5)a (2,6)a (3,7)a        vertical (lane aligned)
 *         s5: (0,2)a (1,3)a (4,6)a (5,7)a        horizontal
 *         s6: (0,1)a (2,3)a (4,5)a (6,7)a        horizontal
 *   Horizontal gates: vpermq builds the partner permutation P, vpcmpgtq
 *   compares X vs P, a constant XOR folds the per-lane gate direction
 *   into the compare mask, and one vpblendvb simultaneously realizes
 *   min/max for all gates of the row.  Vertical gates are lane aligned
 *   and need no permute.  Registers ping-pong between stages
 *   (ymm0/ymm1 <-> ymm2/ymm3), so no extra register moves are needed.
 *
 * Registers used: rax, rdx (both call-clobbered), ymm0..ymm14.
 */

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4
sort8:
    movq    %rsi, %rdx              /* cursor into a                      */
    movq    %rdi, %rax
    shrq    $3, %rax                /* iterations = n / 8                 */
    je      .Ldone                  /* (safety; n>=8 by contract)         */

    /* ---- build direction-fold mask constants (all in registers) ----
     * ymm8  C1 = ( 0,-1,-1, 0)  used by stage 1 (both rows)
     * ymm9  C2 = ( 0, 0,-1,-1)  used by stage 2 row A, stage 5 (both rows)
     * ymm10 C3 = (-1,-1, 0, 0)  used by stage 2 row B
     * ymm11 C4 = ( 0,-1, 0,-1)  used by stage 3 row A, stage 6 (both rows)
     * ymm12 C5 = (-1, 0,-1, 0)  used by stage 3 row B
     */
    vpcmpeqd    %ymm13, %ymm13, %ymm13          /* ymm13 = all ones */
    vpxor       %ymm13, %ymm13, %ymm14          /* ymm14 = zero     */
    vperm2i128  $0x20, %ymm13, %ymm14, %ymm9    /* C2 = (0,0,-1,-1) */
    vperm2i128  $0x20, %ymm14, %ymm13, %ymm10   /* C3 = (-1,-1,0,0) */
    vpunpcklqdq %ymm13, %ymm14, %ymm11          /* C4 = (0,-1,0,-1) */
    vpunpcklqdq %ymm14, %ymm13, %ymm12          /* C5 = (-1,0,-1,0) */
    vpermq      $0x78, %ymm9, %ymm8             /* C1 = (0,-1,-1,0) */

.Lgroup:
    vmovdqu     (%rdx),  %ymm0                  /* row A = e0 e1 e2 e3 */
    vmovdqu    32(%rdx), %ymm1                  /* row B = e4 e5 e6 e7 */

    /* ---- stage 1: (0,1)a (2,3)d | (4,5)a (6,7)d ---- */
    vpermq      $0xB1, %ymm0, %ymm4             /* (a1,a0,a3,a2) */
    vpermq      $0xB1, %ymm1, %ymm5
    vpcmpgtq    %ymm4, %ymm0, %ymm6
    vpcmpgtq    %ymm5, %ymm1, %ymm7
    vpxor       %ymm8,  %ymm6, %ymm6
    vpxor       %ymm8,  %ymm7, %ymm7
    vpblendvb   %ymm6, %ymm4, %ymm0, %ymm2      /* t ? P : X */
    vpblendvb   %ymm7, %ymm5, %ymm1, %ymm3

    /* ---- stage 2: (0,2)a (1,3)a | (4,6)d (5,7)d ---- */
    vpermq      $0x4E, %ymm2, %ymm4             /* (a2,a3,a0,a1) */
    vpermq      $0x4E, %ymm3, %ymm5
    vpcmpgtq    %ymm4, %ymm2, %ymm6
    vpcmpgtq    %ymm5, %ymm3, %ymm7
    vpxor       %ymm9,  %ymm6, %ymm6
    vpxor       %ymm10, %ymm7, %ymm7
    vpblendvb   %ymm6, %ymm4, %ymm2, %ymm0
    vpblendvb   %ymm7, %ymm5, %ymm3, %ymm1

    /* ---- stage 3: (0,1)a (2,3)a | (4,5)d (6,7)d ---- */
    vpermq      $0xB1, %ymm0, %ymm4
    vpermq      $0xB1, %ymm1, %ymm5
    vpcmpgtq    %ymm4, %ymm0, %ymm6
    vpcmpgtq    %ymm5, %ymm1, %ymm7
    vpxor       %ymm11, %ymm6, %ymm6
    vpxor       %ymm12, %ymm7, %ymm7
    vpblendvb   %ymm6, %ymm4, %ymm0, %ymm2
    vpblendvb   %ymm7, %ymm5, %ymm1, %ymm3

    /* ---- stage 4: (0,4)a (1,5)a (2,6)a (3,7)a  [vertical, uniform asc] ---- */
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm0      /* min -> row A */
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm1      /* max -> row B */

    /* ---- stage 5: (0,2)a (1,3)a | (4,6)a (5,7)a ---- */
    vpermq      $0x4E, %ymm0, %ymm4
    vpermq      $0x4E, %ymm1, %ymm5
    vpcmpgtq    %ymm4, %ymm0, %ymm6
    vpcmpgtq    %ymm5, %ymm1, %ymm7
    vpxor       %ymm9,  %ymm6, %ymm6
    vpxor       %ymm9,  %ymm7, %ymm7
    vpblendvb   %ymm6, %ymm4, %ymm0, %ymm2
    vpblendvb   %ymm7, %ymm5, %ymm1, %ymm3

    /* ---- stage 6: (0,1)a (2,3)a | (4,5)a (6,7)a ---- */
    vpermq      $0xB1, %ymm2, %ymm4
    vpermq      $0xB1, %ymm3, %ymm5
    vpcmpgtq    %ymm4, %ymm2, %ymm6
    vpcmpgtq    %ymm5, %ymm3, %ymm7
    vpxor       %ymm11, %ymm6, %ymm6
    vpxor       %ymm11, %ymm7, %ymm7
    vpblendvb   %ymm6, %ymm4, %ymm2, %ymm0
    vpblendvb   %ymm7, %ymm5, %ymm3, %ymm1

    vmovdqu     %ymm0, (%rdx)
    vmovdqu     %ymm1, 32(%rdx)
    addq        $64, %rdx
    decq        %rax
    jne         .Lgroup

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
