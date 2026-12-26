    .globl mm2
    .text
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save all parameters to the stack
    movq    %rdi, -8(%rbp)        # ni
    movq    %rsi, -16(%rbp)       # nj
    movq    %rdx, -24(%rbp)       # nk
    movq    %rcx, -32(%rbp)       # nl
    movsd   %xmm0, -40(%rbp)      # alpha
    movsd   %xmm1, -48(%rbp)      # beta
    movq    %r8,  -56(%rbp)       # tmp
    movq    %r9,  -64(%rbp)       # A
    movq    16(%rbp), -72(%rbp)   # B
    movq    24(%rbp), -80(%rbp)   # C
    movq    32(%rbp), -88(%rbp)   # D

    # Load sizes and A pointer into callee-saved registers
    movq    -8(%rbp),  %r12       # r12 = ni
    movq    -16(%rbp), %r13       # r13 = nj
    movq    -24(%rbp), %r14       # r14 = nk
    movq    -32(%rbp), %r15       # r15 = nl
    movq    -64(%rbp), %rbx       # rbx = A

    # ================================================================
    # STEP 1: tmp = alpha * (A * B)
    #   tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # ================================================================
    movsd   -40(%rbp), %xmm1      # xmm1 = alpha

    xorq    %rdi, %rdi            # i = 0
.L1_i:
    # r8 = &A[i*nk]  (A row pointer)
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%rbx, %rcx, 8), %r8

    # r10 = &tmp[i*nj]  (tmp row pointer)
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    movq    -56(%rbp), %r10
    leaq    (%r10, %rcx, 8), %r10

    xorq    %rsi, %rsi            # j = 0
.L1_j:
    # r11 = A element pointer for inner loop
    movq    %r8, %r11

    # r9 = &B[0][j]  (B column pointer, stride = nj*8)
    movq    -72(%rbp), %r9
    leaq    (%r9, %rsi, 8), %r9

    # rcx = B column stride in bytes
    movq    %r13, %rcx
    imulq   $8, %rcx

    # --- inner dot-product loop over k ---
    xorq    %rdx, %rdx            # k = 0
    xorps   %xmm0, %xmm0          # sum = 0.0
    movq    %r14, %rax            # rax = nk (loop bound)

.L1_k:
    movsd   0(%r11), %xmm3        # A[i][k]
    movsd   0(%r9),  %xmm4        # B[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    addq    $8, %r11
    addq    %rcx, %r9
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L1_k

    # tmp[i*nj + j] = alpha * sum
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%r10, %rsi, 8)

    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L1_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L1_i

    # ================================================================
    # STEP 2: D = (tmp * C) + beta * D
    #   D[i][j] = sum_{k=0}^{nj-1} tmp[i*nj+k]*C[k*nl+j] + beta*D[i*nl+j]
    # ================================================================
    movsd   -48(%rbp), %xmm1      # xmm1 = beta

    xorq    %rdi, %rdi            # i = 0
.L2_i:
    # r10 = &tmp[i*nj]
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    movq    -56(%rbp), %r10
    leaq    (%r10, %rcx, 8), %r10

    # r11 = &D[i*nl]
    movq    %rdi, %rcx
    imulq   %r15, %rcx
    movq    -88(%rbp), %r11
    leaq    (%r11, %rcx, 8), %r11

    xorq    %rsi, %rsi            # j = 0
.L2_j:
    # r8 = tmp element pointer for inner loop
    movq    %r10, %r8

    # r9 = &C[0][j]  (C column pointer, stride = nl*8)
    movq    -80(%rbp), %r9
    leaq    (%r9, %rsi, 8), %r9

    # rcx = C column stride in bytes
    movq    %r15, %rcx
    imulq   $8, %rcx

    # --- inner dot-product loop over k ---
    xorq    %rdx, %rdx            # k = 0
    xorps   %xmm0, %xmm0          # sum = 0.0
    movq    %r13, %rax            # rax = nj (loop bound)

.L2_k:
    movsd   0(%r8),  %xmm3        # tmp[i][k]
    movsd   0(%r9),  %xmm4        # C[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    addq    $8, %r8
    addq    %rcx, %r9
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L2_k

    # D[i*nl + j] = sum + beta * D[i*nl + j]
    movsd   0(%r11, %rsi, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, 0(%r11, %rsi, 8)

    incq    %rsi
    cmpq    %r15, %rsi
    jl      .L2_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L2_i

    # Epilogue
    leave
    ret

    .size mm2, .-mm2
