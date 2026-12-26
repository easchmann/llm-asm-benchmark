/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *     C is n x n, row-major;  A is n x m, row-major.
 *     for i = 0..n-1:
 *         for j = 0..i:
 *             C(i,j) = beta * C(i,j) + alpha * sum_{k=0..m-1} A(i,k) * A(j,k)
 *     Only the lower triangle of C (j <= i) is written; the strict upper
 *     triangle of C is never read or written.
 *
 * System V AMD64:   n = rdi, m = rsi, alpha = xmm0, beta = xmm1, C = rdx, A = rcx
 *
 * ISA: SSE2 / AVX / AVX2 only (no AVX-512, no FMA, no calls).
 *
 * ISA notes on the summation:
 *   The dot product over k is accumulated with 8 independent packed lanes
 *   (two 4-wide AVX accumulators), folded afterwards and then added to the
 *   2-wide and 1-wide tail accumulators.  Every accumulator starts at +0.0,
 *   so lanes that carry no data behave exactly like the initial "+0.0" of a
 *   naive scalar loop (in particular the sign of an all-zero sum matches).
 *   This changes the summation order w.r.t. a strict left-to-right scalar
 *   loop, which is the usual, tolerance-shrinking behaviour expected of a
 *   vectorised BLAS-style kernel.
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- invariants ------------------------------------------------ */
        movq    %rdi, %r12              /* r12 = n                          */
        movq    %rsi, %r13              /* r13 = m                          */
        movq    %rcx, %rbx              /* rbx = A base  (kept forever)      */
        movq    %rdx, %r8               /* r8  = C[i] row pointer, i = 0     */

        movq    %r12, %r14
        shlq    $3, %r14                /* r14 = 8*n  : byte stride of C rows */
        movq    %r13, %r15
        shlq    $3, %r15                /* r15 = 8*m  : byte stride of A rows */
        movq    %r13, %rbp
        shrq    $3, %rbp                /* rbp = m >> 3 : AVX trips of 8      */

        vmovapd %xmm0, %xmm15           /* xmm15 = alpha (never clobbered)   */
        vmovapd %xmm1, %xmm14           /* xmm14 = beta  (never clobbered)   */

        movq    %r12, %rdi              /* rdi = i loop counter               */
        movq    %rbx, %rcx              /* rcx = A[i] row pointer             */

        .p2align 4
.Li:
        /* j loop runs while A[j] row pointer climbs from A[0] up to A[i]+row */
        leaq    (%rcx,%r15), %rax       /* rax = A[i+1] = end sentinel        */
        movq    %rbx, %rsi              /* rsi = A[j] row pointer, j = 0      */
        movq    %r8, %rdx               /* rdx = &C(i,j)                      */

        .p2align 4
.Lj:
        /* ---------------- dot product  S = sum_k A(i,k)*A(j,k) ---------- */
        movq    %rcx, %r9               /* r9  = k pointer into row i of A    */
        movq    %rsi, %r10              /* r10 = k pointer into row j of A    */

        vxorpd  %ymm0, %ymm0, %ymm0     /* main accumulators, ymm0 / ymm1     */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm7, %xmm7, %xmm7     /* 2-wide tail accumulator            */
        vxorpd  %xmm6, %xmm6, %xmm6     /* 1-wide tail accumulator            */

        movq    %rbp, %r11
        testq   %r11, %r11
        je      .Lk_vec_done

        .p2align 4
.Lk_vec:                                /* 8 doubles (64 bytes) per trip      */
        vmovupd (%r9), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%r9), %ymm4          /* independent second add chain       */
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        addq    $64, %r9
        addq    $64, %r10
        decq    %r11
        jne     .Lk_vec

.Lk_vec_done:
        testq   $4, %r13                /* tail: 4 doubles (m & 4)            */
        je      .Lk_skip4
        vmovupd (%r9), %ymm2
        vmovupd (%r10), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r9
        addq    $32, %r10
.Lk_skip4:
        testq   $2, %r13                /* tail: 2 doubles (m & 2)            */
        je      .Lk_skip2
        vmovupd (%r9), %xmm2
        vmovupd (%r10), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm7, %xmm7
        addq    $16, %r9
        addq    $16, %r10
.Lk_skip2:
        testq   $1, %r13                /* tail: 1 double  (m & 1)            */
        je      .Lk_skip1
        vmovsd  (%r9), %xmm2
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6
.Lk_skip1:
        /* ---------------- horizontal reduction -> scalar S in xmm8 ------- */
        vaddpd  %ymm1, %ymm0, %ymm0             /* 8 lanes -> 4              */
        vextractf128 $1, %ymm0, %xmm2           /* high 2 lanes              */
        vaddpd  %xmm2, %xmm0, %xmm0             /* 2 lanes in lane 0,1       */
        vpermilpd $1, %xmm0, %xmm2              /* swap the two lanes        */
        vaddsd  %xmm2, %xmm0, %xmm8             /* xmm8 = 8-wide partial     */
        vpermilpd $1, %xmm7, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm2             /* fold 2-wide tail          */
        vaddsd  %xmm2, %xmm8, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8             /* add 1-wide tail  -> S     */

        /* ---------------- C(i,j) = beta*C(i,j) + alpha*S ---------------- */
        vmulsd  %xmm15, %xmm8, %xmm8            /* alpha * S                 */
        vmovsd  (%rdx), %xmm2                   /* C(i,j)                    */
        vmulsd  %xmm14, %xmm2, %xmm2            /* beta  * C(i,j)            */
        vaddsd  %xmm8, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

        /* ---------------- next j ---------------------------------------- */
        addq    %r15, %rsi                      /* A[j] row += 8*m           */
        addq    $8, %rdx                        /* &C(i,j) += 8              */
        cmpq    %rax, %rsi                      /* rsi == A[i+1] ?           */
        jne     .Lj

        /* ---------------- next i ---------------------------------------- */
        addq    %r15, %rcx                      /* A[i] row += 8*m           */
        addq    %r14, %r8                       /* C[i] row += 8*n           */
        decq    %rdi
        jne     .Li

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
