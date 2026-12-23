    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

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

    movq    %rdi, %r10            # n
    movq    %rsi, %r11            # A
    movq    %rdx, %r12            # u1
    movq    %rcx, %r13            # v1
    movq    %r8,  %r14            # u2
    movq    %r9,  %r15            # v2

    # Save alpha and beta
    vmovsd  %xmm0, 0(%rsp)
    vmovsd  %xmm1, 8(%rsp)

    # Load pointers from stack
    movq    16(%rbp), %rbx        # w
    movq    24(%rbp), %rcx        # x
    movq    32(%rbp), %rdx        # y
    movq    40(%rbp), %rsi        # z

    # Save pointers we need later
    movq    %rbx, 16(%rsp)        # save w
    movq    %rcx, 24(%rsp)        # save x
    movq    %rdx, 32(%rsp)        # save y
    movq    %rsi, 40(%rsp)        # save z

    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r8, %r8              # i = 0
.L1_loop_i:
    cmpq    %r10, %r8
    jge     .L2_start

    movq    %r8, %r9
    imulq   %r10, %r9             # i*n
    leaq    (%r11,%r9,8), %rax    # row pointer for A

    vbroadcastsd (%r12,%r8,8), %ymm0   # u1[i]
    vbroadcastsd (%r14,%r8,8), %ymm1   # u2[i]

    xorq    %rcx, %rcx            # j = 0
.L1_loop_j:
    cmpq    %r10, %rcx
    jge     .L1_next_i

    vmovupd (%rax,%rcx,8), %ymm2       # A[i*n+j]
    vmovupd (%r13,%rcx,8), %ymm3       # v1[j]
    vmovupd (%r15,%rcx,8), %ymm4       # v2[j]

    vmulpd  %ymm0, %ymm3, %ymm5
    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5

    vmovupd %ymm5, (%rax,%rcx,8)

    addq    $4, %rcx
    cmpq    %r10, %rcx
    jl      .L1_loop_j

    # Handle remainder (if n not multiple of 4)
    movq    %r10, %rdi
    andq    $3, %rdi              # remainder = n % 4
    testq   %rdi, %rdi
    jz      .L1_next_i

    subq    $4, %rcx
.L1_loop_j_rem:
    cmpq    %r10, %rcx
    jge     .L1_next_i

    vmovsd  (%rax,%rcx,8), %xmm2
    vmovsd  (%r13,%rcx,8), %xmm3
    vmovsd  (%r15,%rcx,8), %xmm4

    vmulpd  %xmm0, %xmm3, %xmm5
    vmulpd  %xmm1, %xmm4, %xmm6
    vaddpd  %xmm5, %xmm6, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm5

    vmovsd  %xmm5, (%rax,%rcx,8)

    incq    %rcx
    jmp     .L1_loop_j_rem

.L1_next_i:
    incq    %r8
    jmp     .L1_loop_i

.L2_start:
    # Step 2: x[i] += beta * sum_j (A[j*n+i] * y[j])
    vbroadcastsd 8(%rsp), %ymm7   # beta

    xorq    %r8, %r8              # i = 0
.L2_loop_i:
    cmpq    %r10, %r8
    jge     .L3_start

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    xorq    %rcx, %rcx            # j = 0
.L2_loop_j:
    cmpq    %r10, %rcx
    jge     .L2_end_j

    # offset = j*n + i
    movq    %rcx, %rdx
    imulq   %r10, %rdx
    addq    %r8, %rdx

    vmovupd (%r11,%rdx,8), %ymm1   # A[j*n+i]
    movq    32(%rsp), %rsi         # y
    vmovupd (%rsi,%rcx,8), %ymm2   # y[j]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    cmpq    %r10, %rcx
    jl      .L2_loop_j

    # Handle remainder
    movq    %r10, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    jz      .L2_end_j

    subq    $4, %rcx
.L2_loop_j_rem:
    cmpq    %r10, %rcx
    jge     .L2_end_j

    movq    %rcx, %rdx
    imulq   %r10, %rdx
    addq    %r8, %rdx

    vmovsd  (%r11,%rdx,8), %xmm1
    movq    32(%rsp), %rsi
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .L2_loop_j_rem

.L2_end_j:
    vmulpd  %ymm7, %ymm0, %ymm0
    movq    24(%rsp), %rdx        # x
    vmovupd (%rdx,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    incq    %r8
    jmp     .L2_loop_i

.L3_start:
    # Step 3: x[i] += z[i]
    movq    24(%rsp), %rdx        # x
    movq    40(%rsp), %rsi        # z
    xorq    %r8, %r8
.L3_loop_i:
    cmpq    %r10, %r8
    jge     .L4_start

    vmovupd (%rdx,%r8,8), %ymm0
    vmovupd (%rsi,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    cmpq    %r10, %r8
    jl      .L3_loop_i

    # Handle remainder
    movq    %r10, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    jz      .L4_start

    subq    $4, %r8
.L3_loop_i_rem:
    cmpq    %r10, %r8
    jge     .L4_start

    vmovsd  (%rdx,%r8,8), %xmm0
    vmovsd  (%rsi,%r8,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    jmp     .L3_loop_i_rem

.L4_start:
    # Step 4: w[i] += alpha * sum_j (A[i*n+j] * x[j])
    vbroadcastsd 0(%rsp), %ymm6   # alpha

    movq    16(%rsp), %rbx        # w
    movq    24(%rsp), %rcx        # x

    xorq    %r8, %r8              # i = 0
.L4_loop_i:
    cmpq    %r10, %r8
    jge     .L_done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    movq    %r8, %r9
    imulq   %r10, %r9             # i*n
    leaq    (%r11,%r9,8), %rax    # row pointer

    xorq    %rdx, %rdx            # j = 0
.L4_loop_j:
    cmpq    %r10, %rdx
    jge     .L4_end_j

    vmovupd (%rax,%rdx,8), %ymm1    # A[i*n+j]
    vmovupd (%rcx,%rdx,8), %ymm2   # x[j]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdx
    cmpq    %r10, %rdx
    jl      .L4_loop_j

    # Handle remainder
    movq    %r10, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    jz      .L4_end_j

    subq    $4, %rdx
.L4_loop_j_rem:
    cmpq    %r10, %rdx
    jge     .L4_end_j

    vmovsd  (%rax,%rdx,8), %xmm1
    vmovsd  (%rcx,%rdx,8), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L4_loop_j_rem

.L4_end_j:
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd (%rbx,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rbx,%r8,8)

    incq    %r8
    jmp     .L4_loop_i

.L_done:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
