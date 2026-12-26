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

    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # rbx = n
    mov %rsi, %r12          # r12 = A
    mov %rdx, %r13          # r13 = B
    mov %rcx, %r14          # r14 = tmp
    mov %r8, %r15           # r15 = x
    mov %r9, %rbp           # rbp = y

    # %xmm0 = alpha (keep throughout)
    # %xmm1 = beta  (keep throughout)

    xor %rax, %rax          # rax = i = 0

.Lrow_loop:
    # i = rax
    # Compute offsets: i * n * 8
    mov %rbx, %rcx
    imul %rax, %rcx         # rcx = i * n
    shl $3, %rcx            # rcx = i * n * 8

    lea (%r12, %rcx), %rdx  # rdx = A_row pointer
    lea (%r13, %rcx), %rsi  # rsi = B_row pointer
    lea (%r14, %rcx), %rdi  # rdi = tmp + i*8
    lea (%rbp, %rcx), %r8   # r8 = y + i*8

    # Initialize sums to zero
    xorpd %xmm4, %xmm4      # sum_a = 0
    xorpd %xmm5, %xmm5      # sum_b = 0

    # Inner loop over j = 0 to n-1
    xor %r9, %r9            # r9 = j = 0

.Linner_loop:
    # A[i*n + j] = *(rdx + r9*8)
    # x[j] = *(r15 + r9*8)
    # B[i*n + j] = *(rsi + r9*8)

    movsd (%rdx, %r9, 8), %xmm6   # xmm6 = A[i*n+j]
    movsd (%r15, %r9, 8), %xmm7   # xmm7 = x[j]
    mulsd %xmm7, %xmm6            # xmm6 = A[i*n+j] * x[j]
    addsd %xmm6, %xmm4            # sum_a += ...

    movsd (%rsi, %r9, 8), %xmm6   # xmm6 = B[i*n+j]
    movsd (%r15, %r9, 8), %xmm7   # xmm7 = x[j]
    mulsd %xmm7, %xmm6            # xmm6 = B[i*n+j] * x[j]
    addsd %xmm6, %xmm5            # sum_b += ...

    inc %r9
    cmp %rbx, %r9
    jne .Linner_loop

    # tmp[i] = sum_a
    movsd %xmm4, (%rdi)

    # y[i] = alpha * sum_a + beta * sum_b
    movsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6            # xmm6 = alpha * sum_a
    mulsd %xmm1, %xmm5            # xmm5 = beta * sum_b
    addsd %xmm5, %xmm6            # xmm6 = alpha*sum_a + beta*sum_b
    movsd %xmm6, (%r8)            # y[i] = xmm6

    # Next row
    inc %rax
    cmp %rbx, %rax
    jne .Lrow_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size gesummv, .-gesummv
