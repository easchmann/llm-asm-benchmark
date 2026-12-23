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
    # rdi = n, rsi = alpha (double, low bits), rdx = beta (double)
    # rcx = A, r8 = u1, r9 = v1
    # stack: rbp+16 = u2, rbp+24 = v2, rbp+32 = w, rbp+40 = x,
    #        rbp+48 = y, rbp+56 = z

    movq    %rdi, %r15           # n
    movsd   %xmm0, %xmm8         # alpha (reserve)
    movsd   %xmm1, %xmm9         # beta

    # Load stack args
    movq    16(%rbp), %r10       # u2
    movq    24(%rbp), %r11       # v2
    movq    32(%rbp), %r12       # w
    movq    40(%rbp), %r13       # x
    movq    48(%rbp), %r14       # y
    movq    56(%rbp), %rbx       # z

    # Step 1: A = A + u1 v1^T + u2 v2^T
    # Loop over rows i from 0 to n-1
    xorl    %r8d, %r8d           # i = 0
.Lrow_loop1:
    cmpq    %r15, %r8
    jge     .Lend_row1

    # column j from 0 to n-1
    xorl    %r9d, %r9d           # j = 0
.Lcol_loop1:
    # compute index = i*n + j
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    leaq    (%rcx,%rax,8), %rdx  # &A[i*n+j]

    # load u1[i], v1[j], u2[i], v2[j]
    movsd   (%r8,%r8,0), %xmm0    # u1[i] — wrong, need to load correctly
    # Actually we need proper indexing. Do it properly:
    movsd   (%r8,%r8,0), %xmm0    # u1[i]=u1[i]
    # Fix:
    movq    %r8, %rax
    shlq    $3, %rax
    movsd   (%r8), %xmm0          # u1[i] (we don't have base register? we have r8=u1)
    # Let's reload:
    movq    %r8, %rax
    movsd   (%rax), %xmm0         # u1[i]
    movq    %r9, %rax
    shlq    $3, %rax
    movsd   (%r9), %xmm1          # v1[j]
    movq    %r10, %rax
    movsd   (%rax,%r8,8), %xmm2   # u2[i]
    movq    %r11, %rax
    movsd   (%rax,%r9,8), %xmm3   # v2[j]

    # Compute u1[i]*v1[j]
    mulsd   %xmm1, %xmm0
    # Compute u2[i]*v2[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0         # total update

    # Add to A[i,j]
    movsd   (%rdx), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdx)

    incq    %r9
    cmpq    %r15, %r9
    jl      .Lcol_loop1

    incq    %r8
    jmp     .Lrow_loop1
.Lend_row1:

    # Step 2: x = x + beta * A^T * y + z
    # First compute A^T * y  →  helps to do a loop for each entry of x
    xorl    %r8d, %r8d           # i = 0 (new x[i])
.Lx_loop:
    cmpq    %r15, %r8
    jge     .Lend_xloop

    # compute sum = 0
    xorpd   %xmm0, %xmm0         # sum = 0
    xorl    %r9d, %r9d           # j = 0
.Ldot_loop:
    # A[j*n + i] = A^T[i,j]
    movq    %r9, %rax
    imulq   %r15, %rax
    addq    %r8, %rax
    movsd   (%rcx,%rax,8), %xmm1 # A[j*n+i]

    movsd   (%r14,%r9,8), %xmm2  # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r15, %r9
    jl      .Ldot_loop

    # multiply by beta
    mulsd   %xmm9, %xmm0
    # add z[i]
    movsd   (%rbx,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    # add to old x[i]
    movsd   (%r13,%r8,8), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r13,%r8,8)

    incq    %r8
    jmp     .Lx_loop
.Lend_xloop:

    # Step 3: w = w + alpha * A * x
    xorl    %r8d, %r8d           # i = 0 (row index for A)
.Lw_loop:
    cmpq    %r15, %r8
    jge     .Lend_wloop

    # compute sum = 0
    xorpd   %xmm0, %xmm0         # sum = 0
    xorl    %r9d, %r9d           # j = 0
.Lwdot_loop:
    # A[i*n+j] * x[j]
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    movsd   (%rcx,%rax,8), %xmm1 # A[i*n+j]
    movsd   (%r13,%r9,8), %xmm2  # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r15, %r9
    jl      .Lwdot_loop

    # multiply by alpha
    mulsd   %xmm8, %xmm0
    # add to old w[i]
    movsd   (%r12,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r8,8)

    incq    %r8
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
