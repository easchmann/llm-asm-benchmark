/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * s = x[0]*y[0] + ... + x[n-1]*y[n-1]
 *
 * SSE2/AVX only (no AVX2/AVX-512), no calls, no stack usage.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vpxor   %ymm0, %ymm0, %ymm0     /* 4 partial sums, 8 doubles each */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm5, %ymm5, %ymm5     /* tail partial sum (2 lanes) */

        movq    %rdi, %rax              /* remaining elements */
        cmpq    $32, %rax
        jb      .Lrest8

        /* ---- main loop: 32 doubles per iteration ---- */
        .p2align 4
.Lmain:
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm6
        vmovupd 64(%rsi), %ymm7
        vmovupd 96(%rsi), %ymm8

        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm6, %ymm6
        vmulpd  64(%rdx), %ymm7, %ymm7
        vmulpd  96(%rdx), %ymm8, %ymm8

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $32, %rax
        cmpq    $32, %rax
        jae     .Lmain

        /* ---- clean-up: 8 doubles at a time ---- */
.Lrest8:
        cmpq    $8, %rax
        jb      .Lrest2
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $8, %rax
        jmp     .Lrest8

        /* ---- clean-up: 2 doubles at a time ---- */
.Lrest2:
        cmpq    $2, %rax
        jb      .Lrest1
        vmovupd (%rsi), %xmm4
        vmulpd  (%rdx), %xmm4, %xmm4
        vaddpd  %xmm4, %xmm5, %xmm5     /* 128-bit op: keeps ymm0..3 intact */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rax
        jmp     .Lrest2

        /* ---- clean-up: final odd element ---- */
.Lrest1:
        testq   %rax, %rax
        jz      .Lreduce
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5

        /* ---- horizontal reduction ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 lanes left */
        vaddpd  %xmm5, %xmm0, %xmm0     /* add tail partials */

        vpermilpd $1, %xmm0, %xmm1      /* xmm1[0] = xmm0[1] */
        vaddsd  %xmm1, %xmm0, %xmm0

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
