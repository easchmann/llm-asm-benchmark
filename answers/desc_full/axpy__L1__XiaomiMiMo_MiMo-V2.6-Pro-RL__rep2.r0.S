/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 calling convention:
 *   rdi = n          (long)
 *   xmm0 = a         (double)
 *   rsi = x          (const double *)
 *   rdx = y          (double *)        (input and output)
 *
 * Computes:  y[i] = a*x[i] + y[i]   for i = 0 .. n-1
 *
 * Implementation: AVX2 256-bit vector core (4 doubles/step),
 * 2x unrolled (8 doubles/iteration), remainder handled with one
 * 128/256-bit step and an SSE2 scalar epilogue.
 * Only caller-saved registers are used; no calls are made.
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* Broadcast a into all four doubles of ymm0 (ymm0[0] = a). */
        vbroadcastsd    %xmm0, %ymm0

        /* i (element offset) in rax, zero extended */
        xorl    %eax, %eax

        /* ---------- main loop: 8 elements (2 x ymm) per iteration ---------- */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* number of 8-element blocks */
        jz      .Lrest
        .p2align 5
.Lblk8:
        vmovupd   0(%rsi,%rax,8), %ymm1  /* x[i..i+3]   */
        vmovupd  32(%rsi,%rax,8), %ymm2  /* x[i+4..i+7] */
        vmovupd   0(%rdx,%rax,8), %ymm3  /* y[i..i+3]   */
        vmovupd  32(%rdx,%rax,8), %ymm4  /* y[i+4..i+7] */

        vmulpd  %ymm0, %ymm1, %ymm1     /* a * x        */
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm1, %ymm1     /* a*x + y      */
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd %ymm1,  0(%rdx,%rax,8)
        vmovupd %ymm2, 32(%rdx,%rax,8)

        addq    $8, %rax
        decq    %rcx
        jnz     .Lblk8

        /* ---------- remainder: 0 <= n-i < 8 ---------- */
.Lrest:
        movq    %rdi, %rcx
        subq    %rax, %rcx              /* rcx = n - i   */
        cmpq    $4, %rcx
        jb      .Lsclr

        /* one 4-element vector step */
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)

        addq    $4, %rax
        subq    $4, %rcx

        /* ---------- scalar epilogue: 0 <= n-i <= 3 ---------- */
.Lsclr:
        testq   %rcx, %rcx
        jz      .Ldone
        .p2align 5
.Lloop1:
        vmulsd  (%rsi,%rax,8), %xmm0, %xmm1   /* xmm1 = a * x[i]   */
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1   /* xmm1 = a*x[i]+y[i] */
        vmovsd  %xmm1, (%rdx,%rax,8)
        addq    $1, %rax
        decq    %rcx
        jnz     .Lloop1

.Ldone:
        vzeroupper                    /* avoid AVX/SSE transition penalty for caller */
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
