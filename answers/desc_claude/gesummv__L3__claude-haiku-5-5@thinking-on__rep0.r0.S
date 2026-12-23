/* gesummv: y = alpha*A*x + beta*B*x
 *
 * System V AMD64 arguments:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A (n x n, row-major)
 *   rdx = B (n x n, row-major)
 *   rcx = tmp (n doubles, scratch)
 *   r8  = x (n doubles)
 *   r9  = y (n doubles, output)
 *
 * For each row i, one pass over j accumulates
 *   s1 = sum_j A[i][j] * x[j]
 *   s2 = sum_j B[i][j] * x[j]
 * then tmp[i] = s1 and y[i] = alpha*s1 + beta*s2.
 *
 * Uses only SSE2 scalar double instructions and clobbers only
 * caller-saved registers (rax, r10, xmm2..xmm6).
 */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    testq   %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    xorq    %r10, %r10              # i = 0

.Lrow:
    xorpd   %xmm2, %xmm2            # s1 = 0
    xorpd   %xmm3, %xmm3            # s2 = 0
    xorq    %rax, %rax              # j = 0

.Lcol:
    movsd   (%r8,%rax,8), %xmm4     # xmm4 = x[j]

    movsd   (%rsi,%rax,8), %xmm5    # xmm5 = A[i][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # s1 += A[i][j] * x[j]

    movsd   (%rdx,%rax,8), %xmm6    # xmm6 = B[i][j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3            # s2 += B[i][j] * x[j]

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcol

    movsd   %xmm2, (%rcx,%r10,8)    # tmp[i] = s1

    mulsd   %xmm0, %xmm2            # s1 *= alpha
    mulsd   %xmm1, %xmm3            # s2 *= beta
    addsd   %xmm3, %xmm2            # s1 + s2
    movsd   %xmm2, (%r9,%r10,8)     # y[i] = alpha*s1 + beta*s2

    leaq    (%rsi,%rdi,8), %rsi     # A += n (next row)
    leaq    (%rdx,%rdi,8), %rdx     # B += n (next row)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Ldone:
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
