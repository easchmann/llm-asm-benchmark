/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   xmm0 = a
 *
 * y[i] = y[i] + a * x[i] for i = 0..n-1
 */

    .globl axpy
    .text
    .p2align 4
axpy:
    movq    %rdi, %rax              /* rax = n */
    andq    $-4, %rax               /* rax = n & -4 (multiple of 4, end of vector part) */
    testq   %rax, %rax
    jz      Lscalar_start           /* if no vector part, skip to scalar */

    movq    %rsi, %rcx              /* rcx = pointer to x (current x position) */
    movq    %rdx, %r8               /* r8 = pointer to y (current y position) */

    /* Broadcast a (in xmm0) to all four lanes of ymm0 */
    /* Use vmovddup to broadcast the low 64 bits to all lanes */
    vmovddup %xmm0, %ymm0           /* ymm0 = [a, a, a, a] */

Lvec_loop:
    vmulpd   %ymm0, (%rcx), %ymm1   /* ymm1 = a * x[i..i+3] */
    vaddpd   (%r8), %ymm1, %ymm1    /* ymm1 = ymm1 + y[i..i+3] */
    vmovupd  %ymm1, (%r8)           /* store back to y[i..i+3] */
    addq     $32, %rcx              /* advance x by 4 doubles (32 bytes) */
    addq     $32, %r8               /* advance y by 4 doubles (32 bytes) */
    subq     $4, %rax               /* decrement count by 4 */
    cmpq     $4, %rax
    jae      Lvec_loop

Lscalar_start:
    /* Now handle the remaining n % 4 elements */
    movq    %rdi, %rax
    andq    $3, %rax                 /* rax = n % 4 */
    testq   %rax, %rax
    jz      Ldone

Lscalar_loop:
    /* Use scalar versions with xmm registers */
    vmulsd   (%rcx), %xmm0, %xmm1   /* xmm1 = a * x[i] */
    vaddsd   (%r8), %xmm1, %xmm1    /* xmm1 = xmm1 + y[i] */
    vmovsd   %xmm1, (%r8)           /* store back to y[i] */
    addq     $8, %rcx
    addq     $8, %r8
    decq     %rax
    jnz      Lscalar_loop

Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",%progbits
