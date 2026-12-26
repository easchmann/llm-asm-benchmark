/* sort8.S -- GNU assembler, AT&T syntax, x86-64 Linux, System V
 *
 * void sort8(long n, long *a)
 *
 * Arguments (System V): rdi = n, rsi = a.
 * n is a positive multiple of 8; the array is sorted in place as
 * independent blocks of 8 elements (ascending).
 *
 * Per group of 8 elements we keep
 *     A = ymm0 : elements e0 e1 e2 e3
 *     B = ymm1 : elements e4 e5 e6 e7
 * in natural element order (element i is qword lane (i mod 4) of A/B).
 *
 * The sort is the standard bitonic network (24 comparators):
 *   -- build bitonic order:  sort a[0..3] ascending and a[4..7] descending
 *      (d=1 pairs with mixed direction, then d=2 with block direction,
 *      then d=1 with block direction),
 *   -- bitonic merge of the 8: d=4 (half cleaner), d=2, d=1, all ascending.
 *
 * Every comparator is branchless:
 *   - in-register compare/exchange: vpermq gives a copy with a pair of
 *     lanes swapped; vpcmpgtq gives the comparison flags per lane;
 *     vpblendvb selects min and max; a VPBLENDD re-seats min/max into the
 *     correct lanes (the immediate depends only on network stage).
 *   - cross-register compare/exchange (element i, i+4): one vpcmpgtq and
 *     two vpblendvb put min into A and max into B.
 * No memory constants, no stack, no calls, only caller-saved registers.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        /* group count = n / 8 */
        movq    %rdi, %rax
        shrq    $3, %rax
        testq   %rax, %rax
        je      .Ldone

.Lloop:
        /* ---------- load group ---------- */
        vmovdqu   (%rsi), %ymm0          /* e0 e1 e2 e3 */
        vmovdqu  32(%rsi), %ymm1          /* e4 e5 e6 e7 */

        /* ---------- stage 1 : pairs (0,1) (2,3) / (4,5) (6,7) ----------
         * A: (0,1) ascending, (2,3) descending
         * B: (4,5) descending, (6,7) ascending
         * -> max goes to A qword 1 and A qword 2 ...
         */
        vpermq   $0xb1, %ymm0, %ymm2     /* swap qwords 0<->1, 2<->3 */
        vpcmpgtq %ymm2, %ymm0, %ymm5     /* flags: A > swapped */
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* min per pair */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* max per pair */
        vpblendd $0x3C, %ymm3, %ymm4, %ymm0    /* lane1,2 = max : ..     */

        vpermq   $0xb1, %ymm1, %ymm2     /* swap qwords 0<->1, 2<->3 */
        vpcmpgtq %ymm2, %ymm1, %ymm5     /* flags: B > swapped */
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3   /* min per pair */
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4   /* max per pair */
        vpblendd $0xC3, %ymm3, %ymm4, %ymm1    /* lane0,3 = max : ....   */

        /* ---------- stage 2 : pairs (0,2) (1,3) / (4,6) (5,7) ----------
         * A: ascending, B: descending
         */
        vpermq   $0x4e, %ymm0, %ymm2     /* swap qwords 0<->2, 1<->3 */
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xF0, %ymm3, %ymm4, %ymm0    /* lane2,3 = max */

        vpermq   $0x4e, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0x0F, %ymm3, %ymm4, %ymm1    /* lane0,1 = max */

        /* ---------- stage 3 : pairs (0,1) (2,3) / (4,5) (6,7) ----------
         * A: ascending, B: descending
         * now a[0..3] is ascending, a[4..7] is descending -> bitonic
         */
        vpermq   $0xb1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xCC, %ymm3, %ymm4, %ymm0    /* lane1,3 = max */

        vpermq   $0xb1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0x33, %ymm3, %ymm4, %ymm1    /* lane0,2 = max */

        /* ---------- stage 4 : bitonic merge, half cleaner ----------
         * pairs (0,4) (1,5) (2,6) (3,7), all ascending
         * (compare lanes of A with lanes of B, min -> A, max -> B)
         */
        vpcmpgtq %ymm1, %ymm0, %ymm5     /* flags: A > B */
        vmovdqa  %ymm0, %ymm2            /* keep old A */
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm0   /* A = min(A,B) */
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm1   /* B = max(A,B) */

        /* ---------- stage 5 : merge, distance 2 ----------
         * pairs (0,2) (1,3) / (4,6) (5,7), both ascending
         */
        vpermq   $0x4e, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xF0, %ymm3, %ymm4, %ymm0

        vpermq   $0x4e, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xF0, %ymm3, %ymm4, %ymm1

        /* ---------- stage 6 : merge, distance 1 ----------
         * pairs (0,1) (2,3) / (4,5) (6,7), both ascending -> sorted
         */
        vpermq   $0xb1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xCC, %ymm3, %ymm4, %ymm0

        vpermq   $0xb1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xCC, %ymm3, %ymm4, %ymm1

        /* ---------- store and next group ---------- */
        vmovdqu  %ymm0, (%rsi)
        vmovdqu  %ymm1, 32(%rsi)

        addq     $64, %rsi
        subq     $1, %rax
        jne      .Lloop
.Ldone:
        ret
        .size   sort8, .-sort8
