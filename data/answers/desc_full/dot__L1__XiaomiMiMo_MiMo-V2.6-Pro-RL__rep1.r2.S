/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * returns x[0]*y[0] + x[1]*y[1] + ... + x[n-1]*y[n-1]
 *
 * SSE2/AVX/AVX2 only (no AVX-512), no function calls.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* accumulators: 4 x 4 lanes (4 doubles each) + 2-lane tail acc */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm5, %xmm5, %xmm5

        movq    %rdi, %rax              /* elements still to process */
        cmpq    $16, %rax
        jb      .Lrest8

        /* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
        .p2align 4
.Lmain:
        vmovupd   (%rsi),   %ymm8
        vmovupd  32(%rsi),  %ymm9
        vmovupd  64(%rsi),  %ymm10
        vmovupd  96(%rsi),  %ymm11

        vmulpd    (%rdx),   %ymm8,  %ymm8
        vmulpd   32(%rdx),  %ymm9,  %ymm9
        vmulpd   64(%rdx),  %ymm10, %ymm10
        vmulpd   96(%rdx),  %ymm11, %ymm11

        vaddpd   %ymm8,  %ymm0, %ymm0
        vaddpd   %ymm9,  %ymm1, %ymm1
        vaddpd   %ymm10, %ymm2, %ymm2
        vaddpd   %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lmain

        /* ---- tail: 8 doubles (64 bytes) per iteration ---- */
.Lrest8:
        cmpq    $8, %rax
        jb      .Lrest2
        vmovupd   (%rsi),  %ymm8          /* 4 doubles */
        vmovupd  32(%rsi), %ymm9          /* 4 doubles  => 8 total */
        vmulpd    (%rdx),  %ymm8, %ymm8
        vmulpd   32(%rdx), %ymm9, %ymm9
        vaddpd   %ymm8, %ymm0, %ymm0
        vaddpd   %ymm9, %ymm1, %ymm1
        addq    $64, %rsi                 /* 8 doubles advanced */
        addq    $64, %rdx
        subq    $8, %rax
        jmp     .Lrest8

        /* ---- tail: 2 doubles (16 bytes) per iteration ---- */
.Lrest2:
        cmpq    $2, %rax
        jb      .Lrest1
        vmovupd  (%rsi), %xmm8            /* 2 doubles */
        vmulpd   (%rdx), %xmm8, %xmm8
        vaddpd   %xmm8, %xmm5, %xmm5      /* 128-bit: keeps ymm0..3 intact */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rax
        jmp     .Lrest2

        /* ---- tail: final single element (odd n) ---- */
.Lrest1:
        testq   %rax, %rax
        jz      .Lreduce
        vmovsd  (%rsi), %xmm8
        vmulsd  (%rdx), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm5, %xmm5

        /* ---- horizontal reduction ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0       /* 2 lanes left */
        vaddpd  %xmm5, %xmm0, %xmm0       /* add tail partials */

        vpermilpd $1, %xmm0, %xmm1        /* xmm1[0] = xmm0[1] */
        vaddsd  %xmm1, %xmm0, %xmm0

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
