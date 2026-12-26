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
    subq    $8, %rsp            # align stack

    # Save parameters in callee-saved registers
    movq    %rdi, %r15          # n
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta
    movq    %rdx, %r14          # A
    movq    %rcx, %r13          # u1
    movq    %r8,  %r12          # v1
    movq    %r9,  %rbx          # u2

    # Load remaining args from stack
    movq    16(%rbp), %r10      # v2
    movq    24(%rbp), %r11      # w
    movq    32(%rbp), %r12      # x  (overwrite registers)
    movq    40(%rbp), %r13      # y
    movq    48(%rbp), %r14      # z

    # We need: n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z
    # Let's reassign:
    movq    %r15, %rdi          # n
    movq    %r14, %rsi          # A
    movq    %r13, %rdx          # u1
    movq    %r12, %rcx          # v1
    movq    %rbx, %r8           # u2
    # r9 already has v2
    movq    %r11, %r9           # w
    movq    %r12, %r10          # x (original)
    movq    %r13, %r11          # y
    movq    %r14, %r12          # z

    # Now:
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: [w, x, y, z] at 16,24,32,40(%rbp) - but we've moved them
    # Let's save them properly in callee-saved regs

    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r12          # v1
    movq    %r8,  %rbx          # u2
    movq    %r9,  %r10          # v2

    # Load remaining from stack
    movq    16(%rbp), %r11      # w
    movq    24(%rbp), %r12      # x
    movq    32(%rbp), %r13      # y
    movq    40(%rbp), %r14      # z

    # Now we have:
    # n = %r15
    # alpha = -8(%rbp)
    # beta  = -16(%rbp)
    # A  = %r14
    # u1 = %r13
    # v1 = %r12
    # u2 = %rbx
    # v2 = %r10
    # w  = %r11
    # x  = %r12
    # y  = %r13
    # z  = %r14

    # Step 1: A += u1*v1^T + u2*v2^T
    movq    %r15, %rcx          # n
    testq   %rcx, %rcx
    jz      .skip1

    xorl    %edi, %edi          # i = 0
.L1_outer:
    movq    %rdi, %rsi          # i in rsi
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
    movq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .skip2

    # First compute tmp = A^T * y
    # Allocate temporary vector on stack of size n*8
    movq    %r15, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8           # temp pointer

    xorl    %edi, %edi          # i = 0
.L2_outer:
    xorpd   %xmm0, %xmm0        # sum = 0
    xorl    %edx, %edx          # j = 0
.L2_inner:
    # A[j*n + i] = A[i*n + j]^T
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    leaq    (%r14,%rax,8), %rax
    movsd   (%rax), %xmm1
    movsd   (%r13,%rdx,8), %xmm2   # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .L2_inner

    # sum = beta * sum + z[i]
    movsd   -16(%rbp), %xmm1    # beta
    mulsd   %xmm1, %xmm0
    movsd   (%r14,%rdi,8), %xmm2 # z[i]
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r8,%rdi,8)

    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L2_outer

    # Now x += temp (A^T * y * beta + z)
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
    movq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .done

    # Allocate temp for A*x
    movq    %r15, %rax
    shlq    $3, %rax
    subq    %rax, %rsp
    movq    %rsp, %r8           # temp pointer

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
    movsd   (%r12,%rdx,8), %xmm2   # x[j]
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
    movsd   -8(%rbp), %xmm3    # alpha
    xorl    %edi, %edi
.L3_add:
    movsd   (%r8,%rdi,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%r11,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdi,8)
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .L3_add

    # Free temp
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %rsp

.done:
    movq    -8(%rbp), %rax      # cleanup? Actually nothing needed
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
