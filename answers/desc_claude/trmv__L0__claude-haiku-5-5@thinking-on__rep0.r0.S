/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = tril(L) * x for an n x n row-major matrix L.
 * Only elements with j <= i are read. Each y[i] is accumulated in
 * the same order as the reference loop, so the rounding matches it.
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y.
 * Uses only caller-saved registers (rax, r8, r9, r10, xmm0, xmm1).
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    xorl    %r8d, %r8d              # r8  = i
    movq    %rdi, %r9
    shlq    $3, %r9                 # r9  = row stride in bytes (n * 8)
    movq    %rsi, %r10              # r10 = pointer to row i of L

.Louter:
    xorpd   %xmm0, %xmm0            # acc = 0.0
    xorl    %eax, %eax              # rax = j = 0

.Linner:
    movsd   (%r10,%rax,8), %xmm1    # L[i*n + j]
    mulsd   (%rdx,%rax,8), %xmm1    # * x[j]
    addsd   %xmm1, %xmm0            # acc += product
    cmpq    %r8, %rax               # j == i ?  (last term of the row)
    je      .Lstore
    incq    %rax
    jmp     .Linner

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)     # y[i] = acc
    addq    %r9, %r10               # advance row pointer to row i+1
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

.Ldone:
    ret

    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
