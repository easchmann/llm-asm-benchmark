/*
 * sort8(long n, long *a)  --  GNU as, AT&T syntax, System V AMD64, Linux
 *
 * Sorts every consecutive group of 8 int64 in *a (n is a multiple of 8)
 * by applying the reference 19-comparator sorting network.
 *
 * Per group the 8 values are held in two YMM registers:
 *      ymm0 = v[0..3]   ymm1 = v[4..7]      (one int64 per qword lane)
 *
 * Comparator (i, j) puts min at position i and max at position j.
 *
 * Comparators inside one YMM register use the idiom
 *      s = shuffle(a)             /* partner lanes swapped            */
 *      c = a > s                  /* vpcmpgtq, signed, 0xFF per qword */
 *      c ^= lane_mask             /* re-orient: max lanes inverted    */
 *      a = blend(c ? s : a)       /* vpblendvb                        */
 * so that at lane i we keep the smaller and at lane j the larger value.
 * Untouched lanes compare against themselves (false) and are preserved.
 *
 * Comparators spanning ymm0/ymm1 use vpblendvb to build per-lane min/max
 * and vpblendd immediates to place results.
 *
 * Blend convention (gas AT&T):  vpblendvb %m, %set, %clr, %dst  ->
 *      dst = m ? set : clr          (and  vpblendd $imm, %set, %clr, %dst)
 *
 * Network steps (list index -> pair), only disjoint pairs are fused:
 *   c0{0,1} c1{2,3} | c2{4,5} c3{6,7} | c4{0,2} c5{1,3} | c6{4,6} c7{5,7}
 *   c8{1,2} | c9{5,6} | c10{0,4} c11{3,7} c12{1,5} c13{2,6} (lane aligned)
 *   c14{1,4} c15{3,6} | c16{2,4} c17{3,5} | c18{3,4}
 */
        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 5
sort8:                                  /* n = %rdi, a = %rsi */

        /* -------- constant masks (kept in ymm6..ymm10) ---------------- */
        vpcmpeqd        %ymm10, %ymm10, %ymm10     /* all ones          */
        vpxor           %ymm9,  %ymm9,  %ymm9      /* zero              */
        vpblendd        $0xCC, %ymm10, %ymm9, %ymm6 /* 0xFF.. on q-ions 1,3 */
        vpblendd        $0xF0, %ymm10, %ymm9, %ymm7 /* 0xFF.. on q-ions 2,3 */
        vpblendd        $0x30, %ymm10, %ymm9, %ymm8 /* 0xFF.. on q-ion 2  */

        lea             (%rsi, %rdi, 8), %rax      /* end = a + 8*n     */
        mov             %rsi, %rdx                 /* cursor = a        */
        .p2align 4
.Lloop:
        vmovdqu         (%rdx),  %ymm0             /* Y0 = v[0..3]      */
        vmovdqu         32(%rdx), %ymm1            /* Y1 = v[4..7]      */

        /* c0 {0,1} and c1 {2,3} :  s = [v1,v0,v3,v2]                    */
        vpermq          $0xB1, %ymm0, %ymm2
        vpcmpgtq        %ymm2, %ymm0, %ymm3        /* c = Y0 > s        */
        vpxor           %ymm6, %ymm3, %ymm3        /* invert lanes 1,3  */
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm0 /* Y0 = c ? s : Y0   */

        /* c2 {4,5} and c3 {6,7}                                        */
        vpermq          $0xB1, %ymm1, %ymm2
        vpcmpgtq        %ymm2, %ymm1, %ymm3
        vpxor           %ymm6, %ymm3, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm1, %ymm1

        /* c4 {0,2} and c5 {1,3} :  s = [v2,v3,v0,v1]                    */
        vpermq          $0x4E, %ymm0, %ymm2
        vpcmpgtq        %ymm2, %ymm0, %ymm3
        vpxor           %ymm7, %ymm3, %ymm3        /* invert lanes 2,3  */
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm0

        /* c6 {4,6} and c7 {5,7}                                        */
        vpermq          $0x4E, %ymm1, %ymm2
        vpcmpgtq        %ymm2, %ymm1, %ymm3
        vpxor           %ymm7, %ymm3, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm1, %ymm1

        /* c8 {1,2} :  s = [v0,v2,v1,v3]                                 */
        vpermq          $0xD8, %ymm0, %ymm2
        vpcmpgtq        %ymm2, %ymm0, %ymm3
        vpxor           %ymm8, %ymm3, %ymm3        /* invert lane 2     */
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm0

        /* c9 {5,6}                                                     */
        vpermq          $0xD8, %ymm1, %ymm2
        vpcmpgtq        %ymm2, %ymm1, %ymm3
        vpxor           %ymm8, %ymm3, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm1, %ymm1

        /* c10 {0,4} c11 {3,7} c12 {1,5} c13 {2,6}: all four comparators
           are lane aligned and mutually disjoint - one wide min/max.   */
        vpcmpgtq        %ymm1, %ymm0, %ymm3        /* c = Y0 > Y1       */
        vpblendvb       %ymm3, %ymm1, %ymm0, %ymm4 /* min per lane      */
        vpblendvb       %ymm3, %ymm0, %ymm1, %ymm1 /* max -> ymm1       */
        vmovdqa         %ymm4, %ymm0               /* min -> ymm0       */

        /* c14 {1,4} and c15 {3,6} : Y0 lane1 <-> Y1 lane0, lane3 <-> lane2 */
        vpermq          $0xA0, %ymm1, %ymm2        /* ya: L1=v4, L3=v6  */
        vpcmpgtq        %ymm2, %ymm0, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4 /* min               */
        vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5 /* max               */
        vpblendd        $0xCC, %ymm4, %ymm0, %ymm0 /* Y0 L1,L3 <- min   */
        vpermq          $0xF5, %ymm5, %ymm2        /* L0=max[1], L2=max[3] */
        vpblendd        $0x33, %ymm2, %ymm1, %ymm1 /* Y1 L0,L2 <- max   */

        /* c16 {2,4} and c17 {3,5} : Y0 lane2 <-> Y1 lane0, lane3 <-> lane1 */
        vpermq          $0x44, %ymm1, %ymm2        /* ya: L2=v4, L3=v5  */
        vpcmpgtq        %ymm2, %ymm0, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4 /* min               */
        vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5 /* max               */
        vpblendd        $0xF0, %ymm4, %ymm0, %ymm0 /* Y0 L2,L3 <- min   */
        vpermq          $0xEE, %ymm5, %ymm2        /* L0=max[2], L1=max[3] */
        vpblendd        $0x0F, %ymm2, %ymm1, %ymm1 /* Y1 L0,L1 <- max   */

        /* c18 {3,4} : Y0 lane3 <-> Y1 lane0                             */
        vpermq          $0x24, %ymm1, %ymm2        /* ya: L3=v4         */
        vpcmpgtq        %ymm2, %ymm0, %ymm3
        vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4 /* min               */
        vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5 /* max               */
        vpblendd        $0xC0, %ymm4, %ymm0, %ymm0 /* Y0 L3 <- min      */
        vpermq          $0xEB, %ymm5, %ymm2        /* L0 = max[3]       */
        vpblendd        $0x03, %ymm2, %ymm1, %ymm1 /* Y1 L0 <- max      */

        vmovdqu         %ymm0, (%rdx)
        vmovdqu         %ymm1, 32(%rdx)
        add             $64, %rdx
        cmp             %rax, %rdx
        jne             .Lloop
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack, "", @progbits
