/* sort8: sort each group of 8 longs into ascending order.
 *   void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Strategy: Batcher odd-even merge sort network (19 compare-exchange).
 * Main loop handles 4 groups at once using an AVX2 SoA (transposed)
 * layout, so one compare-exchange = vpcmpgtq + 2 vblendvpd on 4 groups.
 * Remaining groups (0..3) are handled by a scalar network.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* ---- macro: 4x4 qword transpose -------------------------------------
 * in : %1..%4 rows, out: %5..%8 columns ; needs temps %9..%12
 */
.macro TR4 r0, r1, r2, r3, c0, c1, c2, c3, t0, t1, t2, t3
        vunpcklpd       \r1, \r0, \t0           /* [r0.0 r1.0 r0.2 r1.2] */
        vunpckhpd       \r1, \r0, \t1           /* [r0.1 r1.1 r0.3 r1.3] */
        vunpcklpd       \r3, \r2, \t2
        vunpckhpd       \r3, \r2, \t3
        vperm2f128      $0x20, \t2, \t0, \c0
        vperm2f128      $0x20, \t3, \t1, \c1
        vperm2f128      $0x31, \t2, \t0, \c2
        vperm2f128      $0x31, \t3, \t1, \c3
.endm

/* ---- macro: vector compare-exchange ---------------------------------
 * ymm\a gets min(a,b), ymm\b gets max(a,b)   (signed 64-bit)
 * ymm14 = mask scratch, ymm15 = temp
 */
.macro VCE a, b
        vpcmpgtq        \b, \a, %ymm14          /* mask = (a > b) */
        vblendvpd       %ymm14, \b, \a, %ymm15  /* ymm15 = min */
        vblendvpd       %ymm14, \a, \b, \b      /* b     = max */
        vmovapd         %ymm15, \a
.endm

/* ---- macro: scalar compare-exchange on memory offsets ---------------- */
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

        movq            %r8, %r9
        shrq            $2, %r9                 /* r9 = blocks of 4 groups */
        testq           %r9, %r9
        je              .Ltail

        movq            %rsi, %r10              /* r10 = cursor */

