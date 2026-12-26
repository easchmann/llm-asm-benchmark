/* trmv - multiply a lower-triangular matrix by a vector.
 *
 *   void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]      for i = 0 .. n-1
 *
 * System V AMD64 arguments: rdi = n, rsi = L, rdx = x, rcx = y.
 * L is row-major; only entries with j <= i are valid.
 *
 * Uses AVX (256-bit, 4 doubles/vector). No FMA, no AVX-512, no calls,
 * no callee-saved registers, no stack frame.
 */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    leaq    (,%rdi,8), %r8        /* r8  = row stride in bytes = 8*n      */
    xorl    %r9d, %r9d            /* r9  = i = 0                          */
    testq   %rdi, %rdi
    je      .Ldone                /* defensive; contract guarantees n >= 1 */

    /* ---------------- outer loop: one row per iteration -------------- */
.Louter:
    leaq    1(%r9), %r10          /* r10 = count = i+1 valid elements     */
    xorl    %r11d, %r11d          /* r11 = j = 0                          */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator A = 0                    */
    vxorpd  %ymm1, %ymm1, %ymm1   /* accumulator B = 0                    */

    /* Phase A: 8 doubles per iteration, two independent accumulators.   */
    movq    %r10, %rax
    shrq    $3, %rax              /* iterations = count / 8               */
    je      .LphaseB
    .p2align 4, 0x90
.Lloop8:
    vmovupd (%rsi,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi,%r11,8), %ymm3
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    decq    %rax
    jne     .Lloop8

    /* Phase B: one 4-wide step iff bit 2 of count is set.               */
.LphaseB:
    testq   $4, %r10
    je      .Lreduce
    vmovupd (%rsi,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

    /* Merge accumulators; horizontal reduction to scalar in xmm0.       */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   /* two partial sums in 128 bits         */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   /* total in low 64 bits                 */

    /* Phase C: scalar tail of 0..3 leftover elements.                   */
    movq    %r10, %rax
    andq    $3, %rax
    je      .Lstore
.Ltail:
    vmovsd  (%rsi,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    decq    %rax
    jne     .Ltail

    /* Store y[i], advance to next row.                                  */
.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)   /* y[i] = dot product                   */
    addq    %r8, %rsi             /* row pointer += 8*n                   */
    incq    %r9                   /* i++                                  */
    cmpq    %rdi, %r9
    jne     .Louter

.Ldone:
    vzeroupper                    /* avoid AVX->SSE transition penalty    */
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
