.section .text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move register arguments (first 6) to callee-saved registers
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E

    # Load stack arguments (7th..12th) into caller-saved registers
    movq    56(%rsp), %rdi    # A
    movq    64(%rsp), %rsi    # B
    movq    72(%rsp), %rdx    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %r8     # D
    movq    96(%rsp), %r9     # G

    # ============================================================
    # First multiplication: E = A * B   (A: ni×nk, B: nk×nj, E: ni×nj)
    # ============================================================
    vxorpd  %ymm0, %ymm0, %ymm0          # zero vector
    xorq    %rax, %rax                   # i = 0
.L_i_loop_E:
    cmpq    %rbx, %rax
    jge     .L_i_loop_E_end

    # E_row_base = E + i * nj * 8
    movq    %rax, %r11
    imulq   %rbp, %r11
    leaq    (%r15,%r11,8), %r11

    # Zero row E[i]
    xorq    %r10, %r10
.L_zero_row_E:
    cmpq    %rbp, %r10
    jge     .L_zero_row_E_end
    leaq    4(%r10), %r9
    cmpq    %rbp, %r9
    jg      .L_zero_row_E_scalar
    vmovupd %ymm0, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .L_zero_row_E
.L_zero_row_E_scalar:
    vmovsd  %xmm0, (%r11,%r10,8)
    incq    %r10
    jmp     .L_zero_row_E
.L_zero_row_E_end:

    # A_row_base = A + i * nk * 8
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rdi,%rcx,8), %rcx

    # k loop
    xorq    %r10, %r10
