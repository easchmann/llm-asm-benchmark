/*
 *  void axpy(long n, double a, const double *x, double *y);
 *
 *  System V AMD64:  n in %rdi, a in %xmm0, x in %rsi, y in %rdx, void return.
 *
 *  y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 *  Strategy (adapted from the plan):
 *    - compute end pointer = x + 8*n
 *    - broadcast a into ymm0 (== [a,a] in xmm0 for the 2-wide step, == a in lane 0
 *      for the scalar step), so one broadcast serves all three loops
 *    - AVX loop: 4 doubles / 32 bytes per iteration (unaligned moves)
 *    - SSE/AVX-128 tail: 2 doubles if 16 or more bytes remain
 *    - scalar tail: 1 double if 8 or more bytes remain
 *    - separate mul + add (no FMA) so results match the scalar reference
 *    - no callee-saved registers touched, no stack frame, leaf function
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        leaq    (%rsi,%rdi,8), %rcx      /* rcx = one-past-end of x (bytes) */
        vbroadcastsd %xmm0, %ymm0        /* ymm0 = [a a a a]  (xmm0 low 128 = [a a]) */

        .p2align 4
.Lloop4:                                /* 4 doubles (256 bits) per iteration */
        leaq    32(%rsi), %rax           /* check room for one full vector */
        cmpq    %rcx, %rax
        ja      .Ltail2                  /* < 32 bytes left -> try 2-wide step */

        vmovupd (%rsi), %ymm1            /* ymm1 = x[i..i+3] */
        vmulpd  %ymm0, %ymm1, %ymm1      /* ymm1 = a * x[i..i+3] */
        vmovupd (%rdx), %ymm2            /* ymm2 = y[i..i+3] */
        vaddpd  %ymm1, %ymm2, %ymm2      /* ymm2 = a*x + y */
        vmovupd %ymm2, (%rdx)            /* y[i..i+3] = ... */

        addq    $32, %rsi
        addq    $32, %rdx
        jmp     .Lloop4

.Ltail2:                                /* 2 doubles (128 bits), at most once */
        leaq    16(%rsi), %rax
        cmpq    %rcx, %rax
        ja      .Ltail1

        vmovupd (%rsi), %xmm1            /* xmm1 = x[i..i+1] */
        vmulpd  %xmm0, %xmm1, %xmm1      /* xmm0 holds [a,a] */
        vmovupd (%rdx), %xmm2
        vaddpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%rdx)

        addq    $16, %rsi
        addq    $16, %rdx

.Ltail1:                                /* 1 double (64 bits), at most once */
        cmpq    %rcx, %rsi
        jae     .Ldone

        vmovsd  (%rsi), %xmm1            /* xmm1 = x[i] */
        vmulsd  %xmm0, %xmm1, %xmm1      /* lane 0 of xmm0 == a */
        vmovsd  (%rdx), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
