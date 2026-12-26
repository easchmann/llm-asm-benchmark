.text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up frame
    # ------------------------------------------------------------
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov  %rsp, %rbp
    sub  $144, %rsp       # Local stack: sizes, bases, strides, vec limits

    # ------------------------------------------------------------
    # Save register arguments to stack slots
    # Offsets from RBP (negative):
    # -8: ni, -16: nj, -24: nk, -32: nl, -40: nm, -48: E_base
    # ------------------------------------------------------------
    mov  %rdi, -8(%rbp)    # ni
    mov  %rsi, -16(%rbp)   # nj
    mov  %rdx, -24(%rbp)   # nk
    mov  %rcx, -32(%rbp)   # nl
    mov  %r8,  -40(%rbp)   # nm
    mov  %r9,  -48(%rbp)   # E_base

    # ------------------------------------------------------------
    # Load stack arguments (A, B, F, C, D, G) to stack slots
    # Stack arguments are at RBP+56, RBP+64, RBP+72, RBP+80, RBP+88, RBP+96
    # Offsets: -56:A, -64:B, -72:C, -80:D, -88:F, -96:G
    # ------------------------------------------------------------
    mov  56(%rbp), %rax
    mov  %rax, -56(%rbp)   # A_base
    mov  64(%rbp), %rax
    mov  %rax, -64(%rbp)   # B_base
    mov  72(%rbp), %rax
    mov  %rax, -88(%rbp)   # F_base
    mov  80(%rbp), %rax
    mov  %rax, -72(%rbp)   # C_base
    mov  88(%rbp), %rax
    mov  %rax, -80(%rbp)   # D_base
    mov  96(%rbp), %rax
    mov  %rax, -96(%rbp)   # G_base

    # ------------------------------------------------------------
    # Pre-compute strides (bytes) and vector loop limits
    # -104: A_stride = nk*8
    # -112: B_stride = nj*8 = E_stride
    # -120: C_stride = nm*8
    # -128: D_stride = nl*8 = F_stride = G_stride
    # -136: nj_vec = nj & ~3
    # -144: nl_vec = nl & ~3
    # ------------------------------------------------------------
    mov  -24(%rbp), %rax   # nk
    shl  $3, %rax
    mov  %rax, -104(%rbp)  # A_stride

    mov  -16(%rbp), %rax   # nj
    shl  $3, %rax
    mov  %rax, -112(%rbp)  # B_stride = E_stride

    mov  -40(%rbp), %rax   # nm
    shl  $3, %rax
    mov  %rax, -120(%rbp)  # C_stride

    mov  -32(%rbp), %rax   # nl
    shl  $3, %rax
    mov  %rax, -128(%rbp)  # D_stride = F_stride = G_stride

    mov  -16(%rbp), %rax   # nj
    and  $-4, %rax
    mov  %rax, -136(%rbp)  # nj_vec

    mov  -32(%rbp), %rax   # nl
    and  $-4, %rax
    mov  %rax, -144(%rbp)  # nl_vec

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # ------------------------------------------------------------
    # Zero E (ni x nj)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -48(%rbp), %rax   # E_row = E_base
    mov  -8(%rbp), %rdi    # ni
    xor  %rsi, %rsi        # i = 0
.p2align 4
.L_zero_E_i:
    xor  %r8, %r8          # j = 0
    mov  -136(%rbp), %r10  # nj_vec
    cmp  %r10, %r8
    jge  .L_zero_E_j_rem
.p2align 4
.L_zero_E_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_E_j_vec
.L_zero_E_j_rem:
    cmp  -16(%rbp), %r8    # nj
    jge  .L_zero_E_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_E_j_rem
.L_zero_E_i_next:
    add  -112(%rbp), %rax  # E_row += E_stride
    inc  %rsi
    cmp  %rdi, %rsi
    jl   .L_zero_E_i

    # Compute E = A * B (outer product over k)
    mov  -64(%rbp), %r11   # B_row = B_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p1:
    mov  -56(%rbp), %rcx   # A_row = A_base
    mov  -48(%rbp), %rax   # E_row = E_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p1:
    vbroadcastsd (%rcx, %rdx, 8), %ymm0   # A_ik
    xor  %r8, %r8
    mov  -136(%rbp), %r10  # nj_vec
    cmp  %r10, %r8
    jge  .L_j_rem_p1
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
    cmp  -16(%rbp), %r8    # nj
    jge  .L_i_next_p1
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p1
.L_i_next_p1:
    add  -104(%rbp), %rcx  # A_row += A_stride
    add  -112(%rbp), %rax  # E_row += E_stride
    inc  %rdi
    cmp  -8(%rbp), %rdi    # ni
    jl   .L_i_loop_p1
    add  -112(%rbp), %r11  # B_row += B_stride
    inc  %rdx
    cmp  -24(%rbp), %rdx   # nk
    jl   .L_k_loop_p1

    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl = nj x nm * nm x nl)
    # ------------------------------------------------------------
    # Zero F (nj x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -88(%rbp), %rax   # F_row = F_base
    mov  -16(%rbp), %rdi   # nj
    xor  %rsi, %rsi        # i = 0
