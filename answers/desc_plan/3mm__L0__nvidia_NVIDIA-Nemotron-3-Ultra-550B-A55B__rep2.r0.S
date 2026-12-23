.section .text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and make stack frame
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp                  # space for nk, nl, nm (8 bytes each)

    # ------------------------------------------------------------
    # Save register arguments that are not in callee-saved regs
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    # ------------------------------------------------------------
    movq    %rdx, (%rsp)               # nk
    movq    %rcx, 8(%rsp)              # nl
    movq    %r8,  16(%rsp)             # nm

    # ------------------------------------------------------------
    # Load stack arguments (7th .. 12th) into registers
    # Offsets from current RSP (after pushes + sub):
    #   88(%rsp) = A, 96(%rsp) = B, 104(%rsp) = F
    #   112(%rsp) = C, 120(%rsp) = D, 128(%rsp) = G
    # ------------------------------------------------------------
    movq    88(%rsp),  %r10            # A_base
    movq    96(%rsp),  %r11            # B_base
    movq    104(%rsp), %r12            # F_base
    movq    112(%rsp), %r13            # C_base
    movq    120(%rsp), %r14            # D_base
    movq    128(%rsp), %r15            # G_base
    # R9 = E_base (already in register)

    # ------------------------------------------------------------
    # Move dimension arguments to callee-saved registers
    # ------------------------------------------------------------
    movq    %rdi, %rbx                 # RBX = ni
    movq    %rsi, %rbp                 # RBP = nj

    # ------------------------------------------------------------
    # Pre-compute row strides in bytes (multiples of 8)
    # RSI = nj8, RDI = nk8, RDX = nl8, R8 = nm8
    # ------------------------------------------------------------
    movq    %rbp, %rsi
    imulq   $8, %rsi, %rsi             # nj8
    movq    (%rsp), %rdi
    imulq   $8, %rdi, %rdi             # nk8
    movq    8(%rsp), %rdx
    imulq   $8, %rdx, %rdx             # nl8
    movq    16(%rsp), %r8
    imulq   $8, %r8, %r8               # nm8

    # ------------------------------------------------------------
    # Zero vector register for initialisations
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0        # YMM0 = 0.0

    # ============================================================
    # Phase 1: Zero E (ni × nj)
    # ============================================================
    testq   %rbx, %rbx
    jz      .L_zero_E_done
    xorq    %rax, %rax                 # i = 0
.L_zero_E_i_loop:
    movq    %rax, %rcx
    imulq   %rsi, %rcx                 # RCX = i * nj8
    addq    %r9, %rcx                  # RCX = E_base + i*nj8
    xorq    %rdx, %rdx                 # j = 0
.L_zero_E_vec_loop:
    leaq    3(%rdx), %r10
    cmpq    %rbp, %r10
    jae     .L_zero_E_scalar_loop
    vmovupd %ymm0, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_zero_E_vec_loop
.L_zero_E_scalar_loop:
    cmpq    %rbp, %rdx
    jae     .L_zero_E_next_i
    vmovupd %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .L_zero_E_scalar_loop
.L_zero_E_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_zero_E_i_loop
.L_zero_E_done:

    # ============================================================
    # Phase 2: E = A * B   (ni × nk  ×  nk × nj)
    # ============================================================
    movq    (%rsp), %rcx               # nk
    testq   %rcx, %rcx
    jz      .L_E_AB_done
    xorq    %rcx, %rcx                 # k = 0
.L_E_AB_k_loop:
    # base_B_k = B_base + k * nj8
    movq    %rcx, %r11
    imulq   %rsi, %r11
    addq    96(%rsp), %r11             # R11 = base_B_k (reload B_base)
    xorq    %rax, %rax                 # i = 0
.L_E_AB_i_loop:
    # a_val_addr = A_base + i * nk8 + k*8
    movq    %rax, %r10
    imulq   %rdi, %r10
    addq    88(%rsp), %r10             # R10 = A_base + i*nk8 (reload A_base)
    leaq    (%r10,%rcx,8), %r10        # R10 = &A[i,k]
    vbroadcastsd (%r10), %ymm2         # broadcast A[i,k] -> YMM2
    # base_E_i = E_base + i * nj8
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %r9, %r10                  # R10 = base_E_i
    xorq    %rdx, %rdx                 # j = 0
.L_E_AB_vec_loop:
    leaq    3(%rdx), %r8
    cmpq    %rbp, %r8
    jae     .L_E_AB_scalar_loop
    vmovupd (%r10,%rdx,8), %ymm0       # load E[i, j:j+3]
    vmovupd (%r11,%rdx,8), %ymm1       # load B[k, j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0    # YMM0 = YMM1*YMM2 + YMM0
    vmovupd %ymm0, (%r10,%rdx,8)       # store
    addq    $4, %rdx
    jmp     .L_E_AB_vec_loop
.L_E_AB_scalar_loop:
    cmpq    %rbp, %rdx
    jae     .L_E_AB_next_i
    movsd   (%r10,%rdx,8), %xmm0       # load E[i,j]
    mulsd   %xmm2, %xmm0               # multiply by A[i,k] (low 64 bits of YMM2)
    addsd   (%r11,%rdx,8), %xmm0       # add B[k,j]
    movsd   %xmm0, (%r10,%rdx,8)       # store
    incq    %rdx
    jmp     .L_E_AB_scalar_loop
.L_E_AB_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_E_AB_i_loop
    incq    %rcx
    cmpq    (%rsp), %rcx
    jne     .L_E_AB_k_loop
.L_E_AB_done:

    # ============================================================
    # Phase 3: Zero F (nj × nl)
    # ============================================================
    testq   %rbp, %rbp
    jz      .L_zero_F_done
    xorq    %rax, %rax                 # i = 0