.L_k_loop_E:
    cmpq    %r12, %r10
    jge     .L_k_loop_E_end

    # Broadcast A[i][k]
    vmovsd  (%rcx,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B_row_base = B + k * nj * 8
    movq    %r10, %rdx
    imulq   %rbp, %rdx
    leaq    (%rsi,%rdx,8), %rdx

    # j loop (vectorized by 4)
    xorq    %r8, %r8
.L_j_loop_E_vec:
    cmpq    %rbp, %r8
    jge     .L_j_loop_E_vec_end
    leaq    4(%r8), %r9
    cmpq    %rbp, %r9
    jg      .L_j_loop_E_scalar

    vmovupd (%rdx,%r8,8), %ymm2
    vmovupd (%r11,%r8,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11,%r8,8)

    addq    $4, %r8
    jmp     .L_j_loop_E_vec
.L_j_loop_E_vec_end:
    cmpq    %rbp, %r8
    jge     .L_j_loop_E_end
.L_j_loop_E_scalar:
    vmovsd  (%rdx,%r8,8), %xmm2
    vmovsd  (%r11,%r8,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r8,8)
    incq    %r8
    cmpq    %rbp, %r8
    jl      .L_j_loop_E_scalar
.L_j_loop_E_end:

    incq    %r10
    jmp     .L_k_loop_E
.L_k_loop_E_end:

    incq    %rax
    jmp     .L_i_loop_E
.L_i_loop_E_end:

    # ============================================================
    # Second multiplication: F = C * D   (C: nj×nm, D: nm×nl, F: nj×nl)
    # Reload pointers clobbered in first multiplication
    # ============================================================
    movq    72(%rsp), %rdx    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %r8     # D
    movq    96(%rsp), %r9     # G (preserve for later)

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax                   # i = 0
.L_i_loop_F:
    cmpq    %rbp, %rax
    jge     .L_i_loop_F_end

    # F_row_base = F + i * nl * 8
    movq    %rax, %r11
    imulq   %r13, %r11
    leaq    (%rdx,%r11,8), %r11

    # Zero row F[i]
    xorq    %r10, %r10
.L_zero_row_F:
    cmpq    %r13, %r10
    jge     .L_zero_row_F_end
    leaq    4(%r10), %r9
    cmpq    %r13, %r9
    jg      .L_zero_row_F_scalar
    vmovupd %ymm0, (%r11,%r10,8)
    addq    $4, %r10
    jmp     .L_zero_row_F
.L_zero_row_F_scalar:
    vmovsd  %xmm0, (%r11,%r10,8)
    incq    %r10
    jmp     .L_zero_row_F
.L_zero_row_F_end:

    # C_row_base = C + i * nm * 8
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    (%rcx,%rdi,8), %rdi

    # k loop
    xorq    %r10, %r10
.L_k_loop_F:
    cmpq    %r14, %r10
    jge     .L_k_loop_F_end

    # Broadcast C[i][k]
    vmovsd  (%rdi,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # D_row_base = D + k * nl * 8
    movq    %r10, %rsi
    imulq   %r13, %rsi
    leaq    (%r8,%rsi,8), %rsi

    # j loop
    xorq    %r9, %r9
.L_j_loop_F_vec:
    cmpq    %r13, %r9
    jge     .L_j_loop_F_vec_end
    leaq    4(%r9), %r12
    cmpq    %r13, %r12
    jg      .L_j_loop_F_scalar

    vmovupd (%rsi,%r9,8), %ymm2
    vmovupd (%r11,%r9,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .L_j_loop_F_vec
.L_j_loop_F_vec_end:
    cmpq    %r13, %r9
    jge     .L_j_loop_F_end
.L_j_loop_F_scalar:
    vmovsd  (%rsi,%r9,8), %xmm2
    vmovsd  (%r11,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r9,8)
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_j_loop_F_scalar
.L_j_loop_F_end:

    incq    %r10
    jmp     .L_k_loop_F
.L_k_loop_F_end:

    incq    %rax
    jmp     .L_i_loop_F
.L_i_loop_F_end:

    # ============================================================
    # Third multiplication: G = E * F   (E: ni×nj, F: nj×nl, G: ni×nl)
    # Reload G pointer (clobbered in second multiplication)
    # ============================================================
    movq    96(%rsp), %r9     # G

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax                   # i = 0
.L_i_loop_G:
    cmpq    %rbx, %rax
    jge     .L_i_loop_G_end

    # G_row_base = G + i * nl * 8
    movq    %rax, %r11
    imulq   %r13, %r11
    leaq    (%r9,%r11,8), %r11

    # Zero row G[i]
    xorq    %r8, %r8
.L_zero_row_G:
    cmpq    %r13, %r8
    jge     .L_zero_row_G_end
    leaq    4(%r8), %r12
    cmpq    %r13, %r12
    jg      .L_zero_row_G_scalar
    vmovupd %ymm0, (%r11,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_row_G
.L_zero_row_G_scalar:
    vmovsd  %xmm0, (%r11,%r8,8)
    incq    %r8
    jmp     .L_zero_row_G
.L_zero_row_G_end:

    # E_row_base = E + i * nj * 8
    movq    %rax, %rdi
    imulq   %rbp, %rdi
    leaq    (%r15,%rdi,8), %rdi

    # k loop
    xorq    %r10, %r10
.L_k_loop_G:
    cmpq    %rbp, %r10
    jge     .L_k_loop_G_end

    # Broadcast E[i][k]
    vmovsd  (%rdi,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # F_row_base = F + k * nl * 8
    movq    %r10, %rsi
    imulq   %r13, %rsi
    leaq    (%rdx,%rsi,8), %rsi

    # j loop
    xorq    %r8, %r8
.L_j_loop_G_vec:
    cmpq    %r13, %r8
    jge     .L_j_loop_G_vec_end
    leaq    4(%r8), %r12
    cmpq    %r13, %r12
    jg      .L_j_loop_G_scalar

    vmovupd (%rsi,%r8,8), %ymm2
    vmovupd (%r11,%r8,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11,%r8,8)

    addq    $4, %r8
    jmp     .L_j_loop_G_vec
.L_j_loop_G_vec_end:
    cmpq    %r13, %r8
    jge     .L_j_loop_G_end
.L_j_loop_G_scalar:
    vmovsd  (%rsi,%r8,8), %xmm2
    vmovsd  (%r11,%r8,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%r8,8)
    incq    %r8
    cmpq    %r13, %r8
    jl      .L_j_loop_G_scalar
.L_j_loop_G_end:

    incq    %r10
    jmp     .L_k_loop_G
.L_k_loop_G_end:

    incq    %rax
    jmp     .L_i_loop_G
.L_i_loop_G_end:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
