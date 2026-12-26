    .text
    .globl gemver
    .type gemver, @function
gemver:
    # prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # System V:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # 7th arg (v2) is on stack at 16(%rsp)
    # 8th arg (w) is on stack at 24(%rsp)
    # 9th arg (x) is on stack at 32(%rsp)
    # 10th arg (y) is on stack at 40(%rsp)
    # 11th arg (z) is on stack at 48(%rsp)
    movq 48(%rsp), %r15   # z
    movq 40(%rsp), %r14   # y
    movq 32(%rsp), %r13   # x
    movq 24(%rsp), %r12   # w
    movq 16(%rsp), %r11   # v2
    movq %rdi, %rbx       # n
    movapd %xmm0, 8(%rsp) # save alpha temporarily? Actually we can keep in xmm regs
    # Let's reorganize: we'll load alpha and beta into xmm registers we won't clobber
    # Actually let's just use them directly
    # %xmm0 = alpha, %xmm1 = beta

    # Step 1: Update A by adding outer product of u1 and v1, and outer product of u2 and v2
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq $0, %rax         # i = 0
    cmpq $0, %rbx
    je .L_skip_outer
.L_outer_loop:
    # For row i, load u1[i] and u2[i]
    leaq (%rcx,%rax,8), %rsi   # &u1[i]
    leaq (%r9,%rax,8), %rdi    # &u2[i]
    movsd (%rsi), %xmm0        # u1[i]  -- wait, we need alpha and beta! Let me re-think
    # I need to save alpha and beta first
    # Let me redo this more carefully

    # Actually let me restart with a cleaner approach
.L_skip_outer:
    movapd 8(%rsp), %xmm5      # alpha in xmm5
    movapd 16(%rsp), %xmm6     # wait, I overwrote the stack... let me use different approach

    # Let me restructure: save alpha and beta in xmm5, xmm6 at the very beginning
    # But I already pushed registers. Let me be more careful.

.L_start:
    # This label is not used, just a marker. Let me redo the whole function.

    .size gemver, .-gemver
    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

    # System V calling convention:
    # rdi  = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx  = A
    # rcx  = u1
    # r8   = v1
    # r9   = u2
    # stack[16] = v2
    # stack[24] = w
    # stack[32] = x
    # stack[40] = y
    # stack[48] = z

    # Save alpha and beta to memory (or use xmm5, xmm6)
    movapd %xmm0, %xmm5   # alpha
    movapd %xmm1, %xmm6   # beta

    movq 48(%rsp), %r15   # z
    movq 40(%rsp), %r14   # y
    movq 32(%rsp), %r13   # x
    movq 24(%rsp), %r12   # w
    movq 16(%rsp), %r11   # v2
    movq %rdi, %rbx       # n
    # rdx = A, rcx = u1, r8 = v1, r9 = u2

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all i,j
    testq %rbx, %rbx
    jle .L_skip_outer

    movq $0, %rax         # i = 0
.L_outer_i:
    # Load u1[i] and u2[i]
    leaq (%rcx,%rax,8), %rsi     # &u1[i]
    leaq (%r9,%rax,8), %rdi      # &u2[i]
    movsd (%rsi), %xmm0          # u1[i]
    movsd (%rdi), %xmm1          # u2[i]

    movq $0, %rcx                 # j = 0