.L_zero_F_i_loop:
    movq    %rax, %rcx
    imulq   %rdx, %rcx                 # RCX = i * nl8
    addq    %r12, %rcx                 # RCX = base_F_i
    xorq    %r8, %r8                   # j = 0
.L_zero_F_vec_loop:
    leaq    3(%r8), %r10
    cmpq    8(%rsp), %r10              # nl
    jae     .L_zero_F_scalar_loop
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_F_vec_loop
.L_zero_F_scalar_loop:
    cmpq    8(%rsp), %r8
    jae     .L_zero_F_next_i
    vmovupd %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .L_zero_F_scalar_loop
.L_zero_F_next_i:
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_zero_F_i_loop
.L_zero_F_done:

    # ============================================================
    # Phase 4: F = C * D   (nj × nm  ×  nm × nl)
    # ============================================================
    movq    16(%rsp), %rcx             # nm
    testq   %rcx, %rcx
    jz      .L_F_CD_done
    xorq    %rcx, %rcx                 # k = 0
.L_F_CD_k_loop:
    # base_D_k = D_base + k * nl8
    movq    %rcx, %r14
    imulq   %rdx, %r14
    addq    120(%rsp), %r14            # R14 = base_D_k (reload D_base)
    xorq    %rax, %rax                 # i = 0
.L_F_CD_i_loop:
    # c_val_addr = C_base + i * nm8 + k*8
    movq    %rax, %r13
    imulq   %r8, %r13
    addq    112(%rsp), %r13            # R13 = C_base + i*nm8 (reload C_base)
    leaq    (%r13,%rcx,8), %r13        # R13 = &C[i,k]
    vbroadcastsd (%r13), %ymm2         # broadcast C[i,k]
    # base_F_i = F_base + i * nl8
    movq    %rax, %r13
    imulq   %rdx, %r13
    addq    %r12, %r13                 # R13 = base_F_i
    xorq    %r10, %r10                 # j = 0
.L_F_CD_vec_loop:
    leaq    3(%r10), %r11
    cmpq    8(%rsp), %r11              # nl
    jae     .L_F_CD_scalar_loop
    vmovupd (%r13,%r10,8), %ymm0
    vmovupd (%r14,%r10,8), %ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    addq    $4, %r10
    jmp     .L_F_CD_vec_loop
.L_F_CD_scalar_loop:
    cmpq    8(%rsp), %r10
    jae     .L_F_CD_next_i
    movsd   (%r13,%r10,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%r14,%r10,8), %xmm0
    movsd   %xmm0, (%r13,%r10,8)
    incq    %r10
    jmp     .L_F_CD_scalar_loop
.L_F_CD_next_i:
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_F_CD_i_loop
    incq    %rcx
    cmpq    16(%rsp), %rcx
    jne     .L_F_CD_k_loop
.L_F_CD_done:

    # ============================================================
    # Phase 5: Zero G (ni × nl)
    # ============================================================
    testq   %rbx, %rbx
    jz      .L_zero_G_done
    xorq    %rax, %rax                 # i = 0
.L_zero_G_i_loop:
    movq    %rax, %rcx
    imulq   %rdx, %rcx
    addq    %r15, %rcx                 # RCX = base_G_i
    xorq    %r8, %r8                   # j = 0
.L_zero_G_vec_loop:
    leaq    3(%r8), %r10
    cmpq    8(%rsp), %r10              # nl
    jae     .L_zero_G_scalar_loop
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_G_vec_loop
.L_zero_G_scalar_loop:
    cmpq    8(%rsp), %r8
    jae     .L_zero_G_next_i
    vmovupd %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .L_zero_G_scalar_loop
.L_zero_G_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_zero_G_i_loop
.L_zero_G_done:

    # ============================================================
    # Phase 6: G = E * F   (ni × nj  ×  nj × nl)
    # ============================================================
    movq    %rbp, %rcx                 # nj
    testq   %rcx, %rcx
    jz      .L_G_EF_done
    xorq    %rcx, %rcx                 # k = 0
.L_G_EF_k_loop:
    # base_F_k = F_base + k * nl8
    movq    %rcx, %r12
    imulq   %rdx, %r12
    addq    104(%rsp), %r12            # R12 = base_F_k (reload F_base)
    xorq    %rax, %rax                 # i = 0
.L_G_EF_i_loop:
    # e_val_addr = E_base + i * nj8 + k*8
    movq    %rax, %r10
    imulq   %rsi, %r10
    addq    %r9, %r10                  # R10 = E_base + i*nj8
    leaq    (%r10,%rcx,8), %r10        # R10 = &E[i,k]
    vbroadcastsd (%r10), %ymm2         # broadcast E[i,k]
    # base_G_i = G_base + i * nl8
    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %r15, %r10                 # R10 = base_G_i
    xorq    %r11, %r11                 # j = 0
.L_G_EF_vec_loop:
    leaq    3(%r11), %r8
    cmpq    8(%rsp), %r8               # nl
    jae     .L_G_EF_scalar_loop
    vmovupd (%r10,%r11,8), %ymm0
    vmovupd (%r12,%r11,8), %ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)
    addq    $4, %r11
    jmp     .L_G_EF_vec_loop
.L_G_EF_scalar_loop:
    cmpq    8(%rsp), %r11
    jae     .L_G_EF_next_i
    movsd   (%r10,%r11,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%r12,%r11,8), %xmm0
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .L_G_EF_scalar_loop
.L_G_EF_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_G_EF_i_loop
    incq    %rcx
    cmpq    %rbp, %rcx
    jne     .L_G_EF_k_loop
.L_G_EF_done:

    # ------------------------------------------------------------
    # Epilogue: restore registers and return
    # ------------------------------------------------------------
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
