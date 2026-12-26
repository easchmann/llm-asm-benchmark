    .text
    .globl gemver
    .type gemver, @function
    .p2align 4

gemver:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # System V calling convention (arguments 9 and beyond are on the stack):
    # rdi  = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx  = A
    # rcx  = u1
    # r8   = v1
    # r9   = u2
    # 16(%rsp) = v2
    # 24(%rsp) = w
    # 32(%rsp) = x
    # 40(%rsp) = y
    # 48(%rsp) = z

    # Save alpha and beta in callee-saved xmm registers (xmm6, xmm7)
    movapd  %xmm0, %xmm6   # alpha
    movapd  %xmm1, %xmm7   # beta

    # Load stack arguments (offsets from current %rsp)
    movq    48(%rsp), %r15   # z
    movq    40(%rsp), %r14   # y
    movq    32(%rsp), %r13   # x
    movq    24(%rsp), %r12   # w
    movq    16(%rsp), %r11   # v2
    movq    %rdi, %rbx       # n
    # rdx = A, rcx = u1, r8 = v1, r9 = u2

    testq   %rbx, %rbx
    jle     .L_skip_all

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    movq    $0, %rax         # i = 0
.L_outer_i:
    # Load u1[i] and u2[i]
    leaq    (%rcx,%rax,8), %r10    # &u1[i]
    movsd   (%r10), %xmm0          # xmm0 = u1[i]
    leaq    (%r9,%rax,8), %r10     # &u2[i]
    movsd   (%r10), %xmm1          # xmm1 = u2[i]

    movq    $0, %rcx           # j = 0
.L_outer_j:
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    leaq    (%r8,%rcx,8), %r10     # &v1[j]
    leaq    (%r11,%rcx,8), %r12    # &v2[j]

    movsd   (%r10), %xmm2          # xmm2 = v1[j]
    mulsd   %xmm2, %xmm0           # xmm0 = u1[i] * v1[j]

    movsd   (%r12), %xmm2          # xmm2 = v2[j]
    mulsd   %xmm2, %xmm1           # xmm1 = u2[i] * v2[j]

    addsd   %xmm1, %xmm0           # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]

    # Add to A[i*n + j]
    movq    %rax, %r10             # r10 = i
    imulq   %rbx, %r10             # r10 = i * n
    addq    %rcx, %r10             # r10 = i*n + j
    leaq    (%rdx,%r10,8), %r10    # &A[i*n+j]

    addsd   (%r10), %xmm0
    movsd   %xmm0, (%r10)

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_outer_j

    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer_i

    # ============================================================
    # Step 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j][i] * y[j]
    # ============================================================
    movq    $0, %rax             # i = 0
.L_x_update_i:
    # Compute sum_j A[j][i] * y[j]
    xorpd   %xmm0, %xmm0          # sum = 0.0
    movq    $0, %rcx             # j = 0
.L_x_update_inner:
    # A[j][i] = A[j*n + i]
    movq    %rcx, %r10            # j
    imulq   %rbx, %r10            # j * n
    addq    %rax, %r10            # j*n + i
    leaq    (%rdx,%r10,8), %r10   # &A[j*n+i]
    leaq    (%r14,%rcx,8), %r12   # &y[j]

    movsd   (%r10), %xmm1         # A[j][i]
    movsd   (%r12), %xmm2         # y[j]
    mulsd   %xmm2, %xmm1          # A[j][i] * y[j]
    addsd   %xmm1, %xmm0          # sum += A[j][i] * y[j]

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_x_update_inner

    # x[i] += beta * sum + z[i]
    leaq    (%r13,%rax,8), %r10   # &x[i]
    leaq    (%r15,%rax,8), %r12   # &z[i]

    mulsd   %xmm7, %xmm0          # xmm0 = beta * sum
    addsd   (%r12), %xmm0         # xmm0 = beta * sum + z[i]

    addsd   (%r10), %xmm0
    movsd   %xmm0, (%r10)

    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_x_update_i

    # ============================================================
    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_j A[i][j] * x[j]
    # ============================================================
    movq    $0, %rax             # i = 0
.L_w_update_i:
    # Compute sum_j A[i][j] * x[j]
    xorpd   %xmm0, %xmm0          # sum = 0.0
    movq    $0, %rcx             # j = 0
.L_w_update_inner:
    # A[i][j] = A[i*n + j]
    movq    %rax, %r10            # i
    imulq   %rbx, %r10            # i * n
    addq    %rcx, %r10            # i*n + j
    leaq    (%rdx,%r10,8), %r10   # &A[i*n+j]
    leaq    (%r13,%rcx,8), %r12   # &x[j]

    movsd   (%r10), %xmm1         # A[i][j]
    movsd   (%r12), %xmm2         # x[j]
    mulsd   %xmm2, %xmm1          # A[i][j] * x[j]
    addsd   %xmm1, %xmm0          # sum += A[i][j] * x[j]

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_w_update_inner

    # w[i] += alpha * sum
    leaq    (%r12,%rax,8), %r10   # &w[i]

    mulsd   %xmm6, %xmm0          # xmm0 = alpha * sum

    addsd   (%r10), %xmm0
    movsd   %xmm0, (%r10)

    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_w_update_i

.L_skip_all:
    # Epilogue
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
