/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * Computes y[i] += a * x[i]  for i = 0 .. n-1.
 *
 * System V AMD64 calling convention:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *   %rdx  = y
 *
 * Uses AVX/AVX2 (256-bit) for the bulk of the data and SSE2 scalar
 * arithmetic for the tail.  No callee-saved registers are used, so no
 * stack frame is required.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* ymm0 = { a, a, a, a }  (register-source broadcast needs AVX2) */
        vbroadcastsd    %xmm0, %ymm0

        /* ---- Main loop: 16 doubles per iteration (4 x 4-lane blocks) ---- */
        movq    %rdi, %r8               /* save n for remainder handling */
        shrq    $4, %rdi                /* rdi = number of 16-double blocks */
        jz      .Lrem4                  /* skip if fewer than 16 elements */

.Lloop16:
        vmovupd    (%rsi),  %ymm1
        vmovupd  32(%rsi),  %ymm2
        vmovupd  64(%rsi),  %ymm3
        vmovupd  96(%rsi),  %ymm4
        vmulpd   %ymm0,  %ymm1,  %ymm1   /* a * x */
        vmulpd   %ymm0,  %ymm2,  %ymm2
        vmulpd   %ymm0,  %ymm3,  %ymm3
        vmulpd   %ymm0,  %ymm4,  %ymm4
        vaddpd    (%rdx),  %ymm1, %ymm1  /* + y */
        vaddpd  32(%rdx),  %ymm2, %ymm2
        vaddpd  64(%rdx),  %ymm3, %ymm3
        vaddpd  96(%rdx),  %ymm4, %ymm4
        vmovupd   %ymm1,   (%rdx)
        vmovupd   %ymm2, 32(%rdx)
        vmovupd   %ymm3, 64(%rdx)
        vmovupd   %ymm4, 96(%rdx)
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rdi
        jnz     .Lloop16

        /* ---- Remainder of 4-double AVX blocks (n % 16 elements) ---- */
.Lrem4:
        andl    $15, %r8d               /* r8 = n % 16 */
        movq    %r8, %r9
        andl    $3, %r9d                /* r9 = n % 4  (scalar tail count) */
        shrq    $2, %r8                 /* r8 = number of 4-double blocks */
        jz      .Lrem1

.Lloop4:
        vmovupd   (%rsi),  %ymm1
        vmulpd   %ymm0,  %ymm1,  %ymm1
        vaddpd    (%rdx),  %ymm1, %ymm1
        vmovupd   %ymm1,   (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r8
        jnz     .Lloop4

        /* ---- Scalar tail: 1 double at a time (n % 4 leftover) ---- */
.Lrem1:
        testq   %r9, %r9
        jz      .Ldone
.Lloop1:
        movsd   (%rsi),  %xmm1
        mulsd   %xmm0,  %xmm1
        addsd   (%rdx),  %xmm1
        movsd   %xmm1,   (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r9
        jnz     .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
