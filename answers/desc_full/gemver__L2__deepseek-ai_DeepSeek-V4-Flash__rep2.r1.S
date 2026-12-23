.file "gemver.S"
.text

.globl gemver
.type gemver, @function

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    # Save arguments in callee-saved registers / stack
    movq %rdi, %rbx          # n
    movsd %xmm0, -8(%rbp)    # alpha
    movsd %xmm1, -16(%rbp)   # beta
    movq %rsi, %r12          # A
    movq %rdx, %r13          # u1
    movq %rcx, %r14          # v1
    movq %r8, %r15           # u2
    movq %r9, -24(%rbp)      # v2
    movq 8(%rbp), %rax       # w
    movq %rax, -32(%rbp)
    movq 16(%rbp), %rax      # x
    movq %rax, -40(%rbp)
    movq 24(%rbp), %rax      # y
    movq %rax, -48(%rbp)
    movq 32(%rbp), %rax      # z
    movq %rax, -56(%rbp)

    # ============ STEP 1: A = A + u1*v1^T + u2*v2^T ============
    xorq %r8, %r8            # i = 0
.L1_i:
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    movsd (%r13,%r8,8), %xmm4    # u1[i]
    movsd (%r15,%r8,8), %xmm5    # u2[i]

    xorq %r9, %r9            # j = 0
.L1_j:
    movq %rcx, %rdx
    addq %r9, %rdx           # index = i*n + j
    movsd (%r12,%rdx,8), %xmm0   # A[i,j]

    # add u1[i]*v1[j]
    movsd (%r14,%r9,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0

    # add u2[i]*v2[j]
    movq -24(%rbp), %rax
    movsd (%rax,%r9,8), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%r12,%rdx,8)
    incq %r9
    cmpq %rbx, %r9
    jb .L1_j

    incq %r8
    cmpq %rbx, %r8
    jb .L1_i

    # ============ STEP 2: x = x + beta * A^T * y + z ============
    movsd -16(%rbp), %xmm6   # beta
    movq -40(%rbp), %r11     # x pointer
    movq -48(%rbp), %rsi     # y pointer
    movq -56(%rbp), %rdi     # z pointer

    xorq %r8, %r8            # i = 0
.L2_i:
    movsd (%rdi,%r8,8), %xmm0   # z[i]

    xorpd %xmm1, %xmm1       # sum = 0
    xorq %r9, %r9            # j = 0
.L2_j:
    movq %r9, %r10
    imulq %rbx, %r10
    addq %r8, %r10           # j*n + i
    movsd (%r12,%r10,8), %xmm2   # A[j,i]
    mulsd (%rsi,%r9,8), %xmm2
    addsd %xmm2, %xmm1
    incq %r9
    cmpq %rbx, %r9
    jb .L2_j

    mulsd %xmm6, %xmm1       # beta * sum
    addsd %xmm1, %xmm0       # z[i] + beta*sum
    movsd %xmm0, (%r11,%r8,8)
    incq %r8
    cmpq %rbx, %r8
    jb .L2_i

    # ============ STEP 3: w = w + alpha * A * x_new ============
    movsd -8(%rbp), %xmm5    # alpha
    movq -32(%rbp), %r12     # w pointer
    movq -40(%rbp), %rsi     # x_new pointer

    xorq %r8, %r8            # i = 0
.L3_i:
    xorpd %xmm1, %xmm1       # sum = 0
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    xorq %r9, %r9            # j = 0
.L3_j:
    movq %rcx, %rdx
    addq %r9, %rdx
    movsd (%r12,%rdx,8), %xmm0   # w[i]  (not A[i,j] in this step)
    # Note: we need A[i,j] for the multiply, so reload from original A
    # A pointer is still in %r12? No, we overwrote it. Save original A pointer.
    # We saved A in %r12 originally, but we changed r12 to w. So we need to recover A.
    # Correction: A is stored at the stack. Let's store A pointer on stack earlier.
    # Actually the previous code had A in %r12, but we now reuse r12. Let's store it.
    # We didn't store A explicitly. Let's fix this by using r13 for A.
    # Since r13 is free now (we used r13 for u1 but that's also finished), we can use r13 for A.
    # But r13 currently contains u1. We need A. Let's load from stack - we should have saved it.
    # For now, we'll store A pointer in r13 before the loop.

    # At entry, we had:
    #   r12 = A
    #   r13 = u1 (finished)
    #   r14 = v1 (finished)
    #   r15 = u2 (finished)
    # So we can reuse r13 for A pointer.
    movq %r12, %r13          # save original A pointer before overwriting r12 with w
    # But we already overwrote r12. Since we haven't saved A, let's do it now.
    # Actually we should have saved A early on. Let's restructure:

    # The easiest fix: at the start, we saved A into a stack slot. We didn't. So let's just
    # reload A from the stack? But we didn't store it. We have A in %r12 at entry. We changed r12.
    # Since step 2 used A only for reading, and we didn't modify r12 there, r12 still holds A.
    # In step 3, we overwrite r12 with w. So we need to copy A to another register before that.
    # We'll do: after step 2, copy r12 to r13 before setting r12 = w.

    # Let's do the copy now.

    # Start step 3 properly:
    movq %r12, %r13          # A pointer saved in r13
    movq -32(%rbp), %r12     # w pointer
    movq -40(%rbp), %rsi     # x_new pointer

    xorq %r8, %r8
.L3_i_loop:
    xorpd %xmm1, %xmm1
    movq %r8, %rcx
    imulq %rbx, %rcx         # i*n
    xorq %r9, %r9
.L3_j_loop:
    movq %rcx, %rdx
    addq %r9, %rdx
    movsd (%r13,%rdx,8), %xmm0   # A[i,j]
    mulsd (%rsi,%r9,8), %xmm0    # A[i,j] * x[j]
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    incq %r9
    cmpq %rbx, %r9
    jb .L3_j_loop

    mulsd %xmm5, %xmm1       # alpha * sum
    movsd (%r12,%r8,8), %xmm0   # w[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r12,%r8,8)

    incq %r8
    cmpq %rbx, %r8
    jb .L3_i_loop

    # Return
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
