/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64 ABI:  rdi = n, rsi = x, rdx = y, result in xmm0
 *  Uses AVX (256-bit) with 4 independent accumulators, then AVX/SSE2 for
 *  horizontal reduction.  No calls, no stack usage.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y */
    testq   %rdi, %rdi
    jle     .Lzero

    movq    %rsi, %r8              /* r8 = running pointer into x */
    movq    %rdx, %r9              /* r9 = running pointer into y */

    movq    %rdi, %rcx
    andq    $15, %rcx              /* rcx = n % 16  (tail count) */
    shrq    $4, %rdi               /* rdi = n / 16  (main loop count) */

    vxorpd  %ymm8,  %ymm8,  %ymm8  /* 4 accumulators of 4 doubles each */
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11

    testq   %rdi, %rdi
    je      .L8

    .p2align 4
.L16:
    vmovupd   (%r8),      %ymm0
    vmovupd  32(%r8),      %ymm1
    vmovupd  64(%r8),      %ymm2
    vmovupd  96(%r8),      %ymm3

    vmulpd   (%r9),       %ymm0, %ymm0
    vmulpd  32(%r9),      %ymm1, %ymm1
    vmulpd  64(%r9),      %ymm2, %ymm2
    vmulpd  96(%r9),      %ymm3, %ymm3

    addq    $128, %r8
    addq    $128, %r9

    vaddpd  %ymm0, %ymm8,  %ymm8
    vaddpd  %ymm1, %ymm9,  %ymm9
    vaddpd  %ymm2, %ymm10, %ymm10
    vaddpd  %ymm3, %ymm11, %ymm11

    decq    %rdi
    jnz     .L16

    /* ---- tail: rcx = remaining elements, 0..15 ---- */
.L8:
    cmpq    $8, %rcx
    jb      .L4
    vmovupd   (%r8),   %ymm0
    vmovupd  32(%r8),  %ymm1
    vmulpd   (%r9),   %ymm0, %ymm0
    vmulpd  32(%r9),  %ymm1, %ymm1
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm1, %ymm9, %ymm9
    addq    $64, %r8
    addq    $64, %r9
    subq    $8, %rcx

.L4:
    cmpq    $4, %rcx
    jb      .L2
    vmovupd (%r8), %ymm0
    vmulpd  (%r9), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx

.L2:
    cmpq    $2, %rcx
    jb      .L1
    /* 128-bit load/mul: upper lane stays zero, safe accumulator padding */
    vmovupd (%r8), %xmm0
    vmulpd  (%r9), %xmm0, %xmm0
    vaddpd  %ymm0, %ymm8, %ymm8
    addq    $16, %r8
    addq    $16, %r9
    subq    $2, %rcx

.L1:
    testq   %rcx, %rcx
    je      .Lreduce
    vmovsd  (%r8), %xmm0
    vmulsd  (%r9), %xmm0, %xmm0
    vaddpd  %ymm0, %ymm8, %ymm8

    /* ---- horizontal reduction ---- */
.Lreduce:
    vaddpd  %ymm9,  %ymm8,  %ymm0
    vaddpd  %ymm11, %ymm10, %ymm1
    vaddpd  %ymm1,  %ymm0,  %ymm0     /* 4 partials */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       /* 2 partials */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* final sum */
    vzeroupper
    ret

    .p2align 4
.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0       /* n <= 0 -> 0.0 (defensive) */
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
