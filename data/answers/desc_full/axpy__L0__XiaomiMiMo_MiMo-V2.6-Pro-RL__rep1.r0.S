/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   n  -> %rdi          a -> %xmm0          x -> %rsi          y -> %rdx
 *
 * Only SSE2/AVX scalar & packed double instructions are used (no FMA,
 * no AVX-512, no calls).  The multiply and the add are kept as separate
 * operations so the per-element rounding matches the C expression.
 * x and y are accessed with unaligned move instructions, so alignment
 * does not matter.
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast a into all four lanes of ymm0 */
        vbroadcastsd %xmm0, %ymm0

        /* ---------- 8 doubles (two ymm vectors) per iteration ---------- */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* rcx = n / 8  */
        jz      .Lrem4

        .p2align 4
.Lloop8:
        vmovupd  0(%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1     /* a * x[i]     */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd   0(%rdx), %ymm1, %ymm1  /* + y[i]       */
        vaddpd  32(%rdx), %ymm2, %ymm2
        vmovupd %ymm1,  0(%rdx)
        vmovupd %ymm2, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $1, %rcx
        jnz     .Lloop8

        /* ---------------- remaining elements ---------------- */
.Lrem4:
        testq   $4, %rdi                /* 4 doubles left? */
        jz      .Lrem2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx

.Lrem2:
        testq   $2, %rdi                /* 2 doubles left? */
        jz      .Lrem1
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1     /* xmm0 holds [a, a] in low lanes */
        vaddpd  (%rdx), %xmm1, %xmm1
        vmovupd %xmm1, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx

.Lrem1:
        testq   $1, %rdi                /* 1 double left?  */
        jz      .Ldone
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1     /* low 64 bits of xmm0 == a */
        vaddsd  (%rdx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
