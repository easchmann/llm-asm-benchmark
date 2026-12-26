    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp           # Space for local variables

    # Save all parameters
    movq    %rdi, -8(%rbp)      # n
    movsd   %xmm0, -16(%rbp)    # alpha
    movsd   %xmm1, -24(%rbp)    # beta
    movq    %rdx, -32(%rbp)     # A
    movq    %rcx, -40(%rbp)     # u1
    movq    %r8,  -48(%rbp)     # v1
    movq    %r9,  -56(%rbp)     # u2
    
    # Load remaining args from stack
    movq    16(%rbp), %rax
    movq    %rax, -64(%rbp)     # v2
    movq    24(%rbp), %rax
    movq    %rax, 0(%rsp)       # w
    movq    32(%rbp), %rax
    movq    %rax, 8(%rsp)       # x
    movq    40(%rbp), %rax
    movq    %rax, 16(%rsp)      # y
    movq    48(%rbp), %rax
    movq    %rax, 24(%rsp)      # z

    # Step 1: A += u1*v1^T + u2*v2^T
    movq    -8(%rbp), %r15      # n
    testq   %r15, %r15
    jz      .skip1

    movq    -32(%rbp), %r14     # A
    movq    -40(%rbp), %r13     # u1
    movq    -48(%rbp), %r12     # v1
    movq    -56(%rbp), %rbx     # u2
    movq    -64(%rbp), %r10     # v2

    xorl    %edi, %edi          # i = 0
.L1_outer:
    movq    %rdi, %rsi
    imulq   %r15, %rsi          # i*n
    movsd   (%r13,%rdi,8), %xmm0    # u1[i]
    movsd   (%rbx,%rdi,8), %xmm1    # u2[i]

    xorl    %edx, %edx          # j = 0
.L1_inner:
    movq    %rsi, %rax
    addq    %rdx, %rax          # i*n+j
    leaq    (%r14,%rax,8), %rax
    movsd   (%r12,%rdx,8), %xmm2    # v1[j]
    movsd   (%r10,%rdx,8), %xmm3    # v2[j]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%rax), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rax)

    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L1_inner

    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L1_outer

.skip1:

    # Step 2: x += beta * A^T * y + z
    movq    -8(%rbp), %r15      # n
    testq   %r15, %r15
    jz      .skip2

    # Allocate temp vector for (A^T * y) of size n*8
    movq    %r15, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8           # temp pointer

    movq    -32(%rbp), %r14     # A
    movq    16(%rsp), %r13      # y (note: stack offset changed after sub)
    movq    -24(%rbp), %xmm1    # beta
    movq    24(%rsp), %r12      # z

    xorl    %edi, %edi          # i = 0
.L2_outer:
    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %edx, %edx          # j = 0
.L2_inner:
    # A[j*n + i] = A^T element
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm2
    movsd   (%r13,%rdx,8), %xmm3   # y[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L2_inner

    # temp[i] = beta * sum + z[i]
    mulsd   %xmm1, %xmm0
    movsd   (%r12,%rdi,8), %xmm2   # z[i]
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r8,%rdi,8)

    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L2_outer

    # Now x += temp
    movq    8(%rsp), %r12       # x (original stack offset after sub)
    xorl    %edi, %edi
.L2_add:
    movsd   (%r8,%rdi,8), %xmm0
    movsd   (%r12,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rdi,8)
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L2_add

    # Free temp
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %rsp

.skip2:

    # Step 3: w += alpha * A * x
    movq    -8(%rbp), %r15      # n
    testq   %r15, %r15
    jz      .done

    # Allocate temp for A*x
    movq    %r15, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8           # temp pointer

    movq    -32(%rbp), %r14     # A
    movq    8(%rsp), %r13       # x (after sub, offset changed)
    movsd   -16(%rbp), %xmm3    # alpha

    xorl    %edi, %edi          # i = 0
.L3_outer:
    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %edx, %edx          # j = 0
.L3_inner:
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm1
    movsd   (%r13,%rdx,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L3_inner

    movsd   %xmm0, (%r8,%rdi,8)
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L3_outer

    # w += alpha * temp
    movq    0(%rsp), %r12       # w (after sub, offset changed)
    xorl    %edi, %edi
.L3_add:
    movsd   (%r8,%rdi,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%r12,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%rdi,8)
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L3_add

    # Free temp
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %rsp

.done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
