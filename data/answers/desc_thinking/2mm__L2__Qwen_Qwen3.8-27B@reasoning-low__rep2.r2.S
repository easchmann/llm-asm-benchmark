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

    # Load sizes into callee-saved registers
    movq    %rdi, %r12       # r12 = ni
    movq    %rsi, %r13       # r13 = nj
    movq    %rdx, %r14       # r14 = nk
    movq    %rcx, %r15       # r15 = nl
    movq    %r9,  %rbx       # rbx = A

    # Store remaining parameters to local stack space
    movsd   %xmm0, -48(%rbp)      # alpha
    movsd   %xmm1, -56(%rbp)      # beta
    movq    %r8,  -64(%rbp)       # tmp
    movq    16(%rbp), %rax        # B (1st stack param)
    movq    %rax, -72(%rbp)
    movq    24(%rbp), %rax        # C (2nd stack param)
    movq    %rax, -80(%rbp)
    movq    32(%rbp), %rax        # D (3rd stack param)
    movq    %rax, -88(%rbp)

    # ================================================================
    # STEP 1: tmp = alpha * (A * B)
    #   tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # ================================================================
    movsd   -48(%rbp), %xmm1      # xmm1 = alpha

    xorq    %rdi, %rdi            # i = 0
.L1_i:
    # r8 = &A[i*nk]
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%rbx, %rcx, 8), %r8

    # r10 = &tmp[i*nj]
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    movq    -64(%rbp), %r10
    leaq    (%r10, %rcx, 8), %r10

    xorq    %rsi, %rsi            # j = 0
.L1_j:
    movq    %r8, %r11

    # r9 = &B[0][j]
    movq    -72(%rbp), %r9
    leaq    (%r9, %rsi, 8), %r9

    # rcx = B column stride in bytes = nj * 8
    movq    %r13, %rcx
    salq    $3, %rcx

    # --- inner dot-product loop over k ---
    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0
    movq    %r14, %rax

.L1_k:
    movsd   0(%r11), %xmm3
    movsd   0(%r9),  %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    addq    $8, %r11
    addq    %rcx, %r9
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L1_k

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
    movsd   -56(%rbp), %xmm1      # xmm1 = beta

    xorq    %rdi, %rdi
.L2_i:
    # r10 = &tmp[i*nj]
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    movq    -64(%rbp), %r10
    leaq    (%r10, %rcx, 8), %r10

    # r11 = &D[i*nl]
    movq    %rdi, %rcx
    imulq   %r15, %rcx
    movq    -88(%rbp), %r11
    leaq    (%r11, %rcx, 8), %r11

    xorq    %rsi, %rsi
.L2_j:
    movq    %r10, %r8

    # r9 = &C[0][j]
    movq    -80(%rbp), %r9
    leaq    (%r9, %rsi, 8), %r9

    # rcx = C column stride in bytes = nl * 8
    movq    %r15, %rcx
    salq    $3, %rcx

    xorq    %rdx, %rdx
    xorps   %xmm0, %xmm0
    movq    %r13, %rax

.L2_k:
    movsd   0(%r8),  %xmm3
    movsd   0(%r9),  %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    addq    $8, %r8
    addq    %rcx, %r9
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L2_k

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

    # Epilogue - restore all callee-saved registers
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
