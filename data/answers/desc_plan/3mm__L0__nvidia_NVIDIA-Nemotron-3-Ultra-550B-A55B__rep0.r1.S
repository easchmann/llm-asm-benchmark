.text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up frame
    # ------------------------------------------------------------
    mov  %rdi, %r12       # ni
    mov  %rsi, %r13       # nj
    mov  %rdx, %r14       # nk
    mov  %rcx, %r15       # nl
    mov  %r8,  %rbx       # nm
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov  %rsp, %rbp
    sub  $128, %rsp       # Local stack: strides, vec limits, 7 base pointers

    # ------------------------------------------------------------
    # Load all arguments into stack slots
    # Stack layout relative to RBP after pushes:
    #  56(%rbp): A,  64(%rbp): B,  72(%rbp): F
    #  80(%rbp): C,  88(%rbp): D,  96(%rbp): G
    # R9 already holds E
    # ------------------------------------------------------------
    mov  56(%rbp), %rax
    mov  %rax, -56(%rbp)  # A_base
    mov  64(%rbp), %rax
    mov  %rax, -64(%rbp)  # B_base
    mov  72(%rbp), %rax
    mov  %rax, -96(%rbp)  # F_base
    mov  80(%rbp), %rax
    mov  %rax, -72(%rbp)  # C_base
    mov  88(%rbp), %rax
    mov  %rax, -80(%rbp)  # D_base
    mov  96(%rbp), %rax
    mov  %rax, -104(%rbp) # G_base
    mov  %r9, -88(%rbp)   # E_base

    # ------------------------------------------------------------
    # Pre-compute strides (in bytes) and vector loop limits
    # Strides: A_str=nk*8, B_str=nj*8, C_str=nm*8, D_str=nl*8
    # Offsets: -8=A_str, -16=B_str, -24=C_str, -32=D_str
    #          -40=nj_vec, -48=nl_vec
    # ------------------------------------------------------------
    mov  %r14, %rax       # nk
    shl  $3, %rax
    mov  %rax, -8(%rbp)   # A_stride

    mov  %r13, %rax       # nj
    shl  $3, %rax
    mov  %rax, -16(%rbp)  # B_stride = E_stride

    mov  %rbx, %rax       # nm
    shl  $3, %rax
    mov  %rax, -24(%rbp)  # C_stride

    mov  %r15, %rax       # nl
    shl  $3, %rax
    mov  %rax, -32(%rbp)  # D_stride = F_stride = G_stride

    mov  %r13, %rax       # nj
    and  $-4, %rax
    mov  %rax, -40(%rbp)  # nj_vec

    mov  %r15, %rax       # nl
    and  $-4, %rax
    mov  %rax, -48(%rbp)  # nl_vec

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # Registers:
    # R12=ni, R13=nj, R14=nk, R15=nl, RBX=nm (preserved)
    # R11 = B_row (persist across k)
    # RDX = k, RDI = i, R8 = j
    # RCX = A_row, RAX = E_row
    # R9, R10, RSI free for temps
    # ------------------------------------------------------------
    # Zero E (ni x nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -88(%rbp), %rax   # E_base -> E_row
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_zero_E_i:
    xor  %r8, %r8          # j = 0
    mov  -16(%rbp), %rsi   # E_stride
    mov  -40(%rbp), %r10   # nj_vec
.p2align 4
.L_zero_E_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_E_j_vec
.L_zero_E_j_rem:
    cmp  %r13, %r8
    jge  .L_zero_E_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_E_j_rem
.L_zero_E_i_next:
    add  %rsi, %rax        # E_row += E_stride
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_zero_E_i

    # Compute E = A * B (outer product)
    mov  -64(%rbp), %r11   # B_row = B_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p1:
    mov  -56(%rbp), %rcx   # A_row = A_base
    mov  -88(%rbp), %rax   # E_row = E_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p1:
    vbroadcastsd (%rcx, %rdx, 8), %ymm0   # A_ik
    xor  %r8, %r8          # j = 0
    mov  -40(%rbp), %r10   # nj_vec
.p2align 4
.L_j_vec_p1:
    vmovupd (%r11, %r8, 8), %ymm1         # B_kj
    vmovupd (%rax, %r8, 8), %ymm2         # E_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # E_ij += A_ik * B_kj
    vmovupd %ymm2, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_j_vec_p1
