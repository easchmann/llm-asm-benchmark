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

    # Save parameters to local variables
    movq    %rdi, -8(%rbp)       # ni
    movq    %rsi, -16(%rbp)      # nj
    movq    %rdx, -24(%rbp)      # nk
    movq    %rcx, -32(%rbp)      # nl
    movq    %r8,  -40(%rbp)      # nm
    movq    %r9,  -48(%rbp)      # E
    movq    16(%rbp), -56(%rbp)  # A
    movq    24(%rbp), -64(%rbp)  # B
    movq    32(%rbp), -72(%rbp)  # F
    movq    40(%rbp), -80(%rbp)  # C
    movq    48(%rbp), -88(%rbp)  # D
    movq    56(%rbp), -96(%rbp)  # G

    # Load sizes into callee-saved registers
    movq    -8(%rbp),  %r12      # ni
    movq    -16(%rbp), %r13      # nj
    movq    -24(%rbp), %r14      # nk
    movq    -32(%rbp), %r15      # nl
    movq    -40(%rbp), %r10      # nm

    # ============================================================
    # Matmul 1: E = A * B
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ============================================================

    # B column stride in bytes = nj * 8
    movq    %r13, %rdi
    shlq    $3, %rdi             # rdi = nj * 8

    xorq    %rax, %rax           # i = 0
    jmp     L1_i_test
L1_i_body:
    xorq    %rbx, %rbx           # j = 0
    jmp     L1_j_test
L1_j_body:
    xorpd   %xmm0, %xmm0         # acc = 0.0

    # A_ptr = A + i * nk * 8
    movq    -56(%rbp), %rdx      # rdx = A
    movq    %rax, %r11           # r11 = i
    imulq   %r14, %r11           # r11 = i * nk
    shlq    $3, %r11             # r11 = i * nk * 8
    addq    %r11, %rdx           # rdx = A + i*nk*8

    # B_ptr = B + j * 8
    movq    -64(%rbp), %rsi      # rsi = B
    movq    %rbx, %r11           # r11 = j
    shlq    $3, %r11             # r11 = j * 8
    addq    %r11, %rsi           # rsi = B + j*8

    # Inner loop: k = 0 to nk-1
    xorq    %rcx, %rcx
    jmp     L1_k_test
L1_k_body:
    movsd   (%rdx), %xmm1        # xmm1 = A[i][k]
    mulsd   (%rsi), %xmm1        # xmm1 = A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0         # acc += A[i][k] * B[k][j]
    addq    $8, %rdx             # advance A pointer
    addq    %rdi, %rsi           # advance B pointer
    incq    %rcx
L1_k_test:
    cmpq    %r14, %rcx
    jl      L1_k_body

    # Store E[i][j] = acc  at E + (i*nj + j) * 8
    movq    -48(%rbp), %r11      # r11 = E
    movq    %rax, %r8            # r8 = i
    imulq   %r13, %r8            # r8 = i * nj
    addq    %rbx, %r8            # r8 = i*nj + j
    shlq    $3, %r8              # r8 = (i*nj + j) * 8
    addq    %r8, %r11            # r11 = &E[i][j]
    movsd   %xmm0, (%r11)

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
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ============================================================

    # D column stride in bytes = nl * 8
    movq    %r15, %rdi
    shlq    $3, %rdi             # rdi = nl * 8

    xorq    %rax, %rax           # i = 0
    jmp     L2_i_test
L2_i_body:
    xorq    %rbx, %rbx           # j = 0
    jmp     L2_j_test
L2_j_body:
    xorpd   %xmm0, %xmm0         # acc = 0.0

    # C_ptr = C + i * nm * 8
    movq    -80(%rbp), %rdx      # rdx = C
    movq    %rax, %r11           # r11 = i
    imulq   %r10, %r11           # r11 = i * nm
    shlq    $3, %r11             # r11 = i * nm * 8
    addq    %r11, %rdx           # rdx = C + i*nm*8

    # D_ptr = D + j * 8
    movq    -88(%rbp), %rsi      # rsi = D
    movq    %rbx, %r11           # r11 = j
    shlq    $3, %r11             # r11 = j * 8
    addq    %r11, %rsi           # rsi = D + j*8

    # Inner loop: k = 0 to nm-1
    xorq    %rcx, %rcx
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

    # Store F[i][j] = acc  at F + (i*nl + j) * 8
    movq    -72(%rbp), %r11      # r11 = F
    movq    %rax, %r8            # r8 = i
    imulq   %r15, %r8            # r8 = i * nl
    addq    %rbx, %r8            # r8 = i*nl + j
    shlq    $3, %r8              # r8 = (i*nl + j) * 8
    addq    %r8, %r11            # r11 = &F[i][j]
    movsd   %xmm0, (%r11)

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
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ============================================================

    # F column stride in bytes = nl * 8
    movq    %r15, %rdi
    shlq    $3, %rdi             # rdi = nl * 8

    xorq    %rax, %rax           # i = 0
    jmp     L3_i_test
L3_i_body:
    xorq    %rbx, %rbx           # j = 0
    jmp     L3_j_test
L3_j_body:
    xorpd   %xmm0, %xmm0         # acc = 0.0

    # E_ptr = E + i * nj * 8
    movq    -48(%rbp), %rdx      # rdx = E
    movq    %rax, %r11           # r11 = i
    imulq   %r13, %r11           # r11 = i * nj
    shlq    $3, %r11             # r11 = i * nj * 8
    addq    %r11, %rdx           # rdx = E + i*nj*8

    # F_ptr = F + j * 8
    movq    -72(%rbp), %rsi      # rsi = F
    movq    %rbx, %r11           # r11 = j
    shlq    $3, %r11             # r11 = j * 8
    addq    %r11, %rsi           # rsi = F + j*8

    # Inner loop: k = 0 to nj-1
    xorq    %rcx, %rcx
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

    # Store G[i][j] = acc  at G + (i*nl + j) * 8
    movq    -96(%rbp), %r11      # r11 = G
    movq    %rax, %r8            # r8 = i
    imulq   %r15, %r8            # r8 = i * nl
    addq    %rbx, %r8            # r8 = i*nl + j
    shlq    $3, %r8              # r8 = (i*nl + j) * 8
    addq    %r8, %r11            # r11 = &G[i][j]
    movsd   %xmm0, (%r11)

    incq    %rbx
L3_j_test:
    cmpq    %r15, %rbx
    jl      L3_j_body
L3_next_i:
    incq    %rax
L3_i_test:
    cmpq    %r12, %rax
    jl      L3_i_body

    # ===== Epilogue =====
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
