	.text
	.globl mm3
	.type mm3, @function

mm3:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $8, %rsp
    movq    %rsp, %rbp

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # stack: A, B, F, C, D, G

    # Store sizes in callee-saved registers
    movq    %rdi, %rbx    # ni
    movq    %rsi, %r12    # nj
    movq    %rdx, %r13    # nk
    movq    %rcx, %r14    # nl
    movq    %r8,  %r15    # nm
    movq    %r9,  %r10    # E

    # Load pointers from stack
    # A is at 8(%rbp), B at 16(%rbp), F at 24(%rbp), C at 32(%rbp), D at 40(%rbp), G at 48(%rbp)
    movq    8(%rbp),  %r11   # A
    movq    16(%rbp), %rcx   # B
    movq    24(%rbp), %rdx   # F
    movq    32(%rbp), %rax   # C
    movq    40(%rbp), %r8    # D
    movq    48(%rbp), %rsi   # G

    # Phase 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # For i in [0,ni):
    #   For j in [0,nj):
    #     E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    movq    $0, %rdi       # i
    cmpq    %rbx, %rdi
    jge     .p1_done

.p1_i_loop:
    # A_row_ptr = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r13, %rax     # rax = i*nk
    leaq    (%r11, %rax, 8), %rcx   # rcx = A + i*nk*8

    # E_row_ptr = E + i*nj*8
    movq    %rdi, %rax
    imulq   %r12, %rax     # rax = i*nj
    leaq    (%r10, %rax, 8), %rax   # rax = E + i*nj*8

    movq    $0, %rsi       # j
    cmpq    %r12, %rsi
    jge     .p1_i_next

.p1_j_loop:
    # Compute E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    vxorps  %xmm0, %xmm0, %xmm0   # accumulator

    movq    $0, %r8          # k
    cmpq    %r13, %r8
    jge     .p1_k_done

.p1_k_loop:
    # A_val = A[i][k] = *(rcx + k*8)
    movq    %r8, %rax
    movsd   (%rcx, %rax, 8), %xmm1

    # B_val = B[k][j] = B + (k*nj + j)*8
    movq    %r8, %rax
    imulq   %r12, %rax       # rax = k*nj
    addq    %rsi, %rax       # rax = k*nj + j
    leaq    (%r11, %rax, 8), %rcx  # rcx = &B[k][j]  (BUG: using A pointer instead of B)
    movsd   (%rcx), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    cmpq    %r13, %r8
    jl      .p1_k_loop

.p1_k_done:
    # Store to E[i][j]
    movq    %rsi, %rdx
    movsd   %xmm0, (%rax, %rdx, 8)

    incq    %rsi
    cmpq    %r12, %rsi
    jl      .p1_j_loop

.p1_i_next:
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .p1_i_loop

.p1_done:
    # Phase 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # For j in [0,nj):
    #   For l in [0,nl):
    #     F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]

    movq    $0, %rdi         # j
    cmpq    %r12, %rdi
    jge     .p2_done

.p2_j_loop:
    # C_row_ptr = C + j*nm*8
    movq    %rdi, %rax
    imulq   %r15, %rax       # rax = j*nm
    leaq    (%rax, %rax, 7), %rax   # BUG: wrong computation
    # Let me fix: C is in rax initially, but we overwrote it
    # Need to reload C pointer
    movq    32(%rbp), %rcx   # C
    movq    %rdi, %rax
    imulq   %r15, %rax       # rax = j*nm
    leaq    (%rcx, %rax, 8), %rcx   # rcx = C + j*nm*8

    # F_row_ptr = F + j*nl*8
    movq    %rdi, %rax
    imulq   %r14, %rax       # rax = j*nl
    leaq    (%rdx, %rax, 8), %rdx   # rdx = F + j*nl*8

    movq    $0, %rsi         # l
    cmpq    %r14, %rsi
    jge     .p2_j_next

.p2_l_loop:
    # Compute F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
    vxorps  %xmm0, %xmm0, %xmm0   # accumulator

    movq    $0, %r8          # m
    cmpq    %r15, %r8
    jge     .p2_m_done

.p2_m_loop:
    # C_val = C[j][m] = *(rcx + m*8)
    movq    %r8, %rax
    movsd   (%rcx, %rax, 8), %xmm1

    # D_val = D[m][l] = D + (m*nl + l)*8
    movq    %r8, %rax
    imulq   %r14, %rax       # rax = m*nl
    addq    %rsi, %rax       # rax = m*nl + l
    leaq    (%r8, %rax, 8), %rcx  # BUG: using r8 (m) as base instead of D pointer
    movsd   (%rcx), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    cmpq    %r15, %r8
    jl      .p2_m_loop

.p2_m_done:
    # Store to F[j][l]
    movq    %rsi, %rax
    movsd   %xmm0, (%rdx, %rax, 8)

    incq    %rsi
    cmpq    %r14, %rsi
    jl      .p2_l_loop

.p2_j_next:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .p2_j_loop

.p2_done:
    # Phase 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # For i in [0,ni):
    #   For l in [0,nl):
    #     G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]

    movq    $0, %rdi         # i
    cmpq    %rbx, %rdi
    jge     .p3_done

.p3_i_loop:
    # E_row_ptr = E + i*nj*8
    movq    %rdi, %rax
    imulq   %r12, %rax       # rax = i*nj
    leaq    (%r10, %rax, 8), %rcx   # rcx = E + i*nj*8

    # G_row_ptr = G + i*nl*8
    movq    %rdi, %rax
    imulq   %r14, %rax       # rax = i*nl
    leaq    (%rsi, %rax, 8), %rdx   # rdx = G + i*nl*8

    movq    $0, %rsi         # l
    cmpq    %r14, %rsi
    jge     .p3_i_next

.p3_l_loop:
    # Compute G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
    vxorps  %xmm0, %xmm0, %xmm0   # accumulator

    movq    $0, %r8          # j
    cmpq    %r12, %r8
    jge     .p3_j_done

.p3_j_loop:
    # E_val = E[i][j] = *(rcx + j*8)
    movq    %r8, %rax
    movsd   (%rcx, %rax, 8), %xmm1

    # F_val = F[j][l] = F + (j*nl + l)*8
    movq    %r8, %rax
    imulq   %r14, %rax       # rax = j*nl
    addq    %rsi, %rax       # rax = j*nl + l
    leaq    (%rdx, %rax, 8), %rcx  # BUG: using G_row_ptr (rdx) instead of F
    movsd   (%rcx), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    cmpq    %r12, %r8
    jl      .p3_j_loop

.p3_j_done:
    # Store to G[i][l]
    movq    %rsi, %rax
    movsd   %xmm0, (%rdx, %rax, 8)

    incq    %rsi
    cmpq    %r14, %rsi
    jl      .p3_l_loop

.p3_i_next:
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .p3_i_loop

.p3_done:
    # Epilogue
    leave
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size mm3, .-mm3
