/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = a * x[i] + y[i]     for i in [0, n)
 *
 * System V AMD64 (Linux) arguments:
 *   n -> %rdi        a -> %xmm0 (double)        x -> %rsi        y -> %rdx
 *
 * All xmm/ymm and argument registers are caller-saved under SysV, so nothing
 * needs to be saved/restored.  Only SSE2/AVX/AVX2 instructions are used
 * (no AVX-512, no FMA).  x and y are assumed not to overlap.
 */
        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* %ymm0 = {a, a, a, a}: broadcast the scalar (AVX2). */
        vbroadcastsd    %xmm0, %ymm0

        /* ---------- main loop: 8 doubles per iteration ---------- */
        cmpq    $8, %rdi
        jb      .Ltail8

        .p2align 4
.Lloop8:
        vmovupd (%rsi),  %ymm1          /* x[0..3]                            */
        vmovupd 32(%rsi), %ymm2         /* x[4..7]                            */
        vmulpd  %ymm0, %ymm1, %ymm1     /* a * x                              */
        vmulpd  %ymm0, %ymm2, %ymm2     /* a * x                              */
        vaddpd  (%rdx), %ymm1, %ymm1    /* a*x + y                            */
        vaddpd  32(%rdx), %ymm2, %ymm2  /* a*x + y                            */
        vmovupd %ymm1, (%rdx)           /* store back to y                    */
        vmovupd %ymm2, 32(%rdx)
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

        /* ---------- remaining >= 4: 4 doubles per iteration ---------- */
.Ltail8:
        cmpq    $4, %rdi
        jb      .Ltail1

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdx), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4

        /* ---------- scalar tail: 0..3 remaining elements ---------- */
.Ltail1:
        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm1           /* x[i]                               */
        vmulsd  %xmm0, %xmm1, %xmm1     /* x[i] * a                           */
        vaddsd  (%rdx), %xmm1, %xmm1    /* a*x[i] + y[i]                      */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
