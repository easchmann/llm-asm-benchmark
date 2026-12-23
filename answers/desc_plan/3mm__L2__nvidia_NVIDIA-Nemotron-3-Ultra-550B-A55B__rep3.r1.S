.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move size arguments to callee-saved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm

    # E pointer (6th argument) to RDI
    movq    %r9, %rdi         # E base

    # Load stack arguments (after 6 pushes, original stack args at 56(%rsp) onwards)
    movq    56(%rsp), %rsi    # A
    movq    64(%rsp), %rdx    # B
    movq    72(%rsp), %rcx    # F
    movq    80(%rsp), %r8     # C
    movq    88(%rsp), %r9     # D
    movq    96(%rsp), %r10    # G

    # Allocate spill space (32 bytes) and save C, D, G, and E base
    subq    $32, %rsp
    movq    %rdi, 24(%rsp)    # save E base
    movq    %r8,  (%rsp)      # spill C
    movq    %r9,  8(%rsp)     # spill D
    movq    %r10, 16(%rsp)    # spill G

    # F base to callee-saved RBP
    movq    %rcx, %rbp        # F base

    # ============================================================
    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   R12 = ni, R13 = nj, R14 = nk
    #   RSI = A_row (initially A), RDI = E_row (initially E)
    #   RDX = B_base (constant)
    #   R9  = stride_B = stride_E = nj*8
    #   R8  = vec_limit_nj = nj & -4
    #   R10 = B_row (running)
    #   RAX = i, RCX = k, R11 = j

    leaq    (,%r13,8), %r9        # R9 = nj * 8
    movq    %r13, %r8
    andq    $-4, %r8              # R8 = nj & -4 (vector limit)

    xorq    %rax, %rax            # i = 0
.L_i_loop1:
    # Zero E_row (length nj)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11            # j = 0
.L_zero_E_vec:
    cmpq    %r8, %r11
    jge     .L_zero_E_scalar
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .L_zero_E_vec
.L_zero_E_scalar:
    cmpq    %r13, %r11
    jge     .L_k_loop1_start
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .L_zero_E_scalar

.L_k_loop1_start:
    xorq    %rcx, %rcx            # k = 0
    movq    %rdx, %r10            # B_row = B_base
.L_k_loop1:
    # Load a = A_row[k] and broadcast
    vmovsd  (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm0

    # Vectorized j loop
    xorq    %r11, %r11            # j = 0
.L_j_loop1_vec:
    cmpq    %r8, %r11
    jge     .L_j_loop1_scalar
    vmovupd (%r10,%r11,8), %ymm1      # B_row[j]
    vmovupd (%rdi,%r11,8), %ymm2      # E_row[j]
    vmulpd  %ymm0, %ymm1, %ymm3       # a * B_row[j]
    vaddpd  %ymm3, %ymm2, %ymm2       # E_row[j] += a * B_row[j]
    vmovupd %ymm2, (%rdi,%r11,8)      # store
    addq    $4, %r11
    jmp     .L_j_loop1_vec
.L_j_loop1_scalar:
    cmpq    %r13, %r11
    jge     .L_j_loop1_end
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rdi,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%r11,8)
    incq    %r11
    jmp     .L_j_loop1_scalar
.L_j_loop1_end:
    # Next k: increment B_row by stride_B (nj*8)
    addq    %r9, %r10
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .L_k_loop1

    # Next i: advance A_row by nk*8, E_row by nj*8
    leaq    (%rsi,%r14,8), %rsi   # A_row += nk*8
    leaq    (%rdi,%r13,8), %rdi   # E_row += nj*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_i_loop1

    # ============================================================
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Reload C and D from stack
    movq    (%rsp), %rsi          # C base
    movq    8(%rsp), %rdx         # D base
    # F base in %rbp

    # Registers:
    #   R13 = nj, RBX = nm, R15 = nl
    #   RSI = C_row, RDI = F_row, RDX = D_base
    #   R9  = stride_D = stride_F = nl*8
    #   R8  = vec_limit_nl = nl & -4
    #   R10 = D_row (running)
    #   RAX = j, RCX = m, R11 = l

    leaq    (,%r15,8), %r9        # R9 = nl * 8
    movq    %r15, %r8
    andq    $-4, %r8              # R8 = nl & -4

    # Initialize F_row pointer from saved F base
    movq    %rbp, %rdi            # F_row = F base

    xorq    %rax, %rax            # j = 0
.L_j_loop2:
    # Zero F_row (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11            # l = 0
.L_zero_F_vec:
    cmpq    %r8, %r11
    jge     .L_zero_F_scalar
    vmovupd %ymm0, (%rdi,%r11,8)
    addq    $4, %r11
    jmp     .L_zero_F_vec
