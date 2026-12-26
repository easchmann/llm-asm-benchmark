/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *, in/out)
 *
 * Computes: y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * Strategy:
 *   - Main loop: AVX, 4 doubles/vector, unrolled 2x (8 doubles / 64 bytes
 *     per iteration), two independent dependency chains.
 *   - Tail: guarded chunks for n%8 remaining elements, selected by the low
 *     bits of n: 4-double AVX chunk (bit 2), 2-double SSE chunk (bit 1),
 *     1-double scalar chunk (bit 0).
 *   - Arithmetic is explicit multiply-then-add (no FMA), matching the C
 *     expression a * x[i] + y[i].
 *   - No calls, no stack frame, only caller-saved registers used.
 */

    .text
    .p2align 4
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = [a,a,a,a]; xmm0 = [a,a] */
    movq    %rdi, %rax
    andq    $-8, %rax             /* rax = n & ~7 (count for main loop) */
    leaq    (%rsi,%rax,8), %rcx   /* rcx = &x[n & ~7] = loop end pointer */
    testq   %rax, %rax
    jz      .Ltail                /* n < 8: skip main loop entirely */

    .p2align 4
.Lloop:                           /* each pass: y[i..i+7] = a*x[i..i+7] + y[i..i+7] */
    vmulpd  (%rsi), %ymm0, %ymm1  /* chain 1: a * x[i..i+3]   */
    vaddpd  (%rdx), %ymm1, %ymm1  /*        + y[i..i+3]       */
    vmovupd %ymm1, (%rdx)         /* store  y[i..i+3]         */
    vmulpd  32(%rsi), %ymm0, %ymm2 /* chain 2: a * x[i+4..i+7] */
    vaddpd  32(%rdx), %ymm2, %ymm2 /*        + y[i+4..i+7]     */
    vmovupd %ymm2, 32(%rdx)       /* store  y[i+4..i+7]       */
    addq    $64, %rsi
    addq    $64, %rdx
    cmpq    %rcx, %rsi
    jb      .Lloop

.Ltail:                           /* 0..7 elements remain; select by bits of n */
    testq   $4, %rdi              /* bit 2: a 4-double AVX chunk? */
    jz      .Ltail2
    vmulpd  (%rsi), %ymm0, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
.Ltail2:
    testq   $2, %rdi              /* bit 1: a 2-double SSE chunk? */
    jz      .Ltail1
    vmulpd  (%rsi), %xmm0, %xmm1  /* xmm0 low 128 = [a,a] */
    vaddpd  (%rdx), %xmm1, %xmm1
    vmovupd %xmm1, (%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
.Ltail1:
    testq   $1, %rdi              /* bit 0: a final scalar double? */
    jz      .Ldone
    vmulsd  (%rsi), %xmm0, %xmm1  /* xmm0 low 64 = a */
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
.Ldone:
    vzeroupper                    /* clear dirty YMM upper state */
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