.p2align 4
.L_zero_F_i:
    xor  %r8, %r8          # j = 0
    mov  -144(%rbp), %r10  # nl_vec
    cmp  %r10, %r8
    jge  .L_zero_F_j_rem
.p2align 4
.L_zero_F_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_F_j_vec
.L_zero_F_j_rem:
    cmp  -32(%rbp), %r8    # nl
    jge  .L_zero_F_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_F_j_rem
.L_zero_F_i_next:
    add  -128(%rbp), %rax  # F_row += F_stride
    inc  %rsi
    cmp  %rdi, %rsi
    jl   .L_zero_F_i

    # Compute F = C * D (outer product over k)
    mov  -80(%rbp), %r11   # D_row = D_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p2:
    mov  -72(%rbp), %rcx   # C_row = C_base
    mov  -88(%rbp), %rax   # F_row = F_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p2:
    vbroadcastsd (%rcx, %rdx, 8), %ymm0   # C_ik
    xor  %r8, %r8
    mov  -144(%rbp), %r10  # nl_vec
    cmp  %r10, %r8
    jge  .L_j_rem_p2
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
    cmp  -32(%rbp), %r8    # nl
    jge  .L_i_next_p2
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p2
.L_i_next_p2:
    add  -120(%rbp), %rcx  # C_row += C_stride
    add  -128(%rbp), %rax  # F_row += F_stride
    inc  %rdi
    cmp  -16(%rbp), %rdi   # nj
    jl   .L_i_loop_p2
    add  -128(%rbp), %r11  # D_row += D_stride
    inc  %rdx
    cmp  -40(%rbp), %rdx   # nm
    jl   .L_k_loop_p2

    # ------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl = ni x nj * nj x nl)
    # ------------------------------------------------------------
    # Zero G (ni x nl)
    vxorpd %ymm0, %ymm0, %ymm0
    mov  -96(%rbp), %rax   # G_row = G_base
    mov  -8(%rbp), %rdi    # ni
    xor  %rsi, %rsi        # i = 0
.p2align 4
.L_zero_G_i:
    xor  %r8, %r8          # j = 0
    mov  -144(%rbp), %r10  # nl_vec
    cmp  %r10, %r8
    jge  .L_zero_G_j_rem
.p2align 4
.L_zero_G_j_vec:
    vmovupd %ymm0, (%rax, %r8, 8)
    add  $4, %r8
    cmp  %r10, %r8
    jl   .L_zero_G_j_vec
.L_zero_G_j_rem:
    cmp  -32(%rbp), %r8    # nl
    jge  .L_zero_G_i_next
    vmovsd %xmm0, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_zero_G_j_rem
.L_zero_G_i_next:
    add  -128(%rbp), %rax  # G_row += G_stride
    inc  %rsi
    cmp  %rdi, %rsi
    jl   .L_zero_G_i

    # Compute G = E * F (outer product over k)
    mov  -88(%rbp), %r11   # F_row = F_base
    xor  %rdx, %rdx        # k = 0
.p2align 4
.L_k_loop_p3:
    mov  -48(%rbp), %r9    # E_row = E_base
    mov  -96(%rbp), %rax   # G_row = G_base
    xor  %rdi, %rdi        # i = 0
.p2align 4
.L_i_loop_p3:
    vbroadcastsd (%r9, %rdx, 8), %ymm0    # E_ik
    xor  %r8, %r8
    mov  -144(%rbp), %r10  # nl_vec
    cmp  %r10, %r8
    jge  .L_j_rem_p3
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
    cmp  -32(%rbp), %r8    # nl
    jge  .L_i_next_p3
    vmovsd (%r11, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rax, %r8, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rax, %r8, 8)
    inc  %r8
    jmp  .L_j_rem_p3
.L_i_next_p3:
    add  -112(%rbp), %r9   # E_row += E_stride
    add  -128(%rbp), %rax  # G_row += G_stride
    inc  %rdi
    cmp  -8(%rbp), %rdi    # ni
    jl   .L_i_loop_p3
    add  -128(%rbp), %r11  # F_row += F_stride
    inc  %rdx
    cmp  -16(%rbp), %rdx   # nj
    jl   .L_k_loop_p3

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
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
