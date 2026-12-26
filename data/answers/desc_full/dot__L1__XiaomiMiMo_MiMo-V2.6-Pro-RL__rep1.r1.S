/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * s = x[0]*y[0] + ... + x[n-1]*y[n-1]
 *
 * SSE2/AVX only (AVX-512 not used), no calls, no stack usage.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vpxor   %ymm0, %ymm0, %ymm0     /* 4 accumulator vectors = 16 doubles */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm5, %xmm5, %xmm5     /* tail accumulator (2 lanes) */

        movq    %rdi, %rax              /* remaining elements */
        cmpq    $16, %rax
        jb      .Lrest8

        /* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
        .p2align 4
.Lmain:
        vmovupd   (%rsi), %ymm8
        vmovupd  32(%rsi), %ymm9
        vmovupd  64(%rsi), %ymm10
        vmovupd  96(%rsi), %ymm11

        vmulpd   (%rdx), %ymm8,  %ymm8
        vmulpd  32(%rdx), %ymm9,  %ymm9
        vmulpd  64(%rdx), %ymm10, %ymm10
        vmulpd  96(%rdx), %ymm11, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rax               /* 16 elements consumed */
        cmpq    $16, %rax
        jae     .Lmain

        /* ---- clean-up: 8 doubles at a time ---- */
.Lrest8:
        cmpq    $8, %rax
        jb      .Lrest2
        vmovupd  (%rsi), %ymm8
        vmulpd   (%rdx), %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0
        addq     $32, %rsi
        addq     $32, %rdx
        subq     $8, %rax
        jmp     .Lrest8

        /* ---- clean-up: 2 doubles at a time ---- */
.Lrest2:
        cmpq    $2, %rax
        jb      .Lrest1
        vmovupd  (%rsi), %xmm8
        vmulpd   (%rdx), %xmm8, %xmm8
        vaddpd   %xmm8, %xmm5, %xmm5    /* 128-bit op: leaves ymm0..3 intact */
        addq     $16, %rsi
        addq     $16, %rdx
        subq     $2, %rax
        jmp     .Lrest2

        /* ---- clean-up: final odd element ---- */
.Lrest1:
        testq   %rax, %rax
        jz      .Lreduce
        vmovsd  (%rsi), %xmm8
        vmulsd  (%rdx), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm5, %xmm5     /* keeps tail's second lane */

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
