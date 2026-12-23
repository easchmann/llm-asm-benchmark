    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq  %rdi, %r15        # n
    movsd %xmm0, %xmm8      # alpha
    movsd %xmm1, %xmm9      # beta
    movq  %rdx, %r14        # A
    movq  %rcx, %r13        # u1
    movq  %r8, %r12         # v1
    movq  %r9, %r11         # u2
    
    # Stack arguments: 6 pushes (rbp, rbx, r12, r13, r14, r15) = 48 bytes
    # Plus return address = 8, so first stack arg is at 56(%rbp)
    movq  56(%rbp), %r10    # v2
    movq  64(%rbp), %rbx    # w
    movq  72(%rbp), %rcx    # x
    movq  80(%rbp), %rdx    # y
    movq  88(%rbp), %r9     # z

    # A = A + u1*v1^T + u2*v2^T
    xorl  %edi, %edi        # i = 0
.Louter:
    movq  %rdi, %r8         # i
    imulq %r15, %r8         # i*n
    movsd (%r13,%rdi,8), %xmm0   # u1[i]
    movsd (%r11,%rdi,8), %xmm1   # u2[i]
    movsd %xmm0, %xmm10     # keep u1[i] in xmm10
    movsd %xmm1, %xmm11     # keep u2[i] in xmm11

    xorl  %esi, %esi        # j = 0
.Linner:
    movsd (%r12,%rsi,8), %xmm2   # v1[j]
    movsd (%r10,%rsi,8), %xmm3   # v2[j]
    mulsd %xmm10, %xmm2
    mulsd %xmm11, %xmm3
    addsd %xmm2, %xmm3
    movsd (%r14,%r8,8), %xmm4    # A[i*n+j]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r14,%r8,8)

    incq  %rsi
    incq  %r8               # increment index by 1
    cmpq  %r15, %rsi
    jl    .Linner

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Louter

    # x = x + beta * A^T * y + z
    xorl  %edi, %edi        # j = 0
.Lxloop:
    movsd (%rcx,%rdi,8), %xmm5    # x[j]
    movsd (%r9,%rdi,8), %xmm6     # z[j]
    addsd %xmm6, %xmm5            # x[j] + z[j]

    xorl  %esi, %esi              # i = 0
    xorpd %xmm7, %xmm7            # sum = 0
.Lrow_sum:
    movq  %rsi, %r8
    imulq %r15, %r8               # i*n
    addq  %rdi, %r8               # i*n + j
    movsd (%r14,%r8,8), %xmm0     # A[i*n+j]
    movsd (%rdx,%rsi,8), %xmm1    # y[i]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7

    incq  %rsi
    cmpq  %r15, %rsi
    jl    .Lrow_sum

    mulsd %xmm9, %xmm7            # beta*sum
    addsd %xmm7, %xmm5
    movsd %xmm5, (%rcx,%rdi,8)    # store back x[j]

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Lxloop

    # w = w + alpha * A * x
    xorl  %edi, %edi        # i = 0
.Lwloop:
    movsd (%rbx,%rdi,8), %xmm5    # w[i]

    xorl  %esi, %esi              # j = 0
    xorpd %xmm7, %xmm7            # sum = 0
.Lw_sum:
    movq  %rdi, %r8
    imulq %r15, %r8               # i*n
    addq  %rsi, %r8               # i*n + j
    movsd (%r14,%r8,8), %xmm0     # A[i*n+j]
    movsd (%rcx,%rsi,8), %xmm1    # x[j]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7

    incq  %rsi
    cmpq  %r15, %rsi
    jl    .Lw_sum

    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, (%rbx,%rdi,8)

    incq  %rdi
    cmpq  %r15, %rdi
    jl    .Lwloop

.done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size gemver, .-gemver
