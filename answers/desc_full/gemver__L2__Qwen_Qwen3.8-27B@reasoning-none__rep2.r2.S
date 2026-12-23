    .text
    .globl gemver
    .type gemver, @function
    .align 16

gemver:
    # Push callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    # Save alpha and beta
    # After 9 pushes, rsp is 72 bytes lower
    # rsp+0: r8
    # rsp+8: r9
    # rsp+16: r10
    # rsp+24: r11
    # rsp+32: r12
    # rsp+40: r13
    # rsp+48: r14
    # rsp+56: r15
    # rsp+64: rbx
    # rsp+72: rbp
    movsd %xmm0, -80(%rsp)    # alpha
    movsd %xmm1, -88(%rsp)    # beta

    # Register assignments:
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # Scratch: r14, r15, rax, rbx

    # =========================================================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep1_outer:
    # Compute base pointer for row i: A + i*n
    movq %rdi, %r14
    imulq %rax, %r14             # r14 = n * i
    leaq (%rsi,%r14,8), %r14    # r14 = &A[i*n]

    # Load u1[i] and u2[i]
    movsd (%rdx,%rax,8), %xmm0   # u1[i]
    movsd (%r8,%rax,8), %xmm1    # u2[i]

    xorq %rbx, %rbx              # j = 0

.Lstep1_inner:
    # Load v1[j] and v2[j]
    movsd (%rcx,%rbx,8), %xmm2   # v1[j]
    movsd (%r9,%rbx,8), %xmm3    # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm0, %xmm2           # xmm2 = u1[i]*v1[j]
    mulsd %xmm1, %xmm3           # xmm3 = u2[i]*v2[j]
    addsd %xmm3, %xmm2           # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n + j] += xmm2
    movsd (%r14,%rbx,8), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r14,%rbx,8)

    incq %rbx
    cmpq %rdi, %rbx
    jne .Lstep1_inner

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep1_outer

    # =========================================================================
    # Step 2: x = x + beta * A^T * y + z
    # For each i in 0..n-1:
    #   s = sum_k A[k*n + i] * y[k]
    #   x[i] += beta * s + z[i]
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep2_outer:
    # Load z[i]
    movsd (%r13,%rax,8), %xmm0   # z[i]

    # Compute s = sum_k A[k*n + i] * y[k]
    xorpd %xmm1, %xmm1           # s = 0
    xorq %rbx, %rbx              # k = 0

.Lstep2_inner:
    # Compute address of A[k*n + i]
    movq %rdi, %r14
    imulq %rbx, %r14             # r14 = n * k
    addq %rax, %r14              # r14 = n*k + i
    leaq (%rsi,%r14,8), %r14    # r14 = &A[k*n + i]

    # Load A[k*n + i] and y[k]
    movsd (%r14), %xmm2          # A[k*n + i]
    movsd (%r12,%rbx,8), %xmm3   # y[k]

    # s += A[k*n + i] * y[k]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rbx
    cmpq %rdi, %rbx
    jne .Lstep2_inner

    # x[i] += beta * s + z[i]
    movsd -88(%rsp), %xmm3       # beta
    mulsd %xmm1, %xmm3           # beta * s
    addsd %xmm0, %xmm3           # + z[i]

    movsd (%r11,%rax,8), %xmm0   # x[i]
    addsd %xmm3, %xmm0
    movsd %xmm0, (%r11,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep2_outer

    # =========================================================================
    # Step 3: w = w + alpha * A * x
    # For each i in 0..n-1:
    #   s = sum_j A[i*n + j] * x[j]
    #   w[i] += alpha * s
    # =========================================================================

    xorq %rax, %rax              # i = 0

.Lstep3_outer:
    # Compute base pointer for row i: A + i*n
    movq %rdi, %r14
    imulq %rax, %r14             # r14 = n * i
    leaq (%rsi,%r14,8), %r14    # r14 = &A[i*n]

    # Compute s = sum_j A[i*n + j] * x[j]
    xorpd %xmm0, %xmm0           # s = 0
    xorq %rbx, %rbx              # j = 0

.Lstep3_inner:
    # Load A[i*n + j] and x[j]
    movsd (%r14,%rbx,8), %xmm1   # A[i*n + j]
    movsd (%r11,%rbx,8), %xmm2   # x[j]

    # s += A[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbx
    cmpq %rdi, %rbx
    jne .Lstep3_inner

    # w[i] += alpha * s
    movsd -80(%rsp), %xmm1       # alpha
    mulsd %xmm0, %xmm1           # alpha * s

    movsd (%r10,%rax,8), %xmm0   # w[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)

    incq %rax
    cmpq %rdi, %rax
    jne .Lstep3_outer

    # =========================================================================
    # Epilogue: restore registers and return
    # =========================================================================
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbx
    popq %rbp

    ret

    .size gemver, .-gemver
