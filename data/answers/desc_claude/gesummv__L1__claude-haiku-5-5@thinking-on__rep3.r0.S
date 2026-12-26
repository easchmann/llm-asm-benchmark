/* gesummv.S
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Scalar SSE2 implementation. Each row's dot products are accumulated
 * left to right over j, so the rounding order matches a straightforward
 * reference loop. Uses only caller-saved registers, so nothing is pushed.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    test    %rdi, %rdi              # if n <= 0, nothing to do
    jle     .Ldone

    xor     %r10, %r10              # i = 0 (row index)

.Louter:
    # rsi points to A[i][0], rdx points to B[i][0] (advanced at end of row)
    xorpd   %xmm2, %xmm2            # sumA = 0
    xorpd   %xmm3, %xmm3            # sumB = 0
    xor     %r11, %r11              # j = 0

.Linner:
    movsd   (%r8,%r11,8), %xmm4     # xj = x[j]

    movsd   (%rsi,%r11,8), %xmm5    # A[i][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # sumA += A[i][j] * x[j]

    movsd   (%rdx,%r11,8), %xmm5    # B[i][j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3            # sumB += B[i][j] * x[j]

    inc     %r11
    cmp     %rdi, %r11
    jl      .Linner

    movsd   %xmm2, (%rcx,%r10,8)    # tmp[i] = sumA

    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta  * y[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*y[i]

    lea     (%rsi,%rdi,8), %rsi     # A += n (next row)
    lea     (%rdx,%rdi,8), %rdx     # B += n (next row)

    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter

.Ldone:
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
