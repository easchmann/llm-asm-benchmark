.globl gemver
.type gemver, @function
gemver:
    # Stack layout after push %rbp
    # 0(%rsp): saved %rbp
    # 8(%rsp): return address
    # 16(%rsp): alpha (passed in %xmm1)
    # 24(%rsp): beta (passed in %xmm2)
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp              # Allocate space for saved registers and args
    movsd %xmm1, 16(%rsp)       # Save alpha
    movsd %xmm2, 24(%rsp)       # Save beta
    movq %rbx, -8(%rbp)         # Save callee-saved %rbx
    movq %r12, -16(%rbp)        # Save callee-saved %r12
    movq %r13, -24(%rbp)        # Save callee-saved %r13
    movq %r14, -32(%rbp)        # Save callee-saved %r14
    movq %r15, -40(%rbp)        # Save callee-saved %r15

    movq %rdi, %r14             # %r14 = n
    movq %rsi, %r15             # %r15 = A (matrix pointer)
    movq %rdx, %r13             # %r13 = u1
    movq %rcx, %r12             # %r12 = v1
    movq 8(%rbp), %rbx          # %rbx = u2 (5th arg on stack)
    movq 16(%rbp), %r11         # %r11 = v2 (6th arg on stack)
    movq 24(%rbp), %r10         # %r10 = w (7th arg on stack)
    movq 32(%rbp), %r9          # %r9 = x (8th arg on stack)
    movq 40(%rbp), %r8          # %r8 = y (9th arg on stack)
    movq 48(%rbp), %rax         # %rax = z (10th arg on stack)
    movq %rax, -48(%rbp)        # Save z pointer

    # Load alpha and beta into vector registers (broadcast to 128-bit)
    movsd 16(%rsp), %xmm13      # alpha
    movsd 24(%rsp), %xmm14      # beta

    # ==========================================
    # Step 1: A += outer(u1, v1) + outer(u2, v2)
    # A is row-major: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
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
    addsd %xmm1, %xmm0          # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]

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
    movq -48(%rbp), %rsi        # z pointer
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

    # Restore callee-saved registers
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15

    leave
    ret
.size gemver, .-gemver
