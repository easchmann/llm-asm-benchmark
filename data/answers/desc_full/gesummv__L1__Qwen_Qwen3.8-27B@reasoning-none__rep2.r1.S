    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # System V AMD64 ABI:
    #   %rdi = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi = A
    #   %rdx = B
    #   %rcx = tmp
    #   %r8 = x
    #   %r9 = y

    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx

    mov %rdi, %rbx          # rbx = n
    mov %rsi, %r12          # r12 = A
    mov %rdx, %r13          # r13 = B
    mov %rcx, %r14          # r14 = tmp
    mov %r8, %r15           # r15 = x
    mov %r9, %rbp           # rbp = y

    # We'll use:
    # %xmm0 = alpha (keep throughout)
    # %xmm1 = beta  (keep throughout)
    # For scalar computation, we use xmm4, xmm5, xmm6, xmm7 as temps.

    xor %rax, %rax        # rax = i = 0

.Lrow_loop:
    # i = rax
    # Compute A_row = A + i * n * 8
    # Compute B_row = B + i * n * 8
    # Compute tmp_i = tmp + i * 8
    # Compute y_i = y + i * 8

    mov %rbx, %rcx
    imul %rax, %rcx       # rcx = i * n
    mov %rcx, %rdx
    shl $3, %rdx          # rdx = i * n * 8
    lea (%r12, %rdx), %rcx   # rcx = A_row
    lea (%r13, %rdx), %rdx   # rdx = B_row
    lea (%r14, %rdx), %rsi   # rsi = tmp + i*8
    lea (%rbp, %rdx), %rdi   # rdi = y + i*8

    # Initialize sums to zero
    xorpd %xmm4, %xmm4     # sum_a = 0
    xorpd %xmm5, %xmm5     # sum_b = 0

    # Inner loop over j = 0 to n-1
    mov %rbx, %r8         # r8 = n (inner loop bound)
    xor %r9, %r9          # r9 = j = 0

.Linner_loop:
    # Load A[i*n + j] and x[j], multiply, accumulate into sum_a
    movsd (%rcx, %r9, 8), %xmm6    # xmm6 = A[i*n+j]
    movsd (%r15, %r9, 8), %xmm7    # xmm7 = x[j]
    mulsd %xmm7, %xmm6             # xmm6 = A[i*n+j] * x[j]
    addsd %xmm6, %xmm4             # sum_a += A[i*n+j]*x[j]

    # Load B[i*n + j] and x[j], multiply, accumulate into sum_b
    movsd (%rdx, %r9, 8), %xmm6    # xmm6 = B[i*n+j]
    movsd (%r15, %r9, 8), %xmm7    # xmm7 = x[j]
    mulsd %xmm7, %xmm6             # xmm6 = B[i*n+j] * x[j]
    addsd %xmm6, %xmm5             # sum_b += B[i*n+j]*x[j]

    inc %r9
    cmp %r8, %r9
    jne .Linner_loop

    # Now: sum_a in xmm4, sum_b in xmm5
    # tmp[i] = sum_a
    movsd %xmm4, (%rsi)

    # y[i] = alpha * sum_a + beta * sum_b
    movsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6             # xmm6 = alpha * sum_a
    mulsd %xmm1, %xmm5             # xmm5 = beta * sum_b
    addsd %xmm5, %xmm6             # xmm6 = alpha*sum_a + beta*sum_b
    movsd %xmm6, (%rdi)            # y[i] = xmm6

    # Next row
    inc %rax
    cmp %rbx, %rax
    jne .Lrow_loop

    # Restore stack
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size gesummv, .-gesummv
