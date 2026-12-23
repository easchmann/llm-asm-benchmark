/* sort8: sort each group of 8 longs into ascending order.
 *   void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Vector path: process 4 groups (32 longs) at a time.
 *   - load 8 ymm rows
 *   - transpose 4x4 twice -> SoA "planes": plane i holds element i of
 *     the 4 groups
 *   - run a 19-comparator Batcher odd-even merge network on the planes
 *     (min -> lower plane, max -> higher plane), so plane i ends up
 *     holding rank i
 *   - transpose back and store
 * Tail (0..3 leftover groups): scalar version of the same network.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* ---- 4x4 qword transpose -------------------------------------------
 * rows \r0..\r3  ->  cols \c0..\c3
 * needs 4 distinct temps \t0..\t3
 * (all of \c* and \t* must be distinct from each other; \c* may alias \r*
 *  only if careful -- here callers always use disjoint sets)
 */
.macro TR4 r0, r1, r2, r3, c0, c1, c2, c3, t0, t1, t2, t3
        vunpcklpd       \r1, \r0, \t0           /* r0[0] r1[0] | r0[2] r1[2] */
        vunpckhpd       \r1, \r0, \t1           /* r0[1] r1[1] | r0[3] r1[3] */
        vunpcklpd       \r3, \r2, \t2           /* r2[0] r3[0] | r2[2] r3[2] */
        vunpckhpd       \r3, \r2, \t3           /* r2[1] r3[1] | r2[3] r3[3] */
        vperm2f128      $0x20, \t2, \t0, \c0    /* col0 */
        vperm2f128      $0x20, \t3, \t1, \c1    /* col1 */
        vperm2f128      $0x31, \t2, \t0, \c2    /* col2 */
        vperm2f128      $0x31, \t3, \t1, \c3    /* col3 */
.endm

/* ---- vector compare-exchange ---------------------------------------
 * \a = min(\a,\b), \b = max(\a,\b)  (signed 64-bit)
 * clobbers %ymm8 (mask) and %ymm9 (temp)
 */
.macro VCE a, b
        vpcmpgtq        \b, \a, %ymm8           /* mask = (a > b) */
        vblendvpd       %ymm8, \b, \a, %ymm9    /* ymm9 = mask ? b : a = min */
        vblendvpd       %ymm8, \a, \b, \b       /* b    = mask ? a : b = max */
        vmovapd         %ymm9, \a
.endm

/* ---- scalar compare-exchange on memory offsets of %rsi -------------- */
.macro SCE o1, o2
        movq            \o1(%rsi), %rax
        movq            \o2(%rsi), %rcx
        movq            %rax, %rdx
        cmpq            %rcx, %rax
        cmovg           %rcx, %rdx              /* rdx = min */
        cmovg           %rax, %rcx              /* rcx = max */
        movq            %rdx, \o1(%rsi)
        movq            %rcx, \o2(%rsi)
.endm

sort8:
        testq           %rdi, %rdi
        jle             .Ldone

        movq            %rdi, %r8
        shrq            $3, %r8                 /* r8 = number of groups */
        testq           %r8, %r8
        je              .Ldone

        movq            %r8, %r9
        shrq            $2, %r9                 /* r9 = blocks of 4 groups */
        testq           %r9, %r9
        je              .Ltail

