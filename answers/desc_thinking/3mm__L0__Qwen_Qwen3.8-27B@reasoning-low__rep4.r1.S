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
    pushq   %r10
    pushq   %r11

    # Save sizes to callee-saved registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl
    movq    %r8,  %r10      # r10 = nm
    movq    %r9,  %r11      # r11 = E

    # Save stack-based args to local variables (via temp register)
    movq    16(%rbp), %rax
    movq    %rax, -8(%rbp)     # A
    movq    24(%rbp), %rax
    movq    %rax, -16(%rbp)    # B
    movq    32(%rbp), %rax
    movq    %rax, -24(%rbp)    # F
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)    # C
    movq    48(%rbp), %rax
    movq    %rax, -40(%rbp)    # D
    movq    56(%rbp), %rax
    movq    %rax, -48(%rbp)    # G

    # ============================================================
    # Matmul 1: E = A * B
    # E(i,j) = sum_k A(i,k) * B(k,j)
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ============================================================
    movq    %r13, %rdi
    shlq    $3, %rdi             # rdi = nj*8 (stride for B columns)

    xorq    %rax, %rax           # i = 0
    jmp     L1_i_test
L1_i_body:
    # A row pointer: A + i*nk*8
    movq    -8(%rbp), %rdx
    movq    %rax, %rcx
    imulq   %r14, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rdx           # rdx = &A[i][0]

    xorq    %rbx, %rbx           # j = 0
    jmp     L1_j_test
L1_j_body:
    # B column pointer: B + j*8
    movq    -16(%rbp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi           # rsi = &B[0][j]

    xorpd   %xmm0, %xmm0         # acc = 0.0
    xorq    %rcx, %rcx           # k = 0
    jmp     L1_k_test
L1_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
L1_k_test:
    cmpq    %r14, %rcx
    jl      L1_k_body

    # Store E[i*nj + j] = acc
    movq    %r11, %r8
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
L1_j_test:
    cmpq    %r13, %rbx
    jl      L1_j_body
L1_next_i:
    incq    %rax
L1_i_test:
    cmpq    %r12, %rax
    jl      L1_i_body

    # ============================================================
    # Matmul 2: F = C * D
    # F(i,j) = sum_k C(i,k) * D(k,j)
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ============================================================
    movq    %r15, %rdi
    shlq    $3, %rdi             # rdi = nl*8 (stride for D columns)

    xorq    %rax, %rax           # i = 0
    jmp     L2_i_test
L2_i_body:
    # C row pointer: C + i*nm*8
    movq    -32(%rbp), %rdx
    movq    %rax, %rcx
    imulq   %r10, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rdx           # rdx = &C[i][0]

    xorq    %rbx, %rbx           # j = 0
    jmp     L2_j_test
L2_j_body:
    # D column pointer: D + j*8
    movq    -40(%rbp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi           # rsi = &D[0][j]

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx           # k = 0
    jmp     L2_k_test
L2_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
L2_k_test:
    cmpq    %r10, %rcx
    jl      L2_k_body

    # Store F[i*nl + j] = acc
    movq    -24(%rbp), %r8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
L2_j_test:
    cmpq    %r15, %rbx
    jl      L2_j_body
L2_next_i:
    incq    %rax
L2_i_test:
    cmpq    %r13, %rax
    jl      L2_i_body

    # ============================================================
    # Matmul 3: G = E * F
    # G(i,j) = sum_k E(i,k) * F(k,j)
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ============================================================
    movq    %r15, %rdi
    shlq    $3, %rdi             # rdi = nl*8 (stride for F columns)

    xorq    %rax, %rax           # i = 0
    jmp     L3_i_test
L3_i_body:
    # E row pointer: E + i*nj*8
    movq    %r11, %rdx
    movq    %rax, %rcx
    imulq   %r13, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rdx           # rdx = &E[i][0]

    xorq    %rbx, %rbx           # j = 0
    jmp     L3_j_test
L3_j_body:
    # F column pointer: F + j*8
    movq    -24(%rbp), %rsi
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rsi           # rsi = &F[0][j]

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx           # k = 0
    jmp     L3_k_test
L3_k_body:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    %rdi, %rsi
    incq    %rcx
L3_k_test:
    cmpq    %r13, %rcx
    jl      L3_k_body

    # Store G[i*nl + j] = acc
    movq    -48(%rbp), %r8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %r8
    movsd   %xmm0, (%r8)

    incq    %rbx
L3_j_test:
    cmpq    %r15, %rbx
    jl      L3_j_body
L3_next_i:
    incq    %rax
L3_i_test:
    cmpq    %r12, %rax
    jl      L3_i_body

    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
