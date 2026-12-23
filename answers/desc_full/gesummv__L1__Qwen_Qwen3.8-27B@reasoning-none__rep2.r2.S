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
    # Use xmm4, xmm5 for sums, xmm6, xmm7 for temps

    xor %rax, %rax          # rax = i = 0

.Lrow_loop:
    # i = rax
    # Compute offsets: i * n * 8
    mov %rbx, %rcx
    imul %rax, %rcx         # rcx = i * n
    shl $3, %rcx            # rcx = i * n * 8

    lea (%r12, %rcx), %rdx  # rdx = A_row pointer
    lea (%r13, %rcx), %r12  # r12 = B_row pointer (clobber r12, reload if needed - but we don't use r12 again in inner loop)
    lea (%r14, %rcx), %rsi  # rsi = tmp[i] pointer
    lea (%rbp, %rcx), %rdi  # rdi = y[i] pointer

    # Initialize sums to zero
    xorpd %xmm4, %xmm4      # sum_a = 0
    xorpd %xmm5, %xmm5      # sum_b = 0

    # Inner loop over j = 0 to n-1
    mov %rbx, %rcx          # rcx = j = 0, counter for inner loop
    xor %r12, %r12          # r12 = 0, index for j (we need to re-save B pointer)

    # Re-save B base pointer since we overwrote r12
    # Wait, I overwrote r12 with B_row. Let me restructure.

.Lrow_loop_fixed:
    xor %rax, %rax          # rax = i = 0

.Lrow_loop:
    # i = rax
    mov %rbx, %rcx
    imul %rax, %rcx         # rcx = i * n
    shl $3, %rcx            # rcx = i * n * 8

    lea (%r13, %rcx), %r12  # r12 = B_row pointer (r13 is B base)
    # A_row = rsi_base + rcx, but rsi will be used. Let's use different regs.
    # Actually let me restart with cleaner register allocation.

    # Let me redo this properly.

    # I'll just restart the function body.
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

    # %xmm0 = alpha
    # %xmm1 = beta
    # %rax = i
    # %rcx = inner loop counter j
    # %rdi, %rsi, %rdx, %r8, %r9 = temp for pointers

    xor %rax, %rax          # rax = i = 0

.Lrow_loop:
    # Compute offset = i * n * 8
    mov %rbx, %rcx
    imul %rax, %rcx         # rcx = i * n
    shl $3, %rcx            # rcx = i * n * 8

    lea (%r12, %rcx), %rdx  # rdx = A_row
    lea (%r13, %rcx), %rsi  # rsi = B_row
    lea (%r14, %rcx), %rdi  # rdi = tmp + i*8
    lea (%rbp, %rcx), %r8   # r8 = y + i*8

    # Initialize sums
    xorpd %xmm4, %xmm4      # sum_a
    xorpd %xmm5, %xmm5      # sum_b

    # Inner loop: j from 0 to n-1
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
