.globl mm3
.type mm3, @function

.text
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save sizes
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl
    movq    %r8,  %r10          # r10 = nm
    movq    %r9,  %r11          # r11 = E

    # Save stack-based args to dedicated local space (0(%rsp)..40(%rsp))
    movq    16(%rbp),  0(%rsp)  # A
    movq    24(%rbp),  8(%rsp)  # B
    movq    32(%rbp), 16(%rsp)  # F
    movq    40(%rbp), 24(%rsp)  # C
    movq    48(%rbp), 32(%rsp)  # D
    movq    56(%rbp), 40(%rsp)  # G

    # ============ Matmul 1: E = A * B ============
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A: ni x nk (stride nk), B: nk x nj (stride nj), E: ni x nj (stride nj)

    movq    %r13, %rdi
    shlq    $3, %rdi              # rdi = nj * 8 (B column stride)

    xorq    %rax, %rax            # i = 0
    jmp     .L1_i_test
.L1_i_body:
    # rdx = &A[i][0]
    movq    0(%rsp), %rdx
    movq    %rax, %rcx
    imulq   %r14, %rcx            # rcx = i * nk
    shlq    $3, %rcx
    addq    %rcx, %rdx

    xorq    %rbx, %rbx            # j = 0
    jmp     .L1_j_test
.L1_j_body:
    # rsi = &B[0][j]
    movq    8(%rsp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx            # k = 0
    jmp     .L1_k_test
.L1_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
.L1_k_test:
    cmpq    %r14, %rcx
    jl      .L1_k_body

    # Store E[i*nj + j]
    movq    %r11, %r8
    movq    %rax, %rcx
    imulq   %r13, %rcx            # rcx = i * nj
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
.L1_j_test:
    cmpq    %r13, %rbx
    jl      .L1_j_body

    incq    %rax
.L1_i_test:
    cmpq    %r12, %rax
    jl      .L1_i_body

    # ============ Matmul 2: F = C * D ============
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # C: nj x nm (stride nm), D: nm x nl (stride nl), F: nj x nl (stride nl)

    movq    %r15, %rdi
    shlq    $3, %rdi              # rdi = nl * 8 (D column stride)

    xorq    %rax, %rax            # i = 0
    jmp     .L2_i_test
.L2_i_body:
    # rdx = &C[i][0]
    movq    24(%rsp), %rdx
    movq    %rax, %rcx
    imulq   %r10, %rcx            # rcx = i * nm
    shlq    $3, %rcx
    addq    %rcx, %rdx

    xorq    %rbx, %rbx            # j = 0
    jmp     .L2_j_test
.L2_j_body:
    # rsi = &D[0][j]
    movq    32(%rsp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx            # k = 0
    jmp     .L2_k_test
.L2_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
.L2_k_test:
    cmpq    %r10, %rcx
    jl      .L2_k_body

    # Store F[i*nl + j]
    movq    16(%rsp), %r8         # F pointer
    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = i * nl
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
.L2_j_test:
    cmpq    %r15, %rbx
    jl      .L2_j_body

    incq    %rax
.L2_i_test:
    cmpq    %r13, %rax            # loop over nj rows
    jl      .L2_i_body

    # ============ Matmul 3: G = E * F ============
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # E: ni x nj (stride nj), F: nj x nl (stride nl), G: ni x nl (stride nl)

    movq    %r15, %rdi
    shlq    $3, %rdi              # rdi = nl * 8 (F column stride)

    xorq    %rax, %rax            # i = 0
    jmp     .L3_i_test
.L3_i_body:
    # rdx = &E[i][0]
    movq    %r11, %rdx
    movq    %rax, %rcx
    imulq   %r13, %rcx            # rcx = i * nj
    shlq    $3, %rcx
    addq    %rcx, %rdx

    xorq    %rbx, %rbx            # j = 0
    jmp     .L3_j_test
.L3_j_body:
    # rsi = &F[0][j]
    movq    16(%rsp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx            # k = 0
    jmp     .L3_k_test
.L3_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
.L3_k_test:
    cmpq    %r13, %rcx            # loop over nj
    jl      .L3_k_body

    # Store G[i*nl + j]
    movq    40(%rsp), %r8         # G pointer
    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = i * nl
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
.L3_j_test:
    cmpq    %r15, %rbx
    jl      .L3_j_body

    incq    %rax
.L3_i_test:
    cmpq    %r12, %rax
    jl      .L3_i_body

    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