.Lblock:
        /* -------- load 4 groups (4 * 64 bytes) -------- */
        vmovupd         0(%r10),   %ymm0        /* g0: e0..e3 */
        vmovupd         32(%r10),  %ymm1        /* g0: e4..e7 */
        vmovupd         64(%r10),  %ymm2        /* g1: e0..e3 */
        vmovupd         96(%r10),  %ymm3        /* g1: e4..e7 */
        vmovupd         128(%r10), %ymm4        /* g2: e0..e3 */
        vmovupd         160(%r10), %ymm5        /* g2: e4..e7 */
        vmovupd         192(%r10), %ymm6        /* g3: e0..e3 */
        vmovupd         224(%r10), %ymm7        /* g3: e4..e7 */

        /* -------- transpose to SoA --------
         * low halves  (ymm0,2,4,6) -> element planes 0..3
         * high halves (ymm1,3,5,7) -> element planes 4..7
         */
        TR4 %ymm0, %ymm2, %ymm4, %ymm6, %ymm8, %ymm9, %ymm10, %ymm11, \
            %ymm12, %ymm13, %ymm14, %ymm15
        TR4 %ymm1, %ymm3, %ymm5, %ymm7, %ymm0, %ymm2, %ymm4, %ymm6, \
            %ymm12, %ymm13, %ymm14, %ymm15

        /* planes now: e0=ymm8 e1=ymm9 e2=ymm10 e3=ymm11
         *             e4=ymm0 e5=ymm2  e6=ymm4   e7=ymm6
         * move e4..e7 into ymm12,13,1,3 to free low names tidily */
        vmovapd         %ymm0, %ymm12           /* e4 */
        vmovapd         %ymm2, %ymm13           /* e5 */
        vmovapd         %ymm4, %ymm1            /* e6 */
        vmovapd         %ymm6, %ymm3            /* e7 */

        /* register map for the network:
         *   e0 %ymm8   e1 %ymm9   e2 %ymm10  e3 %ymm11
         *   e4 %ymm12  e5 %ymm13  e6 %ymm1   e7 %ymm3
         * scratch: %ymm14 (mask), %ymm15 (temp),
         *          %ymm0,2,4,5,6,7 free
         */

        /* ---- Batcher odd-even mergesort, 19 comparators ---- */
        /* stage 1 */
        VCE %ymm8,  %ymm9                       /* (0,1) */
        VCE %ymm10, %ymm11                      /* (2,3) */
        VCE %ymm12, %ymm13                      /* (4,5) */
        VCE %ymm1,  %ymm3                       /* (6,7) */
        /* stage 2 */
        VCE %ymm8,  %ymm10                      /* (0,2) */
        VCE %ymm9,  %ymm11                      /* (1,3) */
        VCE %ymm12, %ymm1                       /* (4,6) */
        VCE %ymm13, %ymm3                       /* (5,7) */
        /* stage 3 */
        VCE %ymm9,  %ymm10                      /* (1,2) */
        VCE %ymm13, %ymm1                       /* (5,6) */
        /* stage 4 */
        VCE %ymm8,  %ymm12                      /* (0,4) */
        VCE %ymm11, %ymm3                       /* (3,7) */
        /* stage 5 */
        VCE %ymm10, %ymm12                      /* (2,4) */
        VCE %ymm9,  %ymm13                      /* (1,5) */
        /* stage 6 */
        VCE %ymm9,  %ymm10                      /* (1,2) */
        VCE %ymm11, %ymm1                       /* (3,6) */
        /* stage 7 */
        VCE %ymm11, %ymm13                      /* (3,5) */
        /* stage 8 */
        VCE %ymm10, %ymm13                      /* (2,3) sorted positions */
        VCE %ymm11, %ymm12                      /* (4,5) */

        /* After the network the ascending order of planes is:
         *   p0=%ymm8 p1=%ymm9 p2=%ymm10 p3=%ymm13
         *   p4=%ymm11 p5=%ymm12 p6=%ymm1 p7=%ymm3
         */

        /* -------- transpose back -------- */
        TR4 %ymm8, %ymm9, %ymm10, %ymm13, %ymm0, %ymm2, %ymm4, %ymm6, \
            %ymm5, %ymm7, %ymm14, %ymm15
        /* ymm0..ymm6 = groups 0..3, elements 0..3 */
        vmovapd         %ymm0, %ymm8
        vmovapd         %ymm2, %ymm9
        vmovapd         %ymm4, %ymm10
        vmovapd         %ymm6, %ymm13

        TR4 %ymm11, %ymm12, %ymm1, %ymm3, %ymm0, %ymm2, %ymm4, %ymm6, \
            %ymm5, %ymm7, %ymm14, %ymm15
        /* ymm0..ymm6 = groups 0..3, elements 4..7 */

        vmovupd         %ymm8,  0(%r10)
        vmovupd         %ymm0,  32(%r10)
        vmovupd         %ymm9,  64(%r10)
        vmovupd         %ymm2,  96(%r10)
        vmovupd         %ymm10, 128(%r10)
        vmovupd         %ymm4,  160(%r10)
        vmovupd         %ymm13, 192(%r10)
        vmovupd         %ymm6,  224(%r10)

        addq            $256, %r10
        decq            %r9
        jne             .Lblock

        /* advance base pointer past processed groups */
        movq            %r10, %rsi
        andq            $3, %r8                 /* leftover groups */
        jmp             .Ltail_check

.Ltail:
        andq            $3, %r8
.Ltail_check:
        testq           %r8, %r8
        je              .Ldone

        /* -------- scalar tail: one group at a time -------- */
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
        SCE 24, 56

        SCE 16, 32
        SCE 8,  40

        SCE 8,  16
        SCE 24, 48

        SCE 24, 40

        SCE 16, 24
        SCE 32, 40

        addq            $64, %rsi
        decq            %r8
        jne             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section        .note.GNU-stack,"",@progbits
