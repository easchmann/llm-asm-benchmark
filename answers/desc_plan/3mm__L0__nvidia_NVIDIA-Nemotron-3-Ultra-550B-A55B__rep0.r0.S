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
    sub  $80, %rsp        # Local stack: 4 strides + nj_vec + 4 spill slots

    # ------------------------------------------------------------
    # Load stack arguments (A, B, F, C, D, G)
    # Stack layout relative to RBP after pushes:
    #  56(%rbp): A,  64(%rbp): B,  72(%rbp): F
    #  80(%rbp): C,  88(%rbp): D,  96(%rbp): G
    # R9 already holds E
    # ------------------------------------------------------------
    mov  56(%rbp), %r10   # A
    mov  64(%rbp), %r11   # B
    mov  72(%rbp), %rax   # F
    mov  80(%rbp), %rcx   # C
    mov  88(%rbp), %rdx   # D
    mov  96(%rbp), %rsi   # G

    # ------------------------------------------------------------
    # Pre-compute strides (in bytes) and vector loop limits
    # Strides: A_str=nk*8, B_str=nj*8, C_str=nm*8, D_str=nl*8
    # Offsets: -8=A_str, -16=B_str, -24=C_str, -32=D_str
    #          -40=nj_vec, -56..-80 spill slots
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

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # Preserve F, C, D, G in spill slots
    # ------------------------------------------------------------
    mov  %rax, -56(%rbp)  # spill F
    mov  %rcx, -64(%rbp)  # spill C
    mov  %rdx, -72(%rbp)  # spill D
    mov  %rsi, -80(%rbp)  # spill G

    # Registers for Phase 1:
    # R12=ni, R13=nj, R14=nk, R15=nl (preserved)
    # R10=A_base, R11=B_base, R9=E_base
    # RCX=A_base (saved), RSI=B_base (saved), RAX=E_row, RDX=stride temp
    # RBP=k, RDI=i, R8=j, R15=nj_vec (clobbered, nl in R15 preserved? No, R15=nl needed later. Use stack nj_vec)
    # Actually R15 holds nl, needed in Phase 2/3. nj_vec in -40(%rbp).

    # Save A_base, B_base for k-loop re-initialization
    mov  %r10, %rcx       # RCX = A_base
    mov  %r11, %rsi       # RSI = B_base

    # ---- Zero E (ni x nj) ----
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %r9, %rax        # E_row = E_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_zero_E_i:
    xor  %r8, %r8         # j = 0
    mov  -16(%rbp), %rdx  # E_stride
    mov  -40(%rbp), %rsi  # nj_vec
.p2align 4
.L_zero_E_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %rsi, %r8
    jl   .L_zero_E_j_vec
.L_zero_E_j_rem:
    cmp  %r13, %r8
    jge  .L_zero_E_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_E_j_rem
.L_zero_E_i_next:
    add  %rdx, %rax       # E_row += E_stride
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_zero_E_i

    # ---- Compute E = A * B (outer product) ----
    mov  %rsi, %r11       # B_row = B_base
    xor  %rbp, %rbp       # k = 0
.p2align 4
.L_k_loop_p1:
    mov  %rcx, %r10       # A_row = A_base
    mov  %r9, %rax        # E_row = E_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_i_loop_p1:
    vbroadcastsd (%r10, %rbp, 8), %ymm0   # A_ik
    xor  %r8, %r8         # j = 0
    mov  -40(%rbp), %rsi  # nj_vec
.p2align 4
.L_j_vec_p1:
    vmovupd (%r11, %r8, 8), %ymm1         # B_kj
    vmovupd (%rax, %r8, 8), %ymm2         # E_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # E_ij += A_ik * B_kj
    vmovupd %ymm2, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %rsi, %r8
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
    mov  -8(%rbp), %rdx   # A_stride
    add  %rdx, %r10       # A_row += A_stride
    mov  -16(%rbp), %rdx  # E_stride
    add  %rdx, %rax       # E_row += E_stride
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_i_loop_p1
    mov  -16(%rbp), %rdx  # B_stride
    add  %rdx, %r11       # B_row += B_stride
    inc  %rbp
    cmp  %r14, %rbp
    jl   .L_k_loop_p1

    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl = nj x nm * nm x nl)
    # Load C, D, F from spills. Spill A, B, E, G.
    # ------------------------------------------------------------
    mov  -64(%rbp), %rcx  # C_base
    mov  -72(%rbp), %rdx  # D_base
    mov  -56(%rbp), %rax  # F_base

    mov  %r10, -56(%rbp)  # spill A_base
    mov  %r11, -64(%rbp)  # spill B_base
    mov  %r9,  -72(%rbp)  # spill E_base
    # G_base already in -80(%rbp)

    # Registers for Phase 2:
    # R13=nj, R15=nl, RBX=nm
    # RCX=C_base, RDX=D_base, RAX=F_base
    # R10=C_base (saved), R11=D_base (saved), R9=F_base (saved)
    # R14 = nl_vec (compute now)
    mov  %r15, %r14
    and  $-4, %r14        # R14 = nl_vec

    mov  %rcx, %r10       # R10 = C_base
    mov  %rdx, %r11       # R11 = D_base
    mov  %rax, %r9        # R9  = F_base

    # ---- Zero F (nj x nl) ----
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %r9, %rax        # F_row = F_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_zero_F_i:
    xor  %r8, %r8         # j = 0
    mov  -32(%rbp), %rdx  # F_stride
