/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 *   y[i] <- a * x[i] + y[i],   i = 0 .. n-1
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax), Linux.
 *
 *   n   : %rdi
 *   a   : %xmm0
 *   x   : %rsi
 *   y   : %rdx
 *
 * Implementation: ymm (256-bit) loop of 4 doubles, unrolled x2,
 * then a 128-bit SSE2 loop of 2 doubles, then a scalar tail for the
 * last element.  Unaligned loads/stores, so no alignment is assumed.
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 * No calls are made and no stack frame is required.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* ymm1 = [a, a, a, a]  (xmm1 = [a, a] for the SSE tail) */
        vbroadcastsd    %xmm0, %ymm1

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* number of 4-double chunks */
        jz      .L_tail                 /* fewer than 4 elements */

        /* unroll x2 (8 doubles per iteration) while we have 2 chunks */
        cmpq    $2, %rcx
        jb      .L_avx4

        .p2align 4
.L_avx8:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd (%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2     /* a * x */
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm2, %ymm2     /* a * x + y */
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm2, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $2, %rcx
        cmpq    $2, %rcx
        jae     .L_avx8

        testq   %rcx, %rcx
        jz      .L_tail

        /* one remaining 4-double chunk */
.L_avx4:
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx

.L_tail:
        andq    $3, %rdi                /* remaining elements: 0..3 */
        cmpq    $2, %rdi
        jb      .L_scalar

        /* 2-double chunks with SSE2 (128-bit) */
        .p2align 4
.L_sse2:
        movupd  (%rsi), %xmm2
        movupd  (%rdx), %xmm3
        mulpd   %xmm1, %xmm2
        addpd   %xmm3, %xmm2
        movupd  %xmm2, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
        cmpq    $2, %rdi
        jae     .L_sse2

.L_scalar:
        testq   %rdi, %rdi
        jz      .L_done
        movsd   (%rsi), %xmm2
        movsd   (%rdx), %xmm3
        mulsd   %xmm1, %xmm2
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rdx)

.L_done:
        vzeroupper                      /* keep the ABI correct for callees */
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