.L_j_rem_p1:
    cmp  %r13, %r8
    jge  .L_i_next_p1
    vmovsd (%r11, %r8, 8), %xmm1          # B_kj
    vmulsd %xmm0, %xmm1, %xmm1            # A_ik * B_kj
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1   # + E_ij
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p1
.L_i_next_p1:
    mov  -8(%rbp), %rsi    # A_stride
    add  %rsi, %rcx        # A_row += A_stride
    mov  -16(%rbp), %rsi   # E_stride
    add  %rsi, %rax        # E_row += E_stride
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_i_loop_p1
    mov  -16(%rbp), %rsi   # B_stride
    add  %rsi, %r11        # B_row += B_stride
    inc  %rdx
    cmp  %r14, %rdx
    jl   .L_k_loop_p1

    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl = nj x nm * nm x nl)
    # Registers:
    # R13=nj, R15=nl, RBX=nm
    # R11 = D_row (persist across k)
    # RDX = k, RDI = i, R8 = j
    # RCX = C_row, RAX = F_row
    # R9, R10, RSI free for temps
    # ------------------------------------------------------------
    # Zero F (nj x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -96(%rbp), %rax   # F_base -> F_row
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_zero_F_i:
    xor  %r8, %r8          # j = 0
    mov  -32(%rbp), %rsi   # F_stride
    mov  -48(%rbp), %r10   # nl_vec
.p2align 4
.L_zero_F_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_F_j_vec
.L_zero_F_j_rem:
    cmp  %r15, %r8
    jge  .L_zero_F_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_F_j_rem
.L_zero_F_i_next:
    add  %rsi, %rax
    inc  %rdi
    cmp  %r13, %rdi
    jl   .L_zero_F_i

    # Compute F = C * D (outer product)
    mov  -80(%rbp), %r11   # D_row = D_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p2:
    mov  -72(%rbp), %rcx   # C_row = C_base
    mov  -96(%rbp), %rax   # F_row = F_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p2:
    vbroadcastsd (%rcx, %rdx, 8), %ymm0   # C_ik
    xor  %r8, %r8          # j = 0
    mov  -48(%rbp), %r10   # nl_vec
.p2align 4
.L_j_vec_p2:
    vmovupd (%r11, %r8, 8), %ymm1         # D_kj
    vmovupd (%rax, %r8, 8), %ymm2         # F_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # F_ij += C_ik * D_kj
    vmovupd %ymm2, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_j_vec_p2
.L_j_rem_p2:
    cmp  %r15, %r8
    jge  .L_i_next_p2
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p2
.L_i_next_p2:
    mov  -24(%rbp), %rsi   # C_stride
    add  %rsi, %rcx
    mov  -32(%rbp), %rsi   # F_stride
    add  %rsi, %rax
    inc  %rdi
    cmp  %r13, %rdi
    jl   .L_i_loop_p2
    mov  -32(%rbp), %rsi   # D_stride
    add  %rsi, %r11
    inc  %rdx
    cmp  %rbx, %rdx
    jl   .L_k_loop_p2

    # ------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl = ni x nj * nj x nl)
    # Registers:
    # R12=ni, R13=nj, R15=nl
    # R11 = F_row (persist across k)
    # RDX = k, RDI = i, R8 = j
    # R9  = E_row, RAX = F_row (wait, R11 is F_row, RAX used for G_row? Let's assign:)
    # Actually we need E_row, F_row, G_row.
    # Let's use: R9 = E_row, R11 = F_row, RAX = G_row
    # RCX = G_base (for zeroing), RSI = G_row in compute? We'll use RAX for G_row.
    # ------------------------------------------------------------
    # Zero G (ni x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -104(%rbp), %rax  # G_base -> G_row
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_zero_G_i:
    xor  %r8, %r8          # j = 0
    mov  -32(%rbp), %rsi   # G_stride
    mov  -48(%rbp), %r10   # nl_vec
.p2align 4
.L_zero_G_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_G_j_vec
.L_zero_G_j_rem:
    cmp  %r15, %r8
    jge  .L_zero_G_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_G_j_rem
.L_zero_G_i_next:
    add  %rsi, %rax
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_zero_G_i

    # Compute G = E * F (outer product)
    mov  -96(%rbp), %r11   # F_row = F_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p3:
    mov  -88(%rbp), %r9    # E_row = E_base
    mov  -104(%rbp), %rax  # G_row = G_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p3:
    vbroadcastsd (%r9, %rdx, 8), %ymm0    # E_ik
    xor  %r8, %r8          # j = 0
    mov  -48(%rbp), %r10   # nl_vec
.p2align 4
.L_j_vec_p3:
    vmovupd (%r11, %r8, 8), %ymm1         # F_kj
    vmovupd (%rax, %r8, 8), %ymm2         # G_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # G_ij += E_ik * F_kj
    vmovupd %ymm2, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_j_vec_p3
.L_j_rem_p3:
    cmp  %r15, %r8
    jge  .L_i_next_p3
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p3
.L_i_next_p3:
    mov  -16(%rbp), %rsi   # E_stride
    add  %rsi, %r9
    mov  -32(%rbp), %rsi   # G_stride
    add  %rsi, %rax
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_i_loop_p3
    mov  -32(%rbp), %rsi   # F_stride
    add  %rsi, %r11
    inc  %rdx
    cmp  %r13, %rdx
    jl   .L_k_loop_p3

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    mov  %rbp, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

.size mm3, .-mm3
