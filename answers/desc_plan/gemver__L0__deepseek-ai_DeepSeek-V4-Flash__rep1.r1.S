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
    movq    8(%rsp), %rbx      # w
    movq    16(%rsp), %r12     # x
    movq    24(%rsp), %r13     # y
    movq    32(%rsp), %r14     # z

    # Save n in r15
    movq    %rdi, %r15

    # Store alpha and beta in callee-saved XMM registers (we'll keep in xmm8, xmm9)
    vmovsd  %xmm0, %xmm8, %xmm8
    vmovsd  %xmm1, %xmm9, %xmm9

    # ------------------------------------------------------------
    # Loop 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #   rdi = i counter (row)
    #   rsi = A pointer
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    # ------------------------------------------------------------
    xorl    %edi, %edi         # i = 0
.L1_outer:
    cmpq    %r15, %rdi
    jge     .L1_done

    # Compute row pointer: A + i*n
    movq    %rdi, %rax
    imulq   %r15, %rax         # i*n
    leaq    (%rsi,%rax,8), %r10   # A_row = A + i*n*8

    # Load u1[i], u2[i] and broadcast
    vmovsd  (%rdx,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = u1[i] broadcast

    vmovsd  (%r8,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = u2[i] broadcast

    # Inner loop over j (vectorized)
    xorl    %ebp, %ebp         # j = 0
    movq    %r15, %rax
    andq    $~3, %rax          # n rounded down to multiple of 4 => vector count
    testq   %rax, %rax
    je      .L1_scalar_init

.L1_vector:
    cmpq    %rax, %rbp
    jge     .L1_scalar_init

    # Load v1[j..j+3]
    vmovupd (%rcx,%rbp,8), %ymm2
    # Load v2[j..j+3]
    vmovupd (%r9,%rbp,8), %ymm3

    # tmp = u1[i]*v1[j]
    vmulpd  %ymm0, %ymm2, %ymm4
    # tmp += u2[i]*v2[j]
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # Load A[i*n + j]
    vmovupd (%r10,%rbp,8), %ymm5
    # A[i][j] += tmp
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rbp,8)

    addq    $4, %rbp
    jmp     .L1_vector

.L1_scalar_init:
    # Scalar tail for j = n - (n%4) .. n-1
    movq    %r15, %rax
    andq    $~3, %rax          # vector_end
    movq    %rax, %rbp         # j = vector_end

.L1_scalar:
    cmpq    %r15, %rbp
    jge     .L1_next_i

    # scalar: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    vmovsd  (%rcx,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm4

    vmovsd  (%r9,%rbp,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm5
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
    #   Equivalent to: for j in rows of A, for i in cols: x[i] += beta*A[j][i]*y[j]
    #   rdi = j counter (row of A)
    #   rsi = A
    #   r13 = y
    #   r12 = x
    #   beta is in xmm9
    # ------------------------------------------------------------
    vbroadcastsd %xmm9, %ymm10   # broadcast beta to all lanes

    xorl    %edi, %edi         # j = 0
.L2_outer:
    cmpq    %r15, %rdi
    jge     .L2_done

    # Compute row pointer: A + j*n
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r10  # A_row = A + j*n*8

    # Load y[j] and compute beta * y[j]
    vmovsd  (%r13,%rdi,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0   # beta * y[j]
    vbroadcastsd %xmm0, %ymm11    # broadcast for vector multiplication

    # Inner loop over i (vectorized)
    xorl    %ebp, %ebp         # i = 0
    movq    %r15, %rax
    andq    $~3, %rax
    testq   %rax, %rax
    je      .L2_scalar_init

.L2_vector:
    cmpq    %rax, %rbp
    jge     .L2_scalar_init

    # Load A_row[i..i+3]
    vmovupd (%r10,%rbp,8), %ymm0
    # Multiply by beta*y[j]
    vmulpd  %ymm11, %ymm0, %ymm0

    # Load x[i..i+3]
    vmovupd (%r12,%rbp,8), %ymm1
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

    # scalar: x[i] += beta * A[j*n+i] * y[j]
    vmovsd  (%r10,%rbp,8), %xmm0
    vmulsd  %xmm0, %xmm11, %xmm0   # beta*y[j] * A
    vmovsd  (%r12,%rbp,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r12,%rbp,8)

    incq    %rbp
    jmp     .L2_scalar

.L2_next_j:
    incq    %rdi
    jmp     .L2_outer

.L2_done:

    # ------------------------------------------------------------
    # Loop 3:  w[i] += alpha * sum_j A[i][j]*x[j]
    #   rdi = i counter (row)
    #   rsi = A
    #   r12 = x
    #   rbx = w
    #   alpha in xmm8
    # ------------------------------------------------------------
    vbroadcastsd %xmm8, %ymm12   # broadcast alpha to all lanes

    xorl    %edi, %edi         # i = 0
.L3_outer:
    cmpq    %r15, %rdi
    jge     .L3_done

    # Compute row pointer: A + i*n
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %r10  # A_row = A + i*n*8

    # Initialize vector accumulator to zero
    vxorps  %ymm13, %ymm13, %ymm13   # accumulator (will hold partial sums)

    # Inner loop over j (vectorized)
    xorl    %ebp, %ebp         # j = 0
    movq    %r15, %rax
    andq    $~3, %rax
    testq   %rax, %rax
    je      .L3_scalar_init

.L3_vector:
    cmpq    %rax, %rbp
    jge     .L3_scalar_init

    # Load A_row[j..j+3]
    vmovupd (%r10,%rbp,8), %ymm0
    # Load x[j..j+3]
    vmovupd (%r12,%rbp,8), %ymm1

    # Compute A*x and accumulate
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm13, %ymm13

    addq    $4, %rbp
    jmp     .L3_vector

.L3_scalar_init:
    # Horizontal add of ymm13 (4 partial sums) -> scalar
    vextractf128 $1, %ymm13, %xmm14
    vaddpd  %xmm14, %xmm13, %xmm14
    vpermilpd $1, %xmm14, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm14
    vmovsd  %xmm14, -8(%rsp)   # temp store

    movq    %r15, %rax
    andq    $~3, %rax
    movq    %rax, %rbp

.L3_scalar:
    cmpq    %r15, %rbp
    jge     .L3_apply_alpha

    # scalar: sum += A[i][j] * x[j]
    vmovsd  (%r10,%rbp,8), %xmm0
    vmovsd  (%r12,%rbp,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, -8(%rsp)

    incq    %rbp
    jmp     .L3_scalar

.L3_apply_alpha:
    # Load sum from temp, multiply by alpha, add to w[i]
    vmovsd  -8(%rsp), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  (%rbx,%rdi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)

    incq    %rdi
    jmp     .L3_outer

.L3_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
