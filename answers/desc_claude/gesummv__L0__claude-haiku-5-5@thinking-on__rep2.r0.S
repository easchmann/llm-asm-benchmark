/* gesummv: y = alpha*A*x + beta*B*x, with tmp = A*x.
 * Each row's sums accumulate in the same j order as the C reference,
 * so results match bit-for-bit (no FMA, no reassociation).
 * SSE2 scalar code; uses only callee-saved registers that it pushes. */

    .text
    .globl gesummv
    .type  gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * rdi = n
 * xmm0 = alpha
 * xmm1 = beta
 * rsi = A
 * rdx = B
 * rcx = tmp
 * r8  = x
 * r9  = y
 *
 * Register use inside the loops:
 *   r12 = n
 *   r13 = pointer to current row of A (A + i*n)
 *   r14 = pointer to current row of B (B + i*n)
 *   rbx = i
 *   rbp = j
 *   xmm2 = tmp accumulator, xmm3 = y accumulator
 */
gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r12              # n
    mov     %rsi, %r13              # A row pointer, i = 0
    mov     %rdx, %r14              # B row pointer, i = 0
    xor     %ebx, %ebx              # i = 0

    test    %r12, %r12
    jle     .Ldone                  # n <= 0: nothing to do

.Lrow:
    xorpd   %xmm2, %xmm2            # tmp_acc = 0.0
    xorpd   %xmm3, %xmm3            # y_acc   = 0.0
    xor     %ebp, %ebp              # j = 0

.Lcol:
    movsd   (%r8,%rbp,8), %xmm4     # x[j]

    movsd   (%r13,%rbp,8), %xmm5    # A[i*n + j]
    mulsd   %xmm4, %xmm5            # A*x
    addsd   %xmm5, %xmm2            # tmp_acc += A*x

    movsd   (%r14,%rbp,8), %xmm6    # B[i*n + j]
    mulsd   %xmm4, %xmm6            # B*x
    addsd   %xmm6, %xmm3            # y_acc += B*x

    inc     %rbp
    cmp     %r12, %rbp
    jb      .Lcol

    movsd   %xmm2, (%rcx,%rbx,8)   # tmp[i] = tmp_acc
    mulsd   %xmm0, %xmm2            # alpha * tmp[i]
    mulsd   %xmm1, %xmm3            # beta  * y_acc
    addsd   %xmm3, %xmm2            # alpha*tmp + beta*y
    movsd   %xmm2, (%r9,%rbx,8)    # y[i] = result

    lea     (,%r12,8), %rax         # row stride in bytes = n*8
    add     %rax, %r13
    add     %rax, %r14

    inc     %rbx
    cmp     %r12, %rbx
    jb      .Lrow

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
