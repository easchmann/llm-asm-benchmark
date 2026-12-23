    .text
    .globl gemver
    .type gemver, @function
    .align 16

gemver:
    # Save callee-saved registers and arguments we need
    pushq %rbp
    pushq %rbx
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12

    # Save alpha (xmm0) and beta (xmm1)
    # Stack layout after 6 pushes (48 bytes):
    # rsp+0:  r12
    # rsp+8:  r13
    # rsp+16: r14
    # rsp+24: r15
    # rsp+32: rbx
    # rsp+40: rbp
    movaps %xmm0, 48(%rsp)   # alpha
    movaps %xmm1, 64(%rsp)   # beta

    # Register assignments (using argument registers directly):
    # rdi = n
    # rcx = A
    # r8  = u1
    # r9  = v1
    # r10 = u2
    # r11 = v2
    # r12 = w
    # r13 = x
    # r14 = y
    # r15 = z
    # Scratch: rax, rdx, rsi, rbp, rbx

    # =========================================================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # For each i in 0..n-1:
    #   For each j in 0..n-1:
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep1_outer:
    # Compute base pointer for row i: A + i*n
    movq %rdi, %rdx
    imulq %rax, %rdx             # rdx = n * i
    leaq (%rcx,%rdx,8), %rdx    # rdx = &A[i*n]

    # Load u1[i] and u2[i]
    movsd (%r8,%rax,8), %xmm0   # u1[i]
    movsd (%r10,%rax,8), %xmm1  # u2[i]

    xorq %rsi, %rsi              # j = 0

.Lstep1_inner:
    # Load v1[j] and v2[j]
    movsd (%r9,%rsi,8), %xmm2   # v1[j]
    movsd (%r11,%rsi,8), %xmm3  # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm0, %xmm2           # xmm2 = u1[i]*v1[j]
    mulsd %xmm1, %xmm3           # xmm3 = u2[i]*v2[j]
    addsd %xmm3, %xmm2           # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n + j] += xmm2
    movsd (%rdx,%rsi,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%rdx,%rsi,8)

    incq %rsi
    cmpq %rdi, %rsi
    jne .Lstep1_inner

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep1_outer

    # =========================================================================
    # Step 2: x = x + beta * A^T * y + z
    # For each i in 0..n-1:
    #   s = 0
    #   For each k in 0..n-1:
    #     s += A[k*n + i] * y[k]
    #   x[i] += beta * s + z[i]
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep2_outer:
    # Load z[i]
    movsd (%r15,%rax,8), %xmm0   # z[i]

    # Compute s = sum_k A[k*n + i] * y[k]
    xorpd %xmm1, %xmm1           # s = 0
    xorq %rdx, %rdx              # k = 0

.Lstep2_inner:
    # Compute address of A[k*n + i]
    movq %rdi, %rsi
    imulq %rdx, %rsi             # rsi = n * k
    addq %rax, %rsi              # rsi = n*k + i
    leaq (%rcx,%rsi,8), %rsi    # rsi = &A[k*n + i]

    # Load A[k*n + i] and y[k]
    movsd (%rsi), %xmm2          # A[k*n + i]
    movsd (%r14,%rdx,8), %xmm3   # y[k]

    # s += A[k*n + i] * y[k]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rdx
    cmpq %rdi, %rdx
    jne .Lstep2_inner

    # x[i] += beta * s + z[i]
    movaps 64(%rsp), %xmm3       # beta
    mulsd %xmm1, %xmm3           # beta * s
    addsd %xmm0, %xmm3           # + z[i]

    movsd (%r13,%rax,8), %xmm0   # x[i]
    addsd %xmm3, %xmm0
    movsd %xmm0, (%r13,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep2_outer

    # =========================================================================
    # Step 3: w = w + alpha * A * x
    # For each i in 0..n-1:
    #   s = 0
    #   For each j in 0..n-1:
    #     s += A[i*n + j] * x[j]
    #   w[i] += alpha * s
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep3_outer:
    # Compute base pointer for row i: A + i*n
    movq %rdi, %rdx
    imulq %rax, %rdx             # rdx = n * i
    leaq (%rcx,%rdx,8), %rdx    # rdx = &A[i*n]

    # Compute s = sum_j A[i*n + j] * x[j]
    xorpd %xmm0, %xmm0           # s = 0
    xorq %rsi, %rsi              # j = 0

.Lstep3_inner:
    # Load A[i*n + j] and x[j]
    movsd (%rdx,%rsi,8), %xmm1   # A[i*n + j]
    movsd (%r13,%rsi,8), %xmm2   # x[j]

    # s += A[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rsi
    cmpq %rdi, %rsi
    jne .Lstep3_inner

    # w[i] += alpha * s
    movaps 48(%rsp), %xmm1       # alpha
    mulsd %xmm0, %xmm1           # alpha * s

    movsd (%r12,%rax,8), %xmm0   # w[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep3_outer

    # =========================================================================
    # Epilogue: restore registers and return
    # =========================================================================

    # Restore xmm0 (alpha) and xmm1 (beta) - not strictly necessary but good practice
    # Actually, we don't need to restore them since they're caller-saved,
    # but let's clean up the stack properly.

    # Restore callee-saved registers
    addq $48, %rsp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbx
    popq %rbp

    ret

    .size gemver, .-gemver
