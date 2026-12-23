/* double dot(long n, const double *x, const double *y)
 *
 * Arguments (System V AMD64):
 *   %rdi = n   (long, n >= 1)
 *   %rsi = x   (const double *)
 *   %rdx = y   (const double *)
 * Return: %xmm0 = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * Uses SSE2 scalar double-precision instructions only. The loop is unrolled
 * by 4 with four independent accumulators to hide addsd latency. The
 * accumulators are combined at the end.
 */

    .text
    .globl dot
    .type  dot, @function

dot:
    xorpd   %xmm0, %xmm0           # acc0 = 0.0
    xorpd   %xmm1, %xmm1           # acc1 = 0.0
    xorpd   %xmm2, %xmm2           # acc2 = 0.0
    xorpd   %xmm3, %xmm3           # acc3 = 0.0

    xorq    %rax, %rax             # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx              # rcx = n rounded down to a multiple of 4

.Lloop4:
    cmpq    %rcx, %rax
    jge     .Ltail

    movsd   (%rsi,%rax,8), %xmm4
    mulsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%rsi,%rax,8), %xmm5
    mulsd   8(%rdx,%rax,8), %xmm5
    addsd   %xmm5, %xmm1

    movsd   16(%rsi,%rax,8), %xmm6
    mulsd   16(%rdx,%rax,8), %xmm6
    addsd   %xmm6, %xmm2

    movsd   24(%rsi,%rax,8), %xmm7
    mulsd   24(%rdx,%rax,8), %xmm7
    addsd   %xmm7, %xmm3

    addq    $4, %rax
    jmp     .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm4
    mulsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm0

    addq    $1, %rax
    jmp     .Ltail

.Ldone:
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
