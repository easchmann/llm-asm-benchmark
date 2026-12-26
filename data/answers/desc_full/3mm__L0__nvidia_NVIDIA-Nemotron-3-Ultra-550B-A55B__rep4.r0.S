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
    movq    %r9,  %r15        # E

    # Load stack arguments (after 6 pushes, return address at 48(%rsp))
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rax    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %rdx    # D
    movq    96(%rsp), %r8     # G

    # ============================================================
    # First multiplication: E = A * B   (ni x nj = ni x nk * nk x nj)
    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %rcx = E row base, %rdx = A row base, %rax = B row base
    #   %r10 = A base (constant), %r11 = B base (constant), %r15 = E base
    #   %rbx = ni, %rbp = nj, %r12 = nk
    # ============================================================
    xorq    %rdi, %rdi
.L_i_E:
    cmpq    %rbx, %rdi
    jge     .L_done_E

    # E row base = E + i * nj * 8
    leaq    (%r15,%rdi,8), %rcx
    imulq   %rbp, %rcx
    # Zero E row
    xorq    %rsi, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_E:
    cmpq    %rbp, %rsi
    jge     .L_zero_done_E
    leaq    4(%rsi), %r10
    cmpq    %rbp, %r10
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

    # A row base = A + i * nk * 8
    leaq    (%r10,%rdi,8), %rdx
    imulq   %r12, %rdx
    xorq    %rsi, %rsi
.L_k_E:
    cmpq    %r12, %rsi
    jge     .L_done_k_E

    # Broadcast A[i*nk + k]
    vmovsd  (%rdx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B row base = B + k * nj * 8
    leaq    (%r11,%rsi,8), %rax
    imulq   %rbp, %rax
    xorq    %r9, %r9
.L_j_E:
    cmpq    %rbp, %r9
    jge     .L_done_j_E
    leaq    4(%r9), %r10
    cmpq    %rbp, %r10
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
.L_done_j_E:
    incq    %rsi
    jmp     .L_k_E
.L_done_k_E:
    incq    %rdi
    jmp     .L_i_E
.L_done_E:

    # ============================================================
    # Second multiplication: F = C * D   (nj x nl = nj x nm * nm x nl)
    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %r10 = F base (constant), %rcx = C base, %rdx = D base
    #   %r11 = F row base, %rax = C row base, %r10 reused for D row base
    #   %rbp = nj, %r13 = nl, %r14 = nm
    # ============================================================
    movq    %rax, %r10        # save F base in %r10
    xorq    %rdi, %rdi
.L_i_F:
    cmpq    %rbp, %rdi
    jge     .L_done_F

    # F row base = F + i * nl * 8
    leaq    (%r10,%rdi,8), %r11
    imulq   %r13, %r11
    # Zero F row
    xorq    %rsi, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_F:
    cmpq    %r13, %rsi
    jge     .L_zero_done_F
    leaq    4(%rsi), %rax
    cmpq    %r13, %rax
    jg      .L_zero_scalar_F
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .L_zero_F
.L_zero_scalar_F:
    movq    $0, (%r11,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_zero_scalar_F
.L_zero_done_F:

    # C row base = C + i * nm * 8
    leaq    (%rcx,%rdi,8), %rax
    imulq   %r14, %rax
    xorq    %rsi, %rsi
.L_k_F:
    cmpq    %r14, %rsi
    jge     .L_done_k_F

    # Broadcast C[i*nm + k]
    vmovsd  (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # D row base = D + k * nl * 8
    leaq    (%rdx,%rsi,8), %r10
    imulq   %r13, %r10
    xorq    %r9, %r9
.L_j_F:
    cmpq    %r13, %r9
    jge     .L_done_j_F
    leaq    4(%r9), %rax
    cmpq    %r13, %rax
    jg      .L_scalar_j_F
    vmovupd (%r10,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r11,%r9,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .L_j_F
.L_scalar_j_F:
    vmovsd  (%r10,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_scalar_j_F
.L_done_j_F:
    incq    %rsi
    jmp     .L_k_F
.L_done_k_F:
    incq    %rdi
    jmp     .L_i_F
.L_done_F:

    # ============================================================
    # Third multiplication: G = E * F   (ni x nl = ni x nj * nj x nl)
    # Registers:
    #   %rdi = i, %rsi = k, %r9 = j
    #   %r8 = G base, %r15 = E base, %r10 = F base
    #   %r11 = G row base, %rax = E row base, %rcx = F row base
    #   %rbx = ni, %rbp = nj, %r13 = nl
    # ============================================================
    movq    %r8, %r11         # save G base in %r11
    xorq    %rdi, %rdi
.L_i_G:
    cmpq    %rbx, %rdi
    jge     .L_done_G

    # G row base = G + i * nl * 8
    leaq    (%r11,%rdi,8), %r12
    imulq   %r13, %r12
    # Zero G row
    xorq    %rsi, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_G:
    cmpq    %r13, %rsi
    jge     .L_zero_done_G
    leaq    4(%rsi), %rax
    cmpq    %r13, %rax
    jg      .L_zero_scalar_G
    vmovupd %ymm0, (%r12,%rsi,8)
    addq    $4, %rsi
    jmp     .L_zero_G
.L_zero_scalar_G:
    movq    $0, (%r12,%rsi,8)
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_zero_scalar_G
.L_zero_done_G:

    # E row base = E + i * nj * 8
    leaq    (%r15,%rdi,8), %rax
    imulq   %rbp, %rax
    xorq    %rsi, %rsi
.L_k_G:
    cmpq    %rbp, %rsi
    jge     .L_done_k_G

    # Broadcast E[i*nj + k]
    vmovsd  (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # F row base = F + k * nl * 8
    leaq    (%r10,%rsi,8), %rcx
    imulq   %r13, %rcx
    xorq    %r9, %r9
.L_j_G:
    cmpq    %r13, %r9
    jge     .L_done_j_G
    leaq    4(%r9), %rax
    cmpq    %r13, %rax
    jg      .L_scalar_j_G
    vmovupd (%rcx,%r9,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r12,%r9,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r9,8)
    addq    $4, %r9
    jmp     .L_j_G
.L_scalar_j_G:
    vmovsd  (%rcx,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r12,%r9,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_scalar_j_G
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
