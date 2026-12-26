/* ------------------------------------------------------------------
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * Row-major storage.  Computes the equivalent of
 *
 *     for (i = 0 .. n-1)
 *         for (j = 0 .. i)                  C[i*n+j] *= beta;
 *         for (k = 0 .. m-1)
 *             for (j = 0 .. i)              C[i*n+j] += alpha*A[i*m+k]*A[j*m+k];
 *
 * Restructured as, for each (i, j<=i):
 *     s = dot( A[i][0..m-1], A[j][0..m-1] )       (SIMD over k)
 *     C[i][j] = beta*C[i][j] + alpha*s
 *
 * Only the lower triangle (j <= i) is ever touched.  The SIMD dot
 * product reassociates the FP additions relative to the scalar nest
 * (the standard, expected consequence of vectorization).
 *
 * System V args:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *                 rdx = C, rcx = A
 *
 * Register use after prologue:
 *   r15 = n        r14 = m        r13 = C base    r12 = A base
 *   xmm13 = alpha  xmm12 = beta   r8  = m*8 (A row stride, bytes)
 *   rbx = i        rdi = &A[i*m]  rdx = &C[i*n]
 *   r10 = j        rsi = &A[j*m] (walks by r8)    r11 = k
 *   rax, rcx, r9 = scratch
 *   ymm0, ymm1 = dot-product accumulator chains
 *   ymm2, ymm3 = load temporaries, xmm0..xmm3 = scalar/reduce temps
 *
 * Uses SSE2 + AVX1 only (no FMA, no AVX2 required, no AVX-512).
 * ------------------------------------------------------------------ */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    /* ---- prologue: save callee-saved GPRs, grab arguments -------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* r15 = n                     */
    movq    %rsi, %r14              /* r14 = m                     */
    movq    %rdx, %r13              /* r13 = C                     */
    movq    %rcx, %r12              /* r12 = A                     */
    vmovapd %xmm0, %xmm13           /* xmm13 = alpha               */
    vmovapd %xmm1, %xmm12           /* xmm12 = beta                */
    leaq    (,%r14,8), %r8          /* r8  = m*8 (A row stride)    */

    /* ================= outer loop over i ========================== */
    xorl    %ebx, %ebx              /* i = 0                       */
.Li_loop:
    /* rdi = &A[i*m] */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %rdi
    /* rdx = &C[i*n] */
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax,8), %rdx

    movq    %r12, %rsi              /* rsi = &A[0*m] (row j)       */
    xorl    %r10d, %r10d            /* j = 0                       */

    /* ---------------- loop over j = 0 .. i ------------------------ */
.Lj_loop:
    /* s = dot(A row i, A row j), length m */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator chain 0         */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator chain 1         */
    xorl    %r11d, %r11d            /* k = 0                       */

    /* 8 doubles per iteration, two independent chains */
.Lk8_loop:
    leaq    8(%r11), %rax
    cmpq    %r14, %rax              /* k+8 > m ? done              */
    jg      .Lk8_done
    vmovupd (%rdi,%r11,8), %ymm2
    vmovupd (%rsi,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rdi,%r11,8), %ymm2
    vmovupd 32(%rsi,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $8, %r11
    jmp     .Lk8_loop
.Lk8_done:

    /* one 4-wide step handles the {(m mod 8) >= 4} case */
    leaq    4(%r11), %rax
    cmpq    %r14, %rax              /* k+4 > m ? skip              */
    jg      .Lk4_done
    vmovupd (%rdi,%r11,8), %ymm2
    vmovupd (%rsi,%r11,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11
.Lk4_done:

    /* horizontal reduction of ymm0+ymm1 -> xmm0 (scalar s) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: 0..3 remaining k's */
.Lk_scalar:
    cmpq    %r14, %r11              /* k >= m ? done               */
    jge     .Lk_done
    vmovsd  (%rdi,%r11,8), %xmm2
    vmulsd  (%rsi,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    jmp     .Lk_scalar
.Lk_done:

    /* C[i*n+j] = beta * C[i*n+j] + alpha * s */
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2    /* beta * C                    */
    vmulsd  %xmm13, %xmm0, %xmm3    /* alpha * s                   */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r10,8)

    addq    %r8, %rsi               /* rsi -> A row j+1            */
    incq    %r10                    /* j++                         */
    cmpq    %rbx, %r10              /* continue while j <= i       */
    jle     .Lj_loop

    incq    %rbx                    /* i++                         */
    cmpq    %r15, %rbx              /* continue while i < n        */
    jl      .Li_loop

    /* ---- epilogue ------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
