/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m row-major: A[i][j] == A[i*m + j].
 * s, p have m elements; q, r have n elements.
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r = 8(%rsp)
 *
 * GNU as, AT&T syntax, x86-64 Linux.  Uses AVX/AVX2 (no AVX-512, no calls).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* ---- setup: get the 7th argument and the row stride 8*m ---- */
        movq    8(%rsp), %r10            /* r10 = &r[0] (before any push)   */
        leaq    0(,%rdi,8), %rax         /* rax = 8*m = row stride of A     */
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /* ============================================================
         * Phase 0:  s[0 .. m-1] = 0
         *   r13 = pS (running s pointer), rdi = one-past-end of s
         *   vector step 32 bytes (4 doubles), then scalar step 8 bytes
         *   -> exactly floor(m/4) + (m mod 4) stores, never past the end
         * ============================================================ */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %r13               /* pS = s                          */
        leaq    (%rcx,%rax), %rdi        /* end of s                        */

.Lzero_vec:
        leaq    32(%r13), %r11
        cmpq    %rdi, %r11               /* pS+32 > end ?                   */
        ja      .Lzero_tail
        vmovupd %ymm0, (%r13)
        movq    %r11, %r13
        jmp     .Lzero_vec

.Lzero_tail:
        cmpq    %rdi, %r13
        jae     .Lrows                   /* pS >= end: s is all zero        */
        vmovsd  %xmm0, (%r13)
        addq    $8, %r13
        jmp     .Lzero_tail

        /* ============================================================
         * Row loop: rsi = number of rows still to do (starts at n, >= 1)
         *   rbx  = pA  (running A pointer, current row)
         *   r12  = pP  (running p pointer)
         *   r13  = pS  (running s pointer)
         *   rdi  = ie  (one-past-end of the current row = row base + 8*m)
         *   rax  = 8*m (row stride of A)          r10 = &r[i] (advances +8)
         *   r8   = &q[i] (advances +8)            r9  = &p[0] (fixed)
         *   rcx = s base, rdx = current row base of A
         *   ymm6  = r[i] broadcast,  ymm2..ymm5 = packed dot accumulators,
         *   xmm11 = scalar tail dot accumulator
         * ============================================================ */
.Lrows:
        vmovsd  (%r10), %xmm8            /* r[i]                            */
        vbroadcastsd %xmm8, %ymm6        /* AVX2: all 4 lanes = r[i]        */
        movq    %rdx, %rbx               /* pA = row base of A              */
        movq    %r9, %r12                /* pP = p[0]                       */
        movq    %rcx, %r13               /* pS = s[0]                       */
        leaq    (%rdx,%rax), %rdi        /* ie = row base + 8*m             */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %xmm11, %xmm11, %xmm11

        /* ------------------------------------------------------------
         * Phase A: 16 doubles (128 bytes) per iteration, 4 sub-chunks
         *   of 4 doubles at byte offsets 0, 32, 64, 96
         *   q-accumulators: ymm2, ymm3, ymm4, ymm5 (one per sub-chunk)
         * ---------------------------------------------------------- */
.La_test:
        leaq    128(%rbx), %r11
        cmpq    %rdi, %r11               /* pA+128 > ie ?                   */
        ja      .Lb_test

        /* sub-chunk 0 */
        vmovupd 0(%rbx), %ymm0           /* A[i][j..j+3]                    */
        vmovupd 0(%r12), %ymm1           /* p[j..j+3]                       */
        vmulpd  %ymm1, %ymm0, %ymm7      /* A*p                             */
        vaddpd  %ymm7, %ymm2, %ymm2      /* accumulate for q[i]             */
        vmulpd  %ymm6, %ymm0, %ymm7      /* r[i]*A                          */
        vmovupd 0(%r13), %ymm1           /* s[j..j+3]                       */
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, 0(%r13)           /* s[j..j+3] += r[i]*A[i][j..j+3]  */

        /* sub-chunk 1 */
        vmovupd 32(%rbx), %ymm0
        vmovupd 32(%r12), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  %ymm6, %ymm0, %ymm7
        vmovupd 32(%r13), %ymm1
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r13)

        /* sub-chunk 2 */
        vmovupd 64(%rbx), %ymm0
        vmovupd 64(%r12), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm0, %ymm7
        vmovupd 64(%r13), %ymm1
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, 64(%r13)

        /* sub-chunk 3 */
        vmovupd 96(%rbx), %ymm0
        vmovupd 96(%r12), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm0, %ymm7
        vmovupd 96(%r13), %ymm1
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, 96(%r13)

        addq    $128, %rbx
        addq    $128, %r12
        addq    $128, %r13
        jmp     .La_test

        /* ------------------------------------------------------------
         * Phase B: 4 doubles (32 bytes) per iteration -> ymm2
         * ---------------------------------------------------------- */
.Lb_test:
        leaq    32(%rbx), %r11
        cmpq    %rdi, %r11               /* pA+32 > ie ?                    */
        ja      .Lc_test

        vmovupd (%rbx), %ymm0
        vmovupd (%r12), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm0, %ymm7
        vmovupd (%r13), %ymm1
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%r13)

        addq    $32, %rbx
        addq    $32, %r12
        addq    $32, %r13
        jmp     .Lb_test

        /* ------------------------------------------------------------
         * Phase C: scalar tail (0..3 elements, m mod 4)
         *   xmm8 = r[i], xmm9/xmm10 temporaries, xmm11 scalar dot sum
         * ---------------------------------------------------------- */
.Lc_test:
        cmpq    %rdi, %rbx               /* pA >= ie ?                      */
        jae     .Lreduce

        vmovsd  (%rbx), %xmm9            /* A[j]                            */
        vmovsd  (%r12), %xmm10           /* p[j]                            */
        vmulsd  %xmm10, %xmm9, %xmm10    /* A[j]*p[j]                       */
        vaddsd  %xmm10, %xmm11, %xmm11   /* dot accumulator                 */
        vmulsd  %xmm9, %xmm8, %xmm10     /* r[i]*A[j]                       */
        vmovsd  (%r13), %xmm9            /* s[j]                            */
        vaddsd  %xmm10, %xmm9, %xmm9     /* s[j] + r[i]*A[j]                */
        vmovsd  %xmm9, (%r13)
        addq    $8, %rbx
        addq    $8, %r12
        addq    $8, %r13
        jmp     .Lc_test

        /* ------------------------------------------------------------
         * Reduce the packed accumulators and store q[i]
         * ---------------------------------------------------------- */
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2      /* ymm2 = all 16 packed sums       */
        vextractf128 $1, %ymm2, %xmm3    /* high 128 bits                   */
        vaddpd  %xmm3, %xmm2, %xmm2      /* two doubles left                */
        vpermilpd $1, %xmm2, %xmm3       /* swap lanes                      */
        vaddsd  %xmm3, %xmm2, %xmm2      /* one double with the packed sum  */
        vaddsd  %xmm11, %xmm2, %xmm2     /* plus the scalar tail            */
        vmovsd  %xmm2, (%r8)             /* q[i]                            */
        addq    $8, %r8

        /* ------------------------------------------------------------
         * Advance to the next row
         * ---------------------------------------------------------- */
        addq    %rax, %rdx               /* next row of A                   */
        addq    $8, %r10                 /* next r[i]                       */
        decq    %rsi
        jnz     .Lrows

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
