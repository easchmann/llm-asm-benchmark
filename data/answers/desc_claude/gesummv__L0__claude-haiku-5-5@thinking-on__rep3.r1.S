/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 arguments:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Callee-saved registers r12-r14 are preserved.
 * The summation order and multiply/add sequence match the C reference
 * (no FMA, no reassociation).
 */

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r10              # r10 = n
    xorq    %r11, %r11              # r11 = i

.Louter:
    xorpd   %xmm2, %xmm2            # xmm2 = tmp accumulator
    xorpd   %xmm3, %xmm3            # xmm3 = y accumulator

    movq    %r11, %rax
    imulq   %r10, %rax              # rax = i * n
    leaq    (%rsi,%rax,8), %r12     # r12 = &A[i*n]
    leaq    (%rdx,%rax,8), %r13     # r13 = &B[i*n]

    xorq    %r14, %r14              # r14 = j

.Linner:
    movsd   (%r8,%r14,8), %xmm4     # xmm4 = x[j]

    movsd   (%r12,%r14,8), %xmm5    # A[i*n + j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # tmp_acc += A[i][j] * x[j]

    movsd   (%r13,%r14,8), %xmm6    # B[i*n + j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3            # y_acc += B[i][j] * x[j]

    incq    %r14
    cmpq    %r10, %r14
    jl      .Linner

    movsd   %xmm2, (%rcx,%r11,8)   # tmp[i] = tmp_acc

    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta  * y_acc
    addsd   %xmm3, %xmm2            # alpha*tmp[i] + beta*y_acc
    movsd   %xmm2, (%r9,%r11,8)    # y[i] = result

    incq    %r11
    cmpq    %r10, %r11
    jl      .Louter

    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
