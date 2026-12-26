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

    # Load register arguments into callee-saved registers
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E base

    # Load stack arguments (after 6 pushes, return address at 48(%rsp))
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %r10    # A base
    movq    64(%rsp), %r11    # B base
    # F, C, D, G will be loaded later when needed

    # ============================================================
    # First multiplication: E = A * B   (ni x nj = ni x nk * nk x nj)
    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %rcx = E row base, %rdx = A row base, %rax = B row base
    #   %r10 = A base, %r11 = B base, %r15 = E base
    #   %rbx = ni, %rbp = nj, %r12 = nk
    #   %r8 = temporary for bounds check
    # ============================================================
    xorq    %rdi, %rdi
.L_i_E:
    cmpq    %rbx, %rdi
    jge     .L_done_E

    # E_row = E + i * nj * 8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %rcx

    # Zero E row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.L_zero_E:
    cmpq    %rbp, %rsi
    jge     .L_zero_done_E
    leaq    4(%rsi), %r8
    cmpq    %rbp, %r8
    jg      .L_zero_scalar_E
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_zero_E
.L_zero_scalar_E:
    movq    $0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %rbp, %rsi
    jl      .L_zero_scalar_E
.L_zero_done_E:

    # A_row = A + i * nk * 8
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r10,%rax,8), %rdx

    xorq    %rsi, %rsi
.L_k_E:
    cmpq    %r12, %rsi
    jge     .L_done_k_E

    # Broadcast A[i*nk + k]
    vmovsd  (%rdx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row = B + k * nj * 8
    movq    %rsi, %rax
    imulq   %rbp, %rax
    leaq    (%r11,%rax,8), %rax

    xorq    %r9, %r9
.L_j_E:
    cmpq    %rbp, %r9
    jge     .L_done_j_E
    leaq    4(%r9), %r8
    cmpq    %rbp, %r8
    jg      .L_scalar_j_E
    vmovupd (%rax,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .L_j_E
.L_scalar_j_E:
    vmovsd  (%rax,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    cmpq    %rbp, %r9
    jl      .L_scalar_j_E
    jmp     .L_done_j_E
.L_done_j_E:
    incq    %rsi
    jmp     .L_k_E
.L_done_k_E:
    incq    %rdi
    jmp     .L_i_E
.L_done_E:

    # ============================================================
    # Second multiplication: F = C * D   (nj x nl = nj x nm * nm x nl)
    # Load C, D, F bases from stack
    #   %r10 = C base, %r11 = D base, %r8 = F base
    # ============================================================
    movq    80(%rsp), %r10    # C base
    movq    88(%rsp), %r11    # D base
    movq    72(%rsp), %r8     # F base

    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %rcx = F row base, %rdx = C row base, %rax = D row base
    #   %r10 = C base, %r11 = D base, %r8 = F base
    #   %rbp = nj, %r13 = nl, %r14 = nm
    #   %r12 = temporary for bounds check (nk not used in this phase)
    # ============================================================
    xorq    %rdi, %rdi
.L_i_F:
    cmpq    %rbp, %rdi
    jge     .L_done_F

    # F_row = F + i * nl * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rcx

    # Zero F row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.L_zero_F:
    cmpq    %r13, %rsi
    jge     .L_zero_done_F
    leaq    4(%rsi), %r12
    cmpq    %r13, %r12
    jg      .L_zero_scalar_F
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_zero_F
.L_zero_scalar_F:
    movq    $0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_zero_scalar_F
.L_zero_done_F:

    # C_row = C + i * nm * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r10,%rax,8), %rdx

    xorq    %rsi, %rsi
.L_k_F:
    cmpq    %r14, %rsi
    jge     .L_done_k_F

    # Broadcast C[i*nm + k]
    vmovsd  (%rdx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # D_row = D + k * nl * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %rax

    xorq    %r9, %r9
.L_j_F:
    cmpq    %r13, %r9
    jge     .L_done_j_F
    leaq    4(%r9), %r12
    cmpq    %r13, %r12
    jg      .L_scalar_j_F
    vmovupd (%rax,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .L_j_F
.L_scalar_j_F:
    vmovsd  (%rax,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_scalar_j_F
    jmp     .L_done_j_F
.L_done_j_F:
    incq    %rsi
    jmp     .L_k_F
.L_done_k_F:
    incq    %rdi
    jmp     .L_i_F
.L_done_F:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nl = ni x nj * nj x nl)
    # Load G base from stack
    #   %r10 = G base (reuse), %r15 = E base, %r8 = F base
    # ============================================================
    movq    96(%rsp), %r10    # G base

    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %rcx = G row base, %rdx = E row base, %rax = F row base
    #   %r15 = E base, %r8 = F base, %r10 = G base
    #   %rbx = ni, %rbp = nj, %r13 = nl
    #   %r12 = temporary for bounds check (nk not used in this phase)
    # ============================================================
    xorq    %rdi, %rdi
.L_i_G:
    cmpq    %rbx, %rdi
    jge     .L_done_G

    # G_row = G + i * nl * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r10,%rax,8), %rcx

    # Zero G row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.L_zero_G:
    cmpq    %r13, %rsi
    jge     .L_zero_done_G
    leaq    4(%rsi), %r12
    cmpq    %r13, %r12
    jg      .L_zero_scalar_G
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_zero_G
.L_zero_scalar_G:
    movq    $0, (%rcx,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_zero_scalar_G
.L_zero_done_G:

    # E_row = E + i * nj * 8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %rdx

    xorq    %rsi, %rsi
.L_k_G:
    cmpq    %rbp, %rsi
    jge     .L_done_k_G

    # Broadcast E[i*nj + k]
    vmovsd  (%rdx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # F_row = F + k * nl * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r8,%rax,8), %rax

    xorq    %r9, %r9
.L_j_G:
    cmpq    %r13, %r9
    jge     .L_done_j_G
    leaq    4(%r9), %r12
    cmpq    %r13, %r12
    jg      .L_scalar_j_G
    vmovupd (%rax,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .L_j_G
.L_scalar_j_G:
    vmovsd  (%rax,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_scalar_j_G
    jmp     .L_done_j_G
.L_done_j_G:
    incq    %rsi
    jmp     .L_k_G
.L_done_k_G:
    incq    %rdi
    jmp     .L_i_G
.L_done_G:

    # Epilogue: restore callee-saved registers and return
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