.L_outer_j:
    # Compute A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    leaq (%r11,%rcx,8), %rdi     # &v2[j]
    leaq (%r8,%rcx,8), %rsi      # &v1[j]
    # A[i*n + j] address
    movq %rbx, %rax2             # careful, %rax is i
    # Let me use a temp register. Actually %rax holds i.
    # A[i*n + j] = A + (i*n + j)*8
    # i is in %rax, n is in %rbx, j is in %rcx
    # Let me use %r10 for addressing
    movq %rax, %r10              # r10 = i
    imulq %rbx, %r10             # r10 = i * n
    addq %rcx, %r10              # r10 = i*n + j
    leaq (%rdx,%r10,8), %r10     # r10 = &A[i*n+j]

    # Compute u1[i]*v1[j]
    movsd (%rsi), %xmm2          # v1[j]
    mulsd %xmm2, %xmm0           # xmm0 = u1[i] * v1[j]

    # Compute u2[i]*v2[j]
    movsd (%rdi), %xmm2          # v2[j]
    mulsd %xmm2, %xmm1           # xmm1 = u2[i] * v2[j]

    # Add
    addsd %xmm1, %xmm0           # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]

    # Add to A[i*n+j]
    addsd (%r10), %xmm0
    movsd %xmm0, (%r10)

    incq %rcx                    # j++
    cmpq %rbx, %rcx
    jl .L_outer_j

    incq %rax                    # i++
    cmpq %rbx, %rax
    jl .L_outer_i

.L_skip_outer:
    # Step 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    # So x[i] += beta * sum_j A[j][i] * y[j] + z[i]

    testq %rbx, %rbx
    jle .L_skip_x_update

    movq $0, %rax                # i = 0
.L_x_update_i:
    # Compute sum_j A[j][i] * y[j]
    xorpd %xmm0, %xmm0           # sum = 0.0
    movq $0, %rcx                # j = 0
.L_x_update_inner:
    # A[j][i] = A[j*n + i]
    movq %rcx, %r10              # j
    imulq %rbx, %r10             # j * n
    addq %rax, %r10              # j*n + i
    leaq (%rdx,%r10,8), %r10     # &A[j*n+i]
    leaq (%r14,%rcx,8), %rsi     # &y[j]

    movsd (%r10), %xmm1          # A[j][i]
    movsd (%rsi), %xmm2          # y[j]
    mulsd %xmm2, %xmm1           # A[j][i] * y[j]
    addsd %xmm1, %xmm0           # sum += A[j][i] * y[j]

    incq %rcx
    cmpq %rbx, %rcx
    jl .L_x_update_inner

    # x[i] += beta * sum + z[i]
    leaq (%r13,%rax,8), %rsi     # &x[i]
    leaq (%r15,%rax,8), %rdi     # &z[i]

    # beta * sum
    mulsd %xmm6, %xmm0           # xmm0 = beta * sum

    # Add z[i]
    addsd (%rdi), %xmm0          # xmm0 = beta * sum + z[i]

    # Add to x[i]
    addsd (%rsi), %xmm0
    movsd %xmm0, (%rsi)

    incq %rax
    cmpq %rbx, %rax
    jl .L_x_update_i

.L_skip_x_update:
    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i][j] * x[j]
    # So w[i] += alpha * sum_j A[i][j] * x[j]

    testq %rbx, %rbx
    jle .L_skip_w_update

    movq $0, %rax                # i = 0
.L_w_update_i:
    # Compute sum_j A[i][j] * x[j]
    xorpd %xmm0, %xmm0           # sum = 0.0
    movq $0, %rcx                # j = 0
.L_w_update_inner:
    # A[i][j] = A[i*n + j]
    movq %rax, %r10              # i
    imulq %rbx, %r10             # i * n
    addq %rcx, %r10              # i*n + j
    leaq (%rdx,%r10,8), %r10     # &A[i*n+j]
    leaq (%r13,%rcx,8), %rsi     # &x[j]

    movsd (%r10), %xmm1          # A[i][j]
    movsd (%rsi), %xmm2          # x[j]
    mulsd %xmm2, %xmm1           # A[i][j] * x[j]
    addsd %xmm1, %xmm0           # sum += A[i][j] * x[j]

    incq %rcx
    cmpq %rbx, %rcx
    jl .L_w_update_inner

    # w[i] += alpha * sum
    leaq (%r12,%rax,8), %rsi     # &w[i]

    mulsd %xmm5, %xmm0           # xmm0 = alpha * sum

    addsd (%rsi), %xmm0
    movsd %xmm0, (%rsi)

    incq %rax
    cmpq %rbx, %rax
    jl .L_w_update_i

.L_skip_w_update:
    # Epilogue
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver
