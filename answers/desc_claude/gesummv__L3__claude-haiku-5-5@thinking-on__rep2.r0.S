/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V register assignment on entry:
 *   rdi = n        xmm0 = alpha    xmm1 = beta
 *   rsi = A        rdx = B         rcx = tmp
 *   r8  = x        r9  = y
 *
 * Only caller-saved registers are used, so nothing needs to be preserved.
 * Each row is reduced in the order j = 0..n-1, which matches the usual
 * reference loop ordering.
 */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Lret

    xorl    %r10d, %r10d            # r10 = i
    leaq    (,%rdi,8), %r11         # r11 = row stride in bytes (n*8)

.Louter:
    pxor    %xmm2, %xmm2            # xmm2 = tmp accumulator (A row . x)
    pxor    %xmm3, %xmm3            # xmm3 = y accumulator   (B row . x)
    xorl    %eax, %eax              # rax = j

.Linner:
    cmpq    %rdi, %rax
    jge     .Ldone_row

    movsd   (%r8,%rax,8), %xmm6     # x[j]
    movsd   (%rsi,%rax,8), %xmm4    # A[i][j]
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%rdx,%rax,8), %xmm5    # B[i][j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3

    incq    %rax
    jmp     .Linner

.Ldone_row:
    movsd   %xmm2, (%rcx,%r10,8)    # tmp[i] = A[i,:] . x
    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta  * (B[i,:] . x)
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*yb[i]

    addq    %r11, %rsi              # advance to next row of A
    addq    %r11, %rdx              # advance to next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

.Lret:
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
