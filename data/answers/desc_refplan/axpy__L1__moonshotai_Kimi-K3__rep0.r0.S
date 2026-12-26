/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V calling convention:
 *   rdi  = n
 *   rsi  = x
 *   rdx  = y
 *   xmm0 = a
 *
 * Computes y[i] <- a * x[i] + y[i] for i in [0, n).
 * Only caller-saved registers are used; the stack is not touched.
 */
    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = {a, a, a, a}; xmm0 still holds a */
    xorl %ecx, %ecx                 /* rcx = i = 0 */
    movq %rdi, %rax
    andq $-4, %rax                  /* rax = n rounded down to a multiple of 4 */

    /* Vector loop: process 4 doubles per iteration (unaligned AVX). */
.Lvec_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop               /* while (i < n & -4) */
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] */
    vmulpd %ymm0, %ymm1, %ymm1      /* a * x[i..i+3] */
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1  /* + y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)    /* store y[i..i+3] */
    addq $4, %rcx
    jmp .Lvec_loop

    /* Scalar loop: handle the remaining n & 3 elements (VEX scalar forms). */
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone                      /* while (i < n) */
    vmovsd (%rsi,%rcx,8), %xmm1     /* load x[i] */
    vmulsd %xmm0, %xmm1, %xmm1      /* a * x[i] */
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1  /* + y[i] */
    vmovsd %xmm1, (%rdx,%rcx,8)     /* store y[i] */
    addq $1, %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper                      /* clear upper YMM state before returning */
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
