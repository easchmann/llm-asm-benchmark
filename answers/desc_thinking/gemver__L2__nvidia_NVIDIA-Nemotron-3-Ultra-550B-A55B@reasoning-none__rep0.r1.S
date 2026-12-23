.text
.globl gemver
.type gemver, @function
gemver:
    # Arguments:
    # %rdi = n (long)
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A (double*)
    # %rdx = u1 (const double*)
    # %rcx = v1 (const double*)
    # %r8  = u2 (const double*)
    # %r9  = v2 (const double*)
    # Stack (after return address and saved rbp): w, x, y, z

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers / stack slots
    movq %rdi, %rbx          # rbx = n
    movsd %xmm0, -8(%rbp)    # save alpha
    movsd %xmm1, -16(%rbp)   # save beta
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = u1
    movq %rcx, %r14          # r14 = v1
    movq %r8, %r15           # r15 = u2
    movq 16(%rbp), %r8       # r8 = v2
    movq 24(%rbp), %r9       # r9 = w
    movq 32(%rbp), %r10      # r10 = x
    movq 40(%rbp), %r11      # r11 = y
    movq 48(%rbp), %rax      # rax = z

    # ============================================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # A is row-major: A[i*n + j] += u1[j]*v1[i] + u2[j]*v2[i]
    # Outer loop i over rows, inner loop j over columns.
    # ============================================================
    xorq %rcx, %rcx              # rcx = i = 0
.L_step1_outer:
    cmpq %rbx, %rcx
    jge .L_step1_done

    # Load v1[i], v2[i]
    movsd (%r14, %rcx, 8), %xmm2    # xmm2 = v1[i]
    movsd (%r8, %rcx, 8), %xmm3     # xmm3 = v2[i]

    # Compute base address of row i: A + i * n * 8
    movq %rcx, %rdi
    imulq %rbx, %rdi            # rdi = i * n
    leaq (%r12, %rdi, 8), %rsi  # rsi = &A[i*n]

    xorq %rdx, %rdx              # rdx = j = 0
.L_step1_inner:
    cmpq %rbx, %rdx
    jge .L_step1_next_i

    # Load A[i*n + j]
    movsd (%rsi, %rdx, 8), %xmm0
    # Load u1[j], u2[j]
    movsd (%r13, %rdx, 8), %xmm4  # u1[j]
    movsd (%r15, %rdx, 8), %xmm5  # u2[j]

    # Compute u1[j]*v1[i] + u2[j]*v2[i]
    mulsd %xmm2, %xmm4            # u1[j] * v1[i]
    mulsd %xmm3, %xmm5            # u2[j] * v2[i]
    addsd %xmm5, %xmm4            # sum
    addsd %xmm4, %xmm0            # A + sum

    # Store back
    movsd %xmm0, (%rsi, %rdx, 8)

    incq %rdx
    jmp .L_step1_inner

.L_step1_next_i:
    incq %rcx
    jmp .L_step1_outer

.L_step1_done:

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[i] += beta * sum_j (A[j*n + i] * y[j]) + z[i]
    # Outer loop i, inner loop j.
    # ============================================================
    movsd -16(%rbp), %xmm6    # xmm6 = beta

    xorq %rcx, %rcx              # rcx = i = 0
.L_step2_outer:
    cmpq %rbx, %rcx
    jge .L_step2_done

    xorpd %xmm0, %xmm0       # accumulator = 0
    xorq %rdx, %rdx          # rdx = j = 0
.L_step2_inner:
    cmpq %rbx, %rdx
    jge .L_step2_inner_done

    # Compute A[j*n + i]
    movq %rdx, %rdi
    imulq %rbx, %rdi            # rdi = j * n
    addq %rcx, %rdi             # rdi = j*n + i
    movsd (%r12, %rdi, 8), %xmm1  # A[j*n + i]
    movsd (%r11, %rdx, 8), %xmm2  # y[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_step2_inner

.L_step2_inner_done:
    # accumulator in xmm0
    mulsd %xmm6, %xmm0           # * beta
    addsd (%rax, %rcx, 8), %xmm0 # + z[i]  (rax = z base)
    addsd (%r10, %rcx, 8), %xmm0 # + x[i]  (r10 = x base)
    movsd %xmm0, (%r10, %rcx, 8) # store x[i]

    incq %rcx
    jmp .L_step2_outer

.L_step2_done:

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j (A[i*n + j] * x[j])
    # Outer loop i, inner loop j.
    # ============================================================
    movsd -8(%rbp), %xmm6     # xmm6 = alpha

    xorq %rcx, %rcx              # rcx = i = 0
.L_step3_outer:
    cmpq %rbx, %rcx
    jge .L_step3_done

    xorpd %xmm0, %xmm0       # accumulator = 0
    xorq %rdx, %rdx          # rdx = j = 0

    # Compute base address of row i: A + i * n * 8
    movq %rcx, %rdi
    imulq %rbx, %rdi            # rdi = i * n
    leaq (%r12, %rdi, 8), %rsi  # rsi = &A[i*n]

.L_step3_inner:
    cmpq %rbx, %rdx
    jge .L_step3_inner_done

    movsd (%rsi, %rdx, 8), %xmm1  # A[i*n + j]
    movsd (%r10, %rdx, 8), %xmm2  # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp .L_step3_inner

.L_step3_inner_done:
    mulsd %xmm6, %xmm0           # * alpha
    addsd (%r9, %rcx, 8), %xmm0  # + w[i]  (r9 = w base)
    movsd %xmm0, (%r9, %rcx, 8)  # store w[i]

    incq %rcx
    jmp .L_step3_outer

.L_step3_done:

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