.p2align 4
.L_zero_F_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r14, %r8
    jl   .L_zero_F_j_vec
.L_zero_F_j_rem:
    cmp  %r15, %r8
    jge  .L_zero_F_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_F_j_rem
.L_zero_F_i_next:
    add  %rdx, %rax
    inc  %rdi
    cmp  %r13, %rdi
    jl   .L_zero_F_i

    # ---- Compute F = C * D (outer product) ----
    mov  %r11, %rdx       # D_row = D_base
    xor  %rbp, %rbp       # k = 0
.p2align 4
.L_k_loop_p2:
    mov  %r10, %rcx       # C_row = C_base
    mov  %r9, %rax        # F_row = F_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_i_loop_p2:
    vbroadcastsd (%rcx, %rbp, 8), %ymm0   # C_ik
    xor  %r8, %r8         # j = 0
.p2align 4
.L_j_vec_p2:
    vmovupd (%rdx, %r8, 8), %ymm1         # D_kj
    vmovupd (%rax, %r8, 8), %ymm2         # F_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # F_ij += C_ik * D_kj
    vmovupd %ymm2, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r14, %r8
    jl   .L_j_vec_p2
.L_j_rem_p2:
    cmp  %r15, %r8
    jge  .L_i_next_p2
    vmovsd (%rdx, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p2
.L_i_next_p2:
    mov  -24(%rbp), %rsi  # C_stride
    add  %rsi, %rcx
    mov  -32(%rbp), %rsi  # F_stride
    add  %rsi, %rax
    inc  %rdi
    cmp  %r13, %rdi
    jl   .L_i_loop_p2
    mov  -32(%rbp), %rsi  # D_stride
    add  %rsi, %rdx
    inc  %rbp
    cmp  %rbx, %rbp
    jl   .L_k_loop_p2

    # ------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl = ni x nj * nj x nl)
    # Load E, G from spills. F_base in R9.
    # ------------------------------------------------------------
    mov  -72(%rbp), %r10  # E_base
    mov  %r9, %r11        # F_base (preserved in R9 from Phase 2)
    mov  -80(%rbp), %rcx  # G_base

    # R14 = nl_vec (preserved from Phase 2)
    # Registers:
    # R12=ni, R13=nj, R15=nl
    # R10=E_base, R11=F_base, RCX=G_base
    # R9=E_row, RAX=F_row, RSI=G_row
    # RBP=k, RDI=i, R8=j

    mov  %r10, %r9        # E_row = E_base
    mov  %r11, %rax       # F_row = F_base
    mov  %rcx, %rsi       # G_row = G_base

    # ---- Zero G (ni x nl) ----
    vxorpd %ymm0, %ymm0, %ymm0
    mov  %rcx, %rsi       # G_row = G_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_zero_G_i:
    xor  %r8, %r8         # j = 0
    mov  -32(%rbp), %rdx  # G_stride
.p2align 4
.L_zero_G_j_vec:
    vmovupd %ymm0, (%rsi, %r8, 8)
    add  $4, %r8
    cmp  %r14, %r8
    jl   .L_zero_G_j_vec
.L_zero_G_j_rem:
    cmp  %r15, %r8
    jge  .L_zero_G_i_next
    vmovsd %xmm0, (%rsi, %r8, 8)
    inc  %r8
    jmp  .L_zero_G_j_rem
.L_zero_G_i_next:
    add  %rdx, %rsi
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_zero_G_i

    # ---- Compute G = E * F (outer product) ----
    mov  %r11, %rax       # F_row = F_base
    xor  %rbp, %rbp       # k = 0
.p2align 4
.L_k_loop_p3:
    mov  %r10, %r9        # E_row = E_base
    mov  %rcx, %rsi       # G_row = G_base
    xor  %rdi, %rdi       # i = 0
.p2align 4
.L_i_loop_p3:
    vbroadcastsd (%r9, %rbp, 8), %ymm0    # E_ik
    xor  %r8, %r8         # j = 0
.p2align 4
.L_j_vec_p3:
    vmovupd (%rax, %r8, 8), %ymm1         # F_kj
    vmovupd (%rsi, %r8, 8), %ymm2         # G_ij
    vfmadd231pd %ymm0, %ymm1, %ymm2       # G_ij += E_ik * F_kj
    vmovupd %ymm2, (%rsi, %r8, 8)
    add  $4, %r8
    cmp  %r14, %r8
    jl   .L_j_vec_p3
.L_j_rem_p3:
    cmp  %r15, %r8
    jge  .L_i_next_p3
    vmovsd (%rax, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rsi, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p3
.L_i_next_p3:
    mov  -16(%rbp), %rdx  # E_stride
    add  %rdx, %r9
    mov  -32(%rbp), %rdx  # G_stride
    add  %rdx, %rsi
    inc  %rdi
    cmp  %r12, %rdi
    jl   .L_i_loop_p3
    mov  -32(%rbp), %rdx  # F_stride
    add  %rdx, %rax
    inc  %rbp
    cmp  %r13, %rbp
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
