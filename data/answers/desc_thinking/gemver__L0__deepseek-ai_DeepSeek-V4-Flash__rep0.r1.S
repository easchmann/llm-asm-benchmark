    .text
    .globl gemver
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # 16(%rbp) = w
    # 24(%rbp) = x
    # 32(%rbp) = y
    # 40(%rbp) = z

    # Save callee-saved registers we will modify
    movq    %rdi, %r15             # n (callee-saved)
    movq    %rsi, %r14             # A
    movq    %rdx, %r13             # u1
    movq    %rcx, %r12             # v1
    movq    %r8,  %r11             # u2 (caller-saved, fine)
    movq    %r9,  %r10             # v2 (caller-saved, fine)
    movq    16(%rbp), %r9          # w (overwrite, but we already saved r9)
    movq    24(%rbp), %r8          # x (overwrite)
    movq    32(%rbp), %rcx         # y (overwrite)
    movq    40(%rbp), %rdx         # z (overwrite)

    # Save alpha, beta on stack for later use
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    testq   %r15, %r15
    jle     .Lend                  # if n <= 0 return

    # Step 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ebx, %ebx             # i = 0 (rbx is callee-saved, we'll push/pop)
.L1_outer:
    movsd   (%r13,%rbx,8), %xmm2   # u1[i]
    movsd   (%r11,%rbx,8), %xmm3   # u2[i]
    # loop j
    xorl    %eax, %eax             # j = 0
    movq    %rbx, %rdi
    imulq   %r15, %rdi             # rdi = i*n
    leaq    (%r14,%rdi,8), %rsi    # row pointer = A + i*n

.L1_inner:
    movsd   (%r12,%rax,8), %xmm4   # v1[j]
    movsd   (%r10,%rax,8), %xmm5   # v2[j]

    mulsd   %xmm2, %xmm4           # u1[i]*v1[j]
    mulsd   %xmm3, %xmm5           # u2[i]*v2[j]
    addsd   %xmm5, %xmm4           # sum

    movsd   (%rsi,%rax,8), %xmm6   # A[i*n + j]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi,%rax,8)   # store back

    incq    %rax
    cmpq    %r15, %rax
    jl      .L1_inner

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L1_outer

    # Step 2: x[i] += beta * sum_j A[j*n + i]*y[j]
    movsd   -16(%rbp), %xmm7       # beta
    xorl    %ebx, %ebx             # i = 0
.L2_outer:
    movsd   (%r8,%rbx,8), %xmm0    # current x[i]
    xorpd   %xmm2, %xmm2           # sum = 0.0
    xorl    %eax, %eax             # j = 0
.L2_inner:
    # A[j*n + i] = A[j*n + i]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi             # offset = j*n + i
    movsd   (%r14,%rdi,8), %xmm3   # A[j*n + i]
    movsd   (%rcx,%rax,8), %xmm4   # y[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jl      .L2_inner

    mulsd   %xmm7, %xmm2           # beta * sum
    addsd   %xmm2, %xmm0           # x[i] += ...
    movsd   %xmm0, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L2_outer

    # Step 3: x[i] += z[i]
    xorl    %eax, %eax
.L3:
    movsd   (%rdx,%rax,8), %xmm0
    movsd   (%r8,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .L3

    # Step 4: w[i] += alpha * sum_j A[i*n + j]*x[j]
    movsd   -8(%rbp), %xmm7        # alpha
    xorl    %ebx, %ebx             # i = 0
.L4_outer:
    movsd   (%r9,%rbx,8), %xmm0    # w[i]
    xorpd   %xmm2, %xmm2           # sum = 0.0
    xorl    %eax, %eax             # j = 0
    movq    %rbx, %rdi
    imulq   %r15, %rdi             # i*n
    leaq    (%r14,%rdi,8), %rsi    # A[i*n + 0]

.L4_inner:
    movsd   (%rsi,%rax,8), %xmm3   # A[i*n + j]
    movsd   (%r8,%rax,8), %xmm4    # x[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jl      .L4_inner

    mulsd   %xmm7, %xmm2           # alpha * sum
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L4_outer

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
