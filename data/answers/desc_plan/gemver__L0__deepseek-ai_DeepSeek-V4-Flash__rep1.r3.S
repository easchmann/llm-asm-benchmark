    .text
    .globl gemver

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    56(%rsp), %rbx      # w
    movq    64(%rsp), %r12      # x
    movq    72(%rsp), %r13      # y
    movq    80(%rsp), %r14      # z

    # Save n in r15
    movq    %rdi, %r15

    # Save alpha and beta on the stack (in red zone since we won't push more)
    subq    $16, %rsp           # alloc 16 bytes
    vmovsd  %xmm0, 0(%rsp)      # save alpha
    vmovsd  %xmm1, 8(%rsp)      # save beta

    # ------------------------------------------------------------
    # Loop 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #   rdi = i counter (row)
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    # ------------------------------------------------------------
    xorl    %edi, %edi         # i = 0
.L1_outer:
    cmpq    %r15, %rdi
    jge     .L1_done

    # Compute row pointer: A + i*n*8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r10

    # Load u1[i] and broadcast
    vmovsd  (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = u1[i]

    # Load u2[i] and broadcast
    vmovsd  (%r8,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = u2[i]

    # Vector inner loop
    xorl    %ebp, %ebp         # j = 0
    movq    %r15, %rax
    andq    $~3, %rax
    testq   %rax, %rax
    je      .L1_scalar_init

.L1_vector:
    cmpq    %rax, %rbp
    jge     .L1_scalar_init

    vmovupd (%rcx,%rbp,8), %ymm2   # v1[j..j+3]
    vmovupd (%r9,%rbp,8), %ymm3    # v2[j..j+3]

    vmulpd  %ymm0, %ymm2, %ymm4    # u1[i]*v1[j]
    vmulpd  %ymm1, %ymm3, %ymm5    # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r10,%rbp,8), %ymm5   # A[i][j]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rbp,8)

    addq    $4, %rbp
    jmp     .L1_vector

.L1_scalar_init:
    movq    %r15, %rax
    andq    $~3, %rax
    movq    %rax, %rbp

.L1_scalar:
    cmpq    %r15, %rbp
    jge     .L1_next_i

    vmovsd  (%rcx,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm4    # u1[i]*v1[j]
    vmovsd  (%r9,%rbp,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm5    # u2[i]*v2[j]
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r10,%rbp,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rbp,8)

    incq    %rbp
    jmp     .L1_scalar

.L1_next_i:
    incq    %rdi
    jmp     .L1_outer

.L1_done:

    # ------------------------------------------------------------
    # Loop 2:  x[i] += beta * sum_j A[j*n+i]*y[j]
    #   Iterate over rows of A (j), update x[i]
    # ------------------------------------------------------------
    vmovsd  8(%rsp), %xmm1          # load beta
    vbroadcastsd %xmm1, %ymm10      # broadcast beta

    xorl    %edi, %edi         # j = 0
.L2_outer:
    cmpq    %r15, %rdi
    jge     .L2_done

    # Row pointer A + j*n*8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r10

    # beta * y[j]
    vmovsd  (%r13,%rdi,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0     # beta*y[j]
    vbroadcastsd %xmm0, %ymm11

    # Vector inner loop over i
    xorl    %ebp, %ebp         # i = 0
    movq    %r15, %rax
    andq    $~3, %rax
    testq   %rax, %rax
    je      .L2_scalar_init

.L2_vector:
    cmpq    %rax, %rbp
    jge     .L2_scalar_init

    vmovupd (%r10,%rbp,8), %ymm0    # A[j][i]
    vmulpd  %ymm11, %ymm0, %ymm0    # beta*y[j]*A

    vmovupd (%r12,%rbp,8), %ymm1    # x[i]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rbp,8)

    addq    $4, %rbp
    jmp     .L2_vector

.L2_scalar_init:
    movq    %r15, %rax
    andq    $~3, %rax
    movq    %rax, %rbp

.L2_scalar:
    cmpq    %r15, %rbp
    jge     .L2_next_j

    vmovsd  (%r10,%rbp,8), %xmm2    # A[j][i]
    vmulsd  %xmm11, %xmm2, %xmm2    # beta*y[j]*A
    vmovsd  (%r12,%rbp,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rbp,8)

    incq    %rbp
    jmp     .L2_scalar

.L2_next_j:
    incq    %rdi
    jmp     .L2_outer

.L2_done:

    # ------------------------------------------------------------
    # Loop 3:  w[i] += alpha * sum_j A[i][j]*x[j]
    # ------------------------------------------------------------
    vmovsd  0(%rsp), %xmm0          # load alpha
    vbroadcastsd %xmm0, %ymm12

    xorl    %edi, %edi         # i = 0
.L3_outer:
    cmpq    %r15, %rdi
    jge     .L3_done

    # Row pointer A + i*n*8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r10

    # Initialize accumulator
    vxorps  %ymm13, %ymm13, %ymm13

    # Vector inner loop
    xorl    %ebp, %ebp         # j = 0
    movq    %r15, %rax
    andq    $~3, %rax
    testq   %rax, %rax
    je      .L3_scalar_init

.L3_vector:
    cmpq    %rax, %rbp
    jge     .L3_scalar_init

    vmovupd (%r10,%rbp,8), %ymm0    # A[i][j]
    vmovupd (%r12,%rbp,8), %ymm1    # x[j]
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm13, %ymm13

    addq    $4, %rbp
    jmp     .L3_vector

.L3_scalar_init:
    # Horizontal add of ymm13 -> xmm14
    vextractf128 $1, %ymm13, %xmm14
    vaddpd  %xmm14, %xmm13, %xmm14
    vpermilpd $1, %xmm14, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmovsd  %xmm14, -8(%rsp)    # store partial sum

    movq    %r15, %rax
    andq    $~3, %rax
    movq    %rax, %rbp

.L3_scalar:
    cmpq    %r15, %rbp
    jge     .L3_apply_alpha

    vmovsd  (%r10,%rbp,8), %xmm0
    vmovsd  (%r12,%rbp,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, -8(%rsp)

    incq    %rbp
    jmp     .L3_scalar

.L3_apply_alpha:
    vmovsd  -8(%rsp), %xmm0     # sum
    vmulsd  0(%rsp), %xmm0, %xmm0   # alpha * sum
    vmovsd  (%rbx,%rdi,8), %xmm1    # w[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)

    incq    %rdi
    jmp     .L3_outer

.L3_done:

    # Restore stack and callee-saved registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
