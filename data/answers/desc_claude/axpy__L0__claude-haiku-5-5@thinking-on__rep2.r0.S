/* void axpy(long n, double a, const double *x, double *y)
 *
 * for (long i = 0; i < n; i++)
 *     y[i] = a * x[i] + y[i];
 *
 * Arguments (System V AMD64):
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * Uses SSE2 only. The multiply and add are separate roundings,
 * matching the C expression a * x[i] + y[i] without FMA contraction.
 */

    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    unpcklpd %xmm0, %xmm0          /* broadcast a into both lanes of xmm0 */

    xorl    %ecx, %ecx             /* i = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n rounded down to multiple of 4 */

    /* Main loop: 4 doubles per iteration (two 128-bit vectors) */
.Lvec4:
    cmpq    %rax, %rcx
    jae     .Ltail
    movupd  (%rsi,%rcx,8), %xmm1
    movupd  16(%rsi,%rcx,8), %xmm2
    mulpd   %xmm0, %xmm1           /* xmm1 = a * x[i..i+1] */
    mulpd   %xmm0, %xmm2           /* xmm2 = a * x[i+2..i+3] */
    movupd  (%rdx,%rcx,8), %xmm3
    movupd  16(%rdx,%rcx,8), %xmm4
    addpd   %xmm3, %xmm1           /* + y[i..i+1] */
    addpd   %xmm4, %xmm2           /* + y[i+2..i+3] */
    movupd  %xmm1, (%rdx,%rcx,8)
    movupd  %xmm2, 16(%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec4

    /* Remainder: 0 to 3 elements, one at a time */
.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1           /* a * x[i] */
    addsd   (%rdx,%rcx,8), %xmm1   /* + y[i] */
    movsd   %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    ret

    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
