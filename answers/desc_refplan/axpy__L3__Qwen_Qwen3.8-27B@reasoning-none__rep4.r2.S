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
    movq    %rsi, %rsi              /* rsi = pointer to y (current y position) - wait, this is wrong */
    /* Actually, rdx = y, rsi = x. Let me fix: */
    movq    %rdx, %rsi              /* rsi = pointer to y (current y position) */
    /* Wait, I need rcx = x pointer. Let me re-plan registers:
       - Use r8 for x pointer, r9 for y pointer, or keep using rcx and rsi
       - Actually, let me use rcx for x, and another register for y
    */
    /* Let me restart the register usage:
       - rdi = n (saved in rax for vector count)
       - rsi = x pointer
       - rdx = y pointer
       - rcx = current index or pointer
    */
    /* Let me use a different approach with pointers */
    
    movq    %rsi, %rcx              /* rcx = x pointer */
    movq    %rdx, %r8               /* r8 = y pointer */
    
    vmovddup %xmm0, %ymm0           /* ymm0 = [a, a, a, a] broadcast */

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
    vmulsd   %ymm0, (%rcx), %ymm1   /* ymm1 = a * x[i] */
    vaddsd   (%r8), %ymm1, %ymm1    /* ymm1 = ymm1 + y[i] */
    vmovsd   %ymm1, (%r8)           /* store back to y[i] */
    addq     $8, %rcx
    addq     $8, %r8
    decq     %rax
    jnz      Lscalar_loop

Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",%progbits
