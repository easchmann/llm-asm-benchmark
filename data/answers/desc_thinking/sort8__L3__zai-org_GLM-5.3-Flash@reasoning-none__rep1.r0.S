/* ---------------------------------------------------------------------------
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsi = a   (n signed 64-bit elements, sorted in place)
 *
 * Sorts every consecutive group of 8 longs ascending with the 6-stage
 * bitonic sorting network for 8 elements, fully vectorized with AVX2.
 *
 * Each group is held in two YMM registers (4 quadwords each):
 *     ymm0 = a[k+0..k+3],  ymm1 = a[k+4..k+7]
 *
 * Stages (each stage = compare/exchange of pairs (i, i^d), distances d):
 *   S1: d=1  dirs (0,1)a (2,3)d (4,5)a (6,7)d      within registers
 *   S2: d=2  dirs (0,2)a (1,3)a (4,6)d (5,7)d      within registers
 *   S3: d=1  dirs (0,1)a (2,3)a (4,5)d (6,7)d      within registers
 *   S4: d=4  all ascending                          cross-register
 *   S5: d=2  all ascending                          within registers
 *   S6: d=1  all ascending                          within registers
 * (a = ascending, d = descending; this is the standard bitonic sort for 8.)
 *
 * Within-register stage (distance d): t = permute(x, lane k -> lane k^d),
 * c = signed compare (x > t) lane-wise, and the result is
 *     x = (c ^ Q) ? t : x
 * where Q is a constant per-stage mask that flips the compare for lanes
 * that must hold the max (upper lane of a pair) or whose pair is descending.
 * The Q masks (all-ones in those qword lanes) live in ymm5..ymm9.
 * --------------------------------------------------------------------------- */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

sort8:
        endbr64

        /* Build per-stage flip masks: ymm5 {1,2}  ymm6 {2,3}  ymm7 {0,1}
         *                             ymm8 {1,3}  ymm9 {0,2} (qword lanes)   */
        vpcmpeqd %ymm15, %ymm15, %ymm15          /* all ones                */
        vpxor    %ymm14, %ymm14, %ymm14          /* zero                    */
        vpblendd $0x3C, %ymm15, %ymm14, %ymm5    /* qwords 1,2              */
        vpblendd $0xF0, %ymm15, %ymm14, %ymm6    /* qwords 2,3              */
        vpblendd $0x0F, %ymm15, %ymm14, %ymm7    /* qwords 0,1              */
        vpblendd $0xCC, %ymm15, %ymm14, %ymm8    /* qwords 1,3              */
        vpblendd $0x33, %ymm15, %ymm14, %ymm9    /* qwords 0,2              */

        test    %rdi, %rdi                       /* defensive: n == 0       */
        jz      .Ldone

.Lgroup:
        vmovdqu (%rsi),        %ymm0             /* a[k+0..k+3]             */
        vmovdqu 32(%rsi),      %ymm1             /* a[k+4..k+7]             */

        /* S1: distance 1, mixed directions                              */
        vpermq   $0xB1, %ymm0, %ymm2             /* ymm2[k] = a[k^1]        */
        vpcmpgtq %ymm2, %ymm0, %ymm3             /* ymm3[k] = a[k] > a[k^1] */
        vpxor    %ymm5, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor    %ymm5, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* S2: distance 2, low half ascending, high half descending      */
        vpermq   $0x4E, %ymm0, %ymm2             /* ymm2[k] = a[k^2]        */
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor    %ymm6, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor    %ymm7, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* S3: distance 1, low half ascending, high half descending      */
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor    %ymm8, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor    %ymm9, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* S4: distance 4, all ascending (compare/exchange across halves) */
        vpcmpgtq %ymm1, %ymm0, %ymm3             /* ymm3[k] = a[k] > a[k+4] */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm2     /* min -> low half         */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1     /* max -> high half        */
        vmovdqa  %ymm2, %ymm0

        /* S5: distance 2, all ascending                                 */
        vpermq   $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor    %ymm6, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor    %ymm6, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* S6: distance 1, all ascending                                 */
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpxor    %ymm8, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpxor    %ymm8, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

        add     $64, %rsi                        /* next group of 8 longs   */
        sub     $8, %rdi
        jne     .Lgroup

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8
