/*
 * dot - dot product of two double-precision vectors.
 *
 *   double dot(long n, const double *x, const double *y);
 *
 * Returns sum_{i=0}^{n-1} x[i] * y[i].
 *
 * System V AMD64 ABI: n -> %rdi, x -> %rsi, y -> %rdx, double result -> %xmm0.
 * Uses AVX (256-bit) only; no AVX-512.  No calls, no stack frame, no
 * callee-saved registers are modified.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    /* %xmm0 holds the scalar accumulator (alignment prologue + leftover tail). */
    vxorpd  %xmm0, %xmm0, %xmm0

    testq   %rdi, %rdi                  /* defensive: n == 0 -> 0.0      */
    jz      .Ldone

    /*
     * Scalar prologue: consume elements one by one until x is 32-byte
     * aligned, so the vector loop can use aligned loads (vmovapd) for x.
     * y is always fetched through the unaligned-capable memory operand of
     * vmulpd, so its alignment never matters.
     */
.Lalign:
    testl   $31, %esi                   /* x 32-byte aligned?            */
    jz      .Laligned
    movsd   (%rsi), %xmm9
    mulsd   (%rdx), %xmm9
    addsd   %xmm9, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jz      .Ldone                      /* ran out of elements           */
    jmp     .Lalign

.Laligned:
    /* Four independent 256-bit accumulators hide the FP add latency. */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    /* Main loop: 16 doubles (4 x 4 doubles) per iteration. */
    .p2align 4
.Lloop16:
    cmpq    $16, %rdi
    jb      .Lrest

    vmovapd   0(%rsi), %ymm5
    vmovapd  32(%rsi), %ymm6
    vmovapd  64(%rsi), %ymm7
    vmovapd  96(%rsi), %ymm8

    vmulpd    0(%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  32(%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  64(%rdx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmulpd  96(%rdx), %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    jmp     .Lloop16

    /* Trailing chunks of 4 doubles (x is still 32-byte aligned here). */
    .p2align 4
.Lrest:
    cmpq    $4, %rdi
    jb      .Ltail
    vmovapd (%rsi), %ymm5
    vmulpd  (%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lrest

    /* 1..3 leftover elements, done one at a time. */
.Ltail:
    testq   %rdi, %rdi
    jz      .Lreduce
    .p2align 4
.Ltail_loop:
    movsd   (%rsi), %xmm9
    mulsd   (%rdx), %xmm9
    addsd   %xmm9, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jnz     .Ltail_loop

.Lreduce:
    /* Collapse the four vector accumulators into %xmm0. */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm9
    vaddpd  %xmm9, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         /* grand total in both lanes     */
    vaddsd  %xmm1, %xmm0, %xmm0         /* add scalar accumulator        */

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
