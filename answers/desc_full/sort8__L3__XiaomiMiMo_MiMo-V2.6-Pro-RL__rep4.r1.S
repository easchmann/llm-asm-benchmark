/*
 * void sort8(long n, long *a);
 *
 * System V AMD64 ABI :  n -> %rdi ,  a -> %rsi .
 *
 * Sorts every consecutive group of 8 longs of a[] into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * One block of 8 elements is handled as two ymm registers:
 *
 *     v = [ a0 a1 a2 a3 ]     w = [ a4 a5 a6 a7 ]
 *
 *   1. sort v ascending with a 3-comparator bitonic network
 *   2. sort w ascending, then reverse it           -> w descending
 *      [ v asc | w desc ] is a bitonic sequence
 *   3. bitonic merge step:  v[i] against w[i],  min -> v[i],  max -> w[i]
 *   4. both halves are bitonic; finish each with the 4-element bitonic merge
 *      (compare (0,2),(1,3) with the min going to the low half, then
 *       compare (0,1),(2,3) with the min going to the low half)
 *
 * Every compare/exchange is one vpcmpgtq + one vpblendvb:
 *
 *      vpcmpgtq  ->  k = (own lane > partner lane)   (0 / -1 per 64-bit lane)
 *      vpxor C   ->  toggle the lanes that must receive the "max" result
 *      vpblendvb ->  take the partner value where the mask bit is set
 *
 * The three constant lane masks (0 = "min goes here", -1 = "max goes here"):
 *      Cc = [  0 -1 -1  0 ]   pairs (0,1),(2,3) -> min,max,max,min  (bitonic)
 *      Cb = [  0  0 -1 -1 ]   pairs (0,2),(1,3) -> min,min,max,max
 *      Ca = [  0 -1  0 -1 ]   pairs (0,1),(2,3) -> min,max,min,max
 *
 * Registers:  ymm0 = v   ymm1 = w   ymm2 = permuted copy   ymm3 = mask
 *             ymm5 = Cc  ymm6 = Cb  ymm7 = Ca
 */

        .text
        .p2align 4
        .globl  sort8
        .type   sort8,@function
sort8:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- constant lane masks ---- */
        vmovdqu   .LCc(%rip), %ymm5
        vmovdqu   .LCb(%rip), %ymm6
        vmovdqu   .LCa(%rip), %ymm7

        .p2align 4
.Lloop:
        vmovdqu   (%rsi), %ymm0                 /* v = a[0..3] */
        vmovdqu   32(%rsi), %ymm1               /* w = a[4..7] */

        /* ========== sort v ascending (3 comparators) ========== */
        /* pairs (0,1),(2,3) -> [min01, max01, max23, min23] = bitonic */
        vpshufd   $0x4E, %ymm0, %ymm2          /* t = [v1 v0 v3 v2] */
        vpcmpgtq  %ymm2, %ymm0, %ymm3          /* k = (v > t)       */
        vpxor     %ymm5, %ymm3, %ymm3          /* mask = k ^ Cc     */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0   /* v = mask ? t : v  */
        /* pairs (0,2),(1,3), min to the low half */
        vpermq    $0x4E, %ymm0, %ymm2          /* t = [v2 v3 v0 v1] */
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3          /* ^ Cb */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        /* pairs (0,1),(2,3), min to the low half */
        vpshufd   $0x4E, %ymm0, %ymm2          /* t = [v1 v0 v3 v2] */
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3          /* ^ Ca */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0   /* v sorted ascending */

        /* ====== sort w ascending (same 3 comparators) ====== */
        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm5, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1   /* w sorted ascending */

        vpermq    $0x1B, %ymm1, %ymm1          /* w descending */

        /* ==== bitonic merge: v[i] vs w[i], min->v , max->w ==== */
        vpcmpgtq  %ymm1, %ymm0, %ymm3          /* k = (v > w)       */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm2   /* t = min(v,w)      */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1   /* w = max(v,w)      */
        vmovdqa   %ymm2, %ymm0                 /* v = min(v,w)      */

        /* === both halves are bitonic: finish each (Cb then Ca) === */
        /* v */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        vpshufd   $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0   /* v sorted ascending */
        /* w */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1   /* w sorted ascending */

        /* ---- store the sorted block ---- */
        vmovdqu   %ymm0, (%rsi)
        vmovdqu   %ymm1, 32(%rsi)

        addq      $64, %rsi
        subq      $8, %rdi
        jg        .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

/* ---- constant lane masks: 0 = min goes here, -1 = max goes here ---- */
        .section .rodata
        .p2align 5
.LCc:   .quad    0, -1, -1,  0
.LCb:   .quad    0,  0, -1, -1
.LCa:   .quad    0, -1,  0, -1

        .section    .note.GNU-stack,"",@progbits