.Lblock:
        /* -------- load 4 groups (4 * 64 bytes) -------- */
        vmovupd         0(%rsi),   %ymm0        /* g0 e0..e3 */
        vmovupd         64(%rsi),  %ymm1        /* g1 e0..e3 */
        vmovupd         128(%rsi), %ymm2        /* g2 e0..e3 */
        vmovupd         192(%rsi), %ymm3        /* g3 e0..e3 */
        vmovupd         32(%rsi),  %ymm4        /* g0 e4..e7 */
        vmovupd         96(%rsi),  %ymm5        /* g1 e4..e7 */
        vmovupd         160(%rsi), %ymm6        /* g2 e4..e7 */
        vmovupd         224(%rsi), %ymm7        /* g3 e4..e7 */

        /* -------- transpose: rows(groups) -> planes(elements) -------- */
        /* low halves -> planes 0..3 in ymm10..ymm13 */
        TR4 %ymm0, %ymm1, %ymm2, %ymm3, \
            %ymm10, %ymm11, %ymm12, %ymm13, \
            %ymm8, %ymm9, %ymm14, %ymm15
        /* high halves -> planes 4..7 in ymm0..ymm3 (rows ymm4..7 free up) */
        TR4 %ymm4, %ymm5, %ymm6, %ymm7, \
            %ymm0, %ymm1, %ymm2, %ymm3, \
            %ymm8, %ymm9, %ymm14, %ymm15

        /* settle final plane registers: plane i -> %ymm(i), i=0..7
         * currently: p0..p3 = ymm10..ymm13 , p4..p7 = ymm0..ymm3 */
        vmovapd         %ymm0, %ymm4            /* p4 */
        vmovapd         %ymm1, %ymm5            /* p5 */
        vmovapd         %ymm2, %ymm6            /* p6 */
        vmovapd         %ymm3, %ymm7            /* p7 */
        vmovapd         %ymm10, %ymm0           /* p0 */
        vmovapd         %ymm11, %ymm1           /* p1 */
        vmovapd         %ymm12, %ymm2           /* p2 */
        vmovapd         %ymm13, %ymm3           /* p3 */

        /* ---- Batcher odd-even merge sort, 8 inputs, 19 comparators ----
         * min goes to the lower-numbered plane, max to the higher one,
         * so afterwards plane i holds rank i.
         */
        VCE %ymm0, %ymm1                        /* (0,1) */
        VCE %ymm2, %ymm3                        /* (2,3) */
        VCE %ymm4, %ymm5                        /* (4,5) */
        VCE %ymm6, %ymm7                        /* (6,7) */

        VCE %ymm0, %ymm2                        /* (0,2) */
        VCE %ymm1, %ymm3                        /* (1,3) */
        VCE %ymm4, %ymm6                        /* (4,6) */
        VCE %ymm5, %ymm7                        /* (5,7) */

        VCE %ymm1, %ymm2                        /* (1,2) */
        VCE %ymm5, %ymm6                        /* (5,6) */

        VCE %ymm0, %ymm4                        /* (0,4) */
        VCE %ymm1, %ymm5                        /* (1,5) */
        VCE %ymm2, %ymm6                        /* (2,6) */
        VCE %ymm3, %ymm7                        /* (3,7) */

        VCE %ymm2, %ymm4                        /* (2,4) */
        VCE %ymm3, %ymm5                        /* (3,5) */

        VCE %ymm1, %ymm2                        /* (1,2) */
        VCE %ymm3, %ymm4                        /* (3,4) */
        VCE %ymm5, %ymm6                        /* (5,6) */

        /* -------- transpose back: planes -> rows(groups) -------- */
        /* planes 0..3 (ymm0..ymm3) -> group rows e0..e3 in ymm10..ymm13 */
        TR4 %ymm0, %ymm1, %ymm2, %ymm3, \
            %ymm10, %ymm11, %ymm12, %ymm13, \
            %ymm8, %ymm9, %ymm14, %ymm15
        /* planes 4..7 (ymm4..ymm7) -> group rows e4..e7 in ymm0..ymm3 */
        TR4 %ymm4, %ymm5, %ymm6, %ymm7, \
            %ymm0, %ymm1, %ymm2, %ymm3, \
            %ymm8, %ymm9, %ymm14, %ymm15

        vmovupd         %ymm10, 0(%rsi)         /* g0 e0..e3 */
        vmovupd         %ymm0,  32(%rsi)        /* g0 e4..e7 */
        vmovupd         %ymm11, 64(%rsi)        /* g1 e0..e3 */
        vmovupd         %ymm1,  96(%rsi)        /* g1 e4..e7 */
        vmovupd         %ymm12, 128(%rsi)       /* g2 e0..e3 */
        vmovupd         %ymm2,  160(%rsi)       /* g2 e4..e7 */
        vmovupd         %ymm13, 192(%rsi)       /* g3 e0..e3 */
        vmovupd         %ymm3,  224(%rsi)       /* g3 e4..e7 */

        addq            $256, %rsi
        decq            %r9
        jne             .Lblock

.Ltail:
        andq            $3, %r8                 /* leftover groups 0..3 */
        je              .Ldone

        /* -------- scalar tail: same network, one group at a time ------ */
.Lscalar:
        SCE 0,  8
        SCE 16, 24
        SCE 32, 40
        SCE 48, 56

        SCE 0,  16
        SCE 8,  24
        SCE 32, 48
        SCE 40, 56

        SCE 8,  16
        SCE 40, 48

        SCE 0,  32
        SCE 8,  40
        SCE 16, 48
        SCE 24, 56

        SCE 16, 32
        SCE 24, 40

        SCE 8,  16
        SCE 24, 32
        SCE 40, 48

        addq            $64, %rsi
        decq            %r8
        jne             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section        .note.GNU-stack,"",@progbits
