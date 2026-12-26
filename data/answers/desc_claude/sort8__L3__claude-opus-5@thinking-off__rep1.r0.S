/* sort8: sort each consecutive group of 8 longs in ascending order.
 *
 *   void sort8(long n, long *a);
 *     rdi = n (positive multiple of 8)
 *     rsi = a
 *
 * Strategy (AVX2, no AVX-512):
 *   Load the 8 longs of a group into two YMM registers
 *       V0 = a[0..3], V1 = a[4..7]
 *   Sort V0 and V1 ascending with the 5-comparator network for 4 keys,
 *   then perform a bitonic merge:
 *       R  = reverse(V1)                     (descending)
 *       L  = min(V0,R), H = max(V0,R)        (lane-wise, distance 4)
 *       bitonic-merge L and H                (distance 2, then 1)
 *   All comparators are lane aligned, so only vpermq / vpcmpgtq /
 *   vblendvpd / vblendpd are needed (no 64-bit min/max exists in AVX2).
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* --------------------------------------------------------------------
 * STEP v, perm, bimm
 *
 *   t  = permute(v, perm)          partner of every lane
 *   m  = (v > t)                   signed 64-bit compare
 *   mn = m ? t : v                 lane-wise minimum
 *   mx = m ? v : t                 lane-wise maximum
 *   v  = bimm ? mx : mn            keep min in the low lane of each pair,
 *                                  max in the high lane
 *
 * scratch: %ymm3 (t), %ymm4 (m), %ymm5 (mn), %ymm6 (mx)
 * -------------------------------------------------------------------- */
    .macro STEP v, perm, bimm
    vpermq      $\perm, \v, %ymm3
    vpcmpgtq    %ymm3, \v, %ymm4
    vblendvpd   %ymm4, %ymm3, \v, %ymm5
    vblendvpd   %ymm4, \v, %ymm3, %ymm6
    vblendpd    $\bimm, %ymm6, %ymm5, \v
    .endm

/* sort one YMM of 4 longs ascending:
 *   (0,1)(2,3)   perm [1,0,3,2] = 0xB1, min->lanes 0,2  => bimm 0b1010
 *   (0,2)(1,3)   perm [2,3,0,1] = 0x4E, min->lanes 0,1  => bimm 0b1100
 *   (1,2)        perm [0,2,1,3] = 0xD8, min->lane  1    => bimm 0b0100
 */
    .macro SORT4 v
    STEP        \v, 0xB1, 0b1010
    STEP        \v, 0x4E, 0b1100
    STEP        \v, 0xD8, 0b0100
    .endm

/* bitonic merge of one bitonic YMM of 4 longs into ascending order:
 *   distance 2   perm [2,3,0,1] = 0x4E, min->lanes 0,1  => bimm 0b1100
 *   distance 1   perm [1,0,3,2] = 0xB1, min->lanes 0,2  => bimm 0b1010
 */
    .macro BMERGE4 v
    STEP        \v, 0x4E, 0b1100
    STEP        \v, 0xB1, 0b1010
    .endm

sort8:
    testq       %rdi, %rdi
    jle         .Ldone
    shrq        $3, %rdi                /* number of 8-element groups */

    .p2align 4
.Lloop:
    vmovdqu     (%rsi), %ymm0           /* V0 = a[0..3] */
    vmovdqu     32(%rsi), %ymm1         /* V1 = a[4..7] */

    /* sort each half ascending */
    SORT4       %ymm0
    SORT4       %ymm1

    /* reverse the upper half -> descending, making V0||R bitonic */
    vpermq      $0x1B, %ymm1, %ymm2     /* R = [b3,b2,b1,b0] */

    /* distance-4 comparators: L = min(V0,R), H = max(V0,R) */
    vpcmpgtq    %ymm2, %ymm0, %ymm4     /* m = V0 > R */
    vblendvpd   %ymm4, %ymm2, %ymm0, %ymm7   /* L = m ? R  : V0 */
    vblendvpd   %ymm4, %ymm0, %ymm2, %ymm1   /* H = m ? V0 : R  */
    vmovdqa     %ymm7, %ymm0

    /* finish the bitonic merge inside each half */
    BMERGE4     %ymm0
    BMERGE4     %ymm1

    vmovdqu     %ymm0, (%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    decq        %rdi
    jnz         .Lloop

    vzeroupper
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