.L_zero_F_scalar:
    cmpq    %r15, %r11
    jge     .L_m_loop2_start
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r11,8)
    incq    %r11
    jmp     .L_zero_F_scalar

.L_m_loop2_start:
    xorq    %rcx, %rcx            # m = 0
    movq    %rdx, %r10            # D_row = D_base
.L_m_loop2:
    # Load c = C_row[m] and broadcast
    vmovsd  (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm0

    # Vectorized l loop
    xorq    %r11, %r11            # l = 0
.L_l_loop2_vec:
    cmpq    %r8, %r11
    jge     .L_l_loop2_scalar
    vmovupd (%r10,%r11,8), %ymm1      # D_row[l]
    vmovupd (%rdi,%r11,8), %ymm2      # F_row[l]
    vmulpd  %ymm0, %ymm1, %ymm3       # c * D_row[l]
    vaddpd  %ymm3, %ymm2, %ymm2       # F_row[l] += c * D_row[l]
    vmovupd %ymm2, (%rdi,%r11,8)      # store
    addq    $4, %r11
    jmp     .L_l_loop2_vec
.L_l_loop2_scalar:
    cmpq    %r15, %r11
    jge     .L_l_loop2_end
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rdi,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%r11,8)
    incq    %r11
    jmp     .L_l_loop2_scalar
.L_l_loop2_end:
    # Next m: increment D_row by stride_D (nl*8)
    addq    %r9, %r10
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_m_loop2

    # Next j: advance C_row by nm*8, F_row by nl*8
    leaq    (%rsi,%rbx,8), %rsi   # C_row += nm*8
    addq    %r9, %rdi             # F_row += nl*8
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_j_loop2

    # ============================================================
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Reload E base and G base from stack
    movq    24(%rsp), %rdi        # E base -> E_row
    movq    16(%rsp), %r10        # G base -> G_row
    # F base in %rbp

    # Registers:
    #   R12 = ni, R13 = nj, R15 = nl
    #   RDI = E_row, R10 = G_row, RBP = F_base
    #   R9  = stride_F = stride_G = nl*8 (already)
    #   R8  = vec_limit_nl = nl & -4 (already)
    #   RDX = stride_E = nj*8
    #   RSI = F_row (running)
    #   RAX = i, RCX = j, R11 = l

    leaq    (,%r13,8), %rdx       # RDX = nj * 8 (stride_E)

    xorq    %rax, %rax            # i = 0
.L_i_loop3:
    # Zero G_row (length nl)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11            # l = 0
.L_zero_G_vec:
    cmpq    %r8, %r11
    jge     .L_zero_G_scalar
    vmovupd %ymm0, (%r10,%r11,8)
    addq    $4, %r11
    jmp     .L_zero_G_vec
.L_zero_G_scalar:
    cmpq    %r15, %r11
    jge     .L_j_loop3_start
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .L_zero_G_scalar

.L_j_loop3_start:
    xorq    %rcx, %rcx            # j = 0
    movq    %rbp, %rsi            # F_row = F_base
.L_j_loop3:
    # Load e = E_row[j] and broadcast
    vmovsd  (%rdi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm0

    # Vectorized l loop
    xorq    %r11, %r11            # l = 0
.L_l_loop3_vec:
    cmpq    %r8, %r11
    jge     .L_l_loop3_scalar
    vmovupd (%rsi,%r11,8), %ymm1      # F_row[l]
    vmovupd (%r10,%r11,8), %ymm2      # G_row[l]
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_row[l]
    vaddpd  %ymm3, %ymm2, %ymm2       # G_row[l] += e * F_row[l]
    vmovupd %ymm2, (%r10,%r11,8)      # store
    addq    $4, %r11
    jmp     .L_l_loop3_vec
.L_l_loop3_scalar:
    cmpq    %r15, %r11
    jge     .L_l_loop3_end
    vmovsd  (%rsi,%r11,8), %xmm1
    vmovsd  (%r10,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r11,8)
    incq    %r11
    jmp     .L_l_loop3_scalar
.L_l_loop3_end:
    # Next j: increment F_row by stride_F (nl*8)
    addq    %r9, %rsi
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L_j_loop3

    # Next i: advance E_row by stride_E (nj*8), G_row by stride_G (nl*8)
    addq    %rdx, %rdi            # E_row += nj*8
    addq    %r9, %r10             # G_row += nl*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_i_loop3

    # ============================================================
    # Epilogue
    # ============================================================
    addq    $32, %rsp             # remove spill space
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
