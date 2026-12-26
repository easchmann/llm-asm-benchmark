/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 * an AVX (256-bit, 4 doubles/vector) vector loop is followed by a scalar
 * loop that mops up the remaining n % 4 elements.
 */

    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0          /* ymm0 = a | a | a | a           */

    movq    %rdi, %rax
    andq    $-4, %rax                  /* rax = n & ~3: end of vector part */
    xorl    %ecx, %ecx                 /* i = 0                            */

.Lvector:
    cmpq    %rax, %rcx
    jge     .Lscalar
    vmovupd (%rsi,%rcx,8), %ymm1       /* ymm1 = x[i .. i+3]  (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1        /* ymm1 = a * x[i .. i+3]          */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1/* ymm1 += y[i .. i+3]             */
    vmovupd %ymm1, (%rdx,%rcx,8)       /* y[i .. i+3] = ymm1              */
    addq    $4, %rcx
    jmp     .Lvector

.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1       /* xmm1 = x[i]         (xmm0 still = a) */
    vmulsd  %xmm0, %xmm1, %xmm1        /* xmm1 = a * x[i]                     */
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1/* xmm1 += y[i]                        */
    vmovsd  %xmm1, (%rdx,%rcx,8)       /* y[i] = xmm1                         */
    addq    $1, %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
