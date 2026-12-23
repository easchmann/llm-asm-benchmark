.globl gemver
.type gemver, @function
gemver:
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save scalar args passed in XMM registers to stack (8-byte aligned)
    subq $16, %rsp
    movsd %xmm1, 8(%rsp)      # alpha
    movsd %xmm2, (%rsp)       # beta

    # Load arguments into registers
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Stack args (relative to rbp after pushes):
    # 16(%rbp): saved rbp
    # 24(%rbp): return address
    # 32(%rbp): w (7th arg)
    # 40(%rbp): x (8th arg)
    # 48(%rbp): y (9th arg)
    # 56(%rbp): z (10th arg)
    movq %rdi, %r14           # n
    movq %rsi, %r15           # A
    movq %rdx, %r13           # u1
    movq %rcx, %r12           # v1
    movq %r8, %rbx            # u2
    movq %r9, %r11            # v2
    movq 32(%rbp), %r10       # w
    movq 40(%rbp), %r9        # x
    movq 48(%rbp), %r8        # y
    movq 56(%rbp), %rax       # z
    movq %rax, -8(%rbp)       # Save z pointer in stack slot

    # Load alpha, beta into XMM regs
    movsd 8(%rsp), %xmm13     # alpha
    movsd (%rsp), %xmm14      # beta

    # ==========================================
    # Step 1: A += outer(u1, v1) + outer(u2, v2)
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================
    testq %r14, %r14
    jle .L_step1_done

    xorq %rax, %rax             # i = 0
.L_outer_i_loop:
    # Load u1[i], u2[i]
    movsd (%r13,%rax,8), %xmm0  # u1[i]
    movsd (%rbx,%rax,8), %xmm1  # u2[i]

    movq %r14, %rcx             # n
    xorq %rdx, %rdx             # j = 0
.L_outer_j_loop:
    # Load v1[j], v2[j]
    movsd (%r12,%rdx,8), %xmm2  # v1[j]
    movsd (%r11,%rdx,8), %xmm3  # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm2, %xmm0          # xmm0 = u1[i]*v1[j]
    mulsd %xmm3, %xmm1          # xmm1 = u2[i]*v2[j]
    addsd %xmm1, %xmm0          # xmm0 = sum

    # Load A[i*n + j], add, store back
    leaq (%r15,%rax,8), %rsi    # &A[i*n]
    addsd (%rsi,%rdx,8), %xmm0
    movsd %xmm0, (%rsi,%rdx,8)

    # Restore u1[i], u2[i] for next j
    movsd (%r13,%rax,8), %xmm0
    movsd (%rbx,%rax,8), %xmm1

    incq %rdx
    cmpq %rcx, %rdx
    jne .L_outer_j_loop

    incq %rax
    cmpq %r14, %rax
    jne .L_outer_i_loop

.L_step1_done:

    # ==========================================
    # Step 2: x += beta * A^T * y + z
    # A^T * y: for each i, sum_j A[j*n + i] * y[j]
    # ==========================================
    testq %r14, %r14
    jle .L_step2_done

    xorq %rax, %rax             # i = 0
.L_aty_i_loop:
    xorpd %xmm0, %xmm0          # accumulator = 0
    movq %r14, %rcx             # n
    xorq %rdx, %rdx             # j = 0
.L_aty_j_loop:
    # Load A[j*n + i] (column i, row j)
    leaq (%r15,%rdx,8), %rsi    # &A[j*n]
    movsd (%rsi,%rax,8), %xmm1  # A[j*n + i]
    movsd (%r8,%rdx,8), %xmm2   # y[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    cmpq %rcx, %rdx
    jne .L_aty_j_loop

    # Multiply by beta
    mulsd %xmm14, %xmm0

    # Add x[i] and z[i]
    addsd (%r9,%rax,8), %xmm0
    movq -8(%rbp), %rsi         # z pointer
    addsd (%rsi,%rax,8), %xmm0

    # Store back to x[i]
    movsd %xmm0, (%r9,%rax,8)

    incq %rax
    cmpq %r14, %rax
    jne .L_aty_i_loop

.L_step2_done:

    # ==========================================
    # Step 3: w += alpha * A * x (using updated x)
    # ==========================================
    testq %r14, %r14
    jle .L_step3_done

    xorq %rax, %rax             # i = 0
.L_axy_i_loop:
    xorpd %xmm0, %xmm0          # accumulator = 0
    movq %r14, %rcx             # n
    xorq %rdx, %rdx             # j = 0
.L_axy_j_loop:
    # Load A[i*n + j]
    leaq (%r15,%rax,8), %rsi    # &A[i*n]
    movsd (%rsi,%rdx,8), %xmm1  # A[i*n + j]
    movsd (%r9,%rdx,8), %xmm2   # x[j] (updated)
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    cmpq %rcx, %rdx
    jne .L_axy_j_loop

    # Multiply by alpha
    mulsd %xmm13, %xmm0

    # Add w[i]
    addsd (%r10,%rax,8), %xmm0

    # Store back to w[i]
    movsd %xmm0, (%r10,%rax,8)

    incq %rax
    cmpq %r14, %rax
    jne .L_axy_i_loop

.L_step3_done:

    # Clean up stack (alpha/beta slots)
    addq $16, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    popq %rbp
    ret
.size gemver, .-gemver
