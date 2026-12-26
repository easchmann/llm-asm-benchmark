/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI: n = %rdi, a = %xmm0, x = %rsi, y = %rdx
 * y[i] = a * x[i] + y[i]  for i in [0, n)
 *
 * AVX2 / SSE2 only (no AVX-512), no external calls.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        vbroadcastsd %xmm0, %ymm0           /* ymm0 = (a, a, a, a)          */

        movq    %rdi, %rcx
        shrq    $3, %rcx                    /* number of 8-element blocks   */
        movq    %rdi, %r8
        andq    $7, %r8                     /* leftover elements (0..7)     */

        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm1               /* x[i .. i+3]                  */
        vmovupd 32(%rsi), %ymm2             /* x[i+4 .. i+7]                */
        vmulpd  %ymm0, %ymm1, %ymm1         /* a * x[...]                   */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%rdx), %ymm1, %ymm1        /* a * x[...] + y[...]          */
        vaddpd  32(%rdx), %ymm2, %ymm2
        vmovupd %ymm1, (%rdx)               /* y[...] = ...                 */
        vmovupd %ymm2, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lloop8

.Ltail:
        testq   %r8, %r8
        jz      .Ldone
        cmpq    $4, %r8
        jb      .Ltail2

        /* 4 elements: one AVX vector */
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r8

.Ltail2:
        cmpq    $2, %r8
        jb      .Ltail1

        /* 2 elements: one SSE vector (xmm0 holds (a, a)) */
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vaddpd  (%rdx), %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %r8

.Ltail1:
        testq   %r8, %r8
        jz      .Ldone

        /* last element */
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack, "", @progbits
