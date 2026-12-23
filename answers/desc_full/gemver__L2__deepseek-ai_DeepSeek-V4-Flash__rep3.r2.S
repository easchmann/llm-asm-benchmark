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
    subq    $8, %rsp

    # Argument registers:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1
    # stack: rbp+16 = u2, rbp+24 = v2, rbp+32 = w, rbp+40 = x,
    #        rbp+48 = y, rbp+56 = z

    movq    %rdi, %r15           # n
    movsd   %xmm0, %xmm8         # alpha (reserve)
    movsd   %xmm1, %xmm9         # beta

    # Load all arguments into registers
    movq    %rsi, %rbx           # A
    movq    %rdx, %r12           # u1
    movq    %rcx, %r13           # v1
    movq    16(%rbp), %r10       # u2
    movq    24(%rbp), %r11       # v2
    movq    32(%rbp), %r14       # w
    movq    40(%rbp), %rcx       # x
    movq    48(%rbp), %r8        # y
    movq    56(%rbp), %r9        # z

    # Step 1: A = A + u1 v1^T + u2 v2^T
    xorl    %esi, %esi           # i = 0
.Lrow_loop1:
    cmpq    %r15, %rsi
    jge     .Lend_row1

    # column j from 0 to n-1
    xorl    %edi, %edi           # j = 0
.Lcol_loop1:
    # compute index = i*n + j
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    leaq    (%rbx,%rax,8), %rax  # &A[i*n+j]

    # load u1[i], v1[j], u2[i], v2[j]
    movsd   (%r12,%rsi,8), %xmm0 # u1[i]
    movsd   (%r13,%rdi,8), %xmm1 # v1[j]
    movsd   (%r10,%rsi,8), %xmm2 # u2[i]
    movsd   (%r11,%rdi,8), %xmm3 # v2[j]

    # Compute u1[i]*v1[j]
    mulsd   %xmm1, %xmm0
    # Compute u2[i]*v2[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0         # total update

    # Add to A[i,j]
    movsd   (%rax), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rax)

    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Lcol_loop1

    incq    %rsi
    jmp     .Lrow_loop1
.Lend_row1:

    # Step 2: x = x + beta * A^T * y + z
    xorl    %esi, %esi           # i = 0
.Lx_loop:
    cmpq    %r15, %rsi
    jge     .Lend_xloop

    # compute sum = 0
    xorpd   %xmm0, %xmm0         # sum = 0
    xorl    %edi, %edi           # j = 0
.Ldot_loop:
    # A[j*n + i] = A^T[i,j]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    movsd   (%rbx,%rax,8), %xmm1 # A[j*n+i]

    movsd   (%r8,%rdi,8), %xmm2  # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Ldot_loop

    # multiply by beta
    mulsd   %xmm9, %xmm0
    # add z[i]
    movsd   (%r9,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0
    # add to old x[i]
    movsd   (%rcx,%rsi,8), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rsi,8)

    incq    %rsi
    jmp     .Lx_loop
.Lend_xloop:

    # Step 3: w = w + alpha * A * x
    xorl    %esi, %esi           # i = 0
.Lw_loop:
    cmpq    %r15, %rsi
    jge     .Lend_wloop

    # compute sum = 0
    xorpd   %xmm0, %xmm0         # sum = 0
    xorl    %edi, %edi           # j = 0
.Lwdot_loop:
    # A[i*n+j] * x[j]
    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdi, %rax
    movsd   (%rbx,%rax,8), %xmm1 # A[i*n+j]
    movsd   (%rcx,%rdi,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Lwdot_loop

    # multiply by alpha
    mulsd   %xmm8, %xmm0
    # add to old w[i]
    movsd   (%r14,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rsi,8)

    incq    %rsi
    jmp     .Lw_loop
.Lend_wloop:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
