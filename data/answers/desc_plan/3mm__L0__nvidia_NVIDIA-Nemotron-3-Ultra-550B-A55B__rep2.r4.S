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
    subq    $32, %rsp                  # space for nk, nl, nm, E_base (8 bytes each)

    # ------------------------------------------------------------
    # Save register arguments that are not in callee-saved regs
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    # ------------------------------------------------------------
    movq    %rdx, (%rsp)               # nk
    movq    %rcx, 8(%rsp)              # nl
    movq    %r8,  16(%rsp)             # nm
    movq    %r9,  24(%rsp)             # E_base

    # ------------------------------------------------------------
    # Load stack arguments (7th .. 12th) into registers
    # Offsets from current RSP (after pushes + sub):
    #   88(%rsp) = A, 96(%rsp) = B, 104(%rsp) = F
    #   112(%rsp) = C, 120(%rsp) = D, 128(%rsp) = G
    # ------------------------------------------------------------
    movq    104(%rsp), %r12            # F_base
    movq    112(%rsp), %r13            # C_base
    movq    120(%rsp), %r14            # D_base
    movq    128(%rsp), %r15            # G_base

    # ------------------------------------------------------------
    # Move dimension arguments to callee-saved registers
    # ------------------------------------------------------------
    movq    %rdi, %rbx                 # RBX = ni
    movq    %rsi, %rbp                 # RBP = nj

    # ------------------------------------------------------------
    # Pre-compute row strides in bytes (multiples of 8)
    # RSI = nj8, RDI = nk8, RDX = nl8
    # nm8 will be computed when needed (Phase 3 and 4)
    # ------------------------------------------------------------
    movq    %rbp, %rsi
    imulq   $8, %rsi, %rsi             # nj8
    movq    (%rsp), %rdi
    imulq   $8, %rdi, %rdi             # nk8
    movq    8(%rsp), %rdx
    imulq   $8, %rdx, %rdx             # nl8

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
    addq    24(%rsp), %rcx             # RCX = E_base + i*nj8
    xorq    %r8, %r8                   # j = 0 (use R8 for j)
.L_zero_E_vec_loop:
    leaq    3(%r8), %r9
    cmpq    %rbp, %r9
    jae     .L_zero_E_scalar_loop
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_E_vec_loop
.L_zero_E_scalar_loop:
    cmpq    %rbp, %r8
    jae     .L_zero_E_next_i
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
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
    movq    96(%rsp), %r10             # B_base
    movq    %rcx, %r9
    imulq   %rsi, %r9
    addq    %r10, %r9                  # R9 = base_B_k
    xorq    %rax, %rax                 # i = 0
.L_E_AB_i_loop:
    # base_E_i = E_base + i * nj8
    movq    24(%rsp), %r10             # E_base
    movq    %rax, %r11
    imulq   %rsi, %r11
    addq    %r10, %r11                 # R11 = base_E_i
    # a_val_addr = A_base + i * nk8 + k*8
    movq    88(%rsp), %r10             # A_base
    movq    %rax, %r8
    imulq   %rdi, %r8                  # i * nk8
    addq    %r10, %r8                  # + A_base
    leaq    (%r8,%rcx,8), %r10         # + k*8 -> a_val_addr in R10
    vbroadcastsd (%r10), %ymm2         # broadcast A[i,k] -> YMM2
    xorq    %r8, %r8                   # j = 0
.L_E_AB_vec_loop:
    leaq    3(%r8), %r10
    cmpq    %rbp, %r10
    jae     .L_E_AB_scalar_loop
    vmovupd (%r11,%r8,8), %ymm0        # load E[i, j:j+3]
    vmovupd (%r9,%r8,8), %ymm1         # load B[k, j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0    # YMM0 = YMM1*YMM2 + YMM0
    vmovupd %ymm0, (%r11,%r8,8)        # store
    addq    $4, %r8
    jmp     .L_E_AB_vec_loop
.L_E_AB_scalar_loop:
    cmpq    %rbp, %r8
    jae     .L_E_AB_next_i
    movsd   (%r11,%r8,8), %xmm0        # load E[i,j]
    movsd   (%r9,%r8,8), %xmm1         # load B[k,j]
    mulsd   %xmm2, %xmm1               # %xmm1 = B * A
    addsd   %xmm1, %xmm0               # %xmm0 = E + B*A
    movsd   %xmm0, (%r11,%r8,8)        # store
    incq    %r8
    jmp     .L_E_AB_scalar_loop
.L_E_AB_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_E_AB_i_loop
    incq    %rcx
    cmpq    (%rsp), %rcx               # compare k with nk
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
    xorq    %rdi, %rdi                 # j = 0 (use RDI for j, nk8 not needed)
.L_zero_F_vec_loop:
    leaq    3(%rdi), %r8
    cmpq    8(%rsp), %r8               # nl
    jae     .L_zero_F_scalar_loop
    vmovupd %ymm0, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     .L_zero_F_vec_loop
.L_zero_F_scalar_loop:
    cmpq    8(%rsp), %rdi
    jae     .L_zero_F_next_i
    vmovsd  %xmm0, (%rcx,%rdi,8)
    incq    %rdi
    jmp     .L_zero_F_scalar_loop
.L_zero_F_next_i:
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_zero_F_i_loop
.L_zero_F_done:

    # ============================================================
    # Phase 4: F = C * D   (nj × nm  ×  nm × nl)
    # ============================================================
    # Compute nm8 into R8
    movq    16(%rsp), %r8              # nm
    imulq   $8, %r8, %r8               # nm8
    movq    16(%rsp), %rcx             # nm
    testq   %rcx, %rcx
    jz      .L_F_CD_done
    xorq    %rcx, %rcx                 # k = 0
.L_F_CD_k_loop:
    # base_D_k = D_base + k * nl8
    movq    %rcx, %r9
    imulq   %rdx, %r9
    addq    %r14, %r9                  # R9 = base_D_k
    xorq    %rax, %rax                 # i = 0
.L_F_CD_i_loop:
    # base_F_i = F_base + i * nl8
    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %r12, %r10                 # R10 = base_F_i
    # c_val_addr = C_base + i * nm8 + k*8
    movq    %rax, %r11
    imulq   %r8, %r11                  # i * nm8
    addq    %r13, %r11                 # + C_base
    leaq    (%r11,%rcx,8), %r11        # + k*8 -> c_val_addr in R11
    vbroadcastsd (%r11), %ymm2         # broadcast C[i,k]
    xorq    %rdi, %rdi                 # j = 0 (use RDI for j)
.L_F_CD_vec_loop:
    leaq    3(%rdi), %r11
    cmpq    8(%rsp), %r11              # nl
    jae     .L_F_CD_scalar_loop
    vmovupd (%r10,%rdi,8), %ymm0
    vmovupd (%r9,%rdi,8), %ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)
    addq    $4, %rdi
    jmp     .L_F_CD_vec_loop
.L_F_CD_scalar_loop:
    cmpq    8(%rsp), %rdi
    jae     .L_F_CD_next_i
    movsd   (%r10,%rdi,8), %xmm0       # load F[i,j]
    movsd   (%r9,%rdi,8), %xmm1        # load D[k,j]
    mulsd   %xmm2, %xmm1               # %xmm1 = D * C
    addsd   %xmm1, %xmm0               # %xmm0 = F + D*C
    movsd   %xmm0, (%r10,%rdi,8)       # store
    incq    %rdi
    jmp     .L_F_CD_scalar_loop
.L_F_CD_next_i:
    incq    %rax
    cmpq    %rbp, %rax
    jne     .L_F_CD_i_loop
    incq    %rcx
    cmpq    16(%rsp), %rcx             # compare k with nm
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
    xorq    %r8, %r8                   # j = 0 (use R8 for j)
.L_zero_G_vec_loop:
    leaq    3(%r8), %r9
    cmpq    8(%rsp), %r9               # nl
    jae     .L_zero_G_scalar_loop
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_zero_G_vec_loop
.L_zero_G_scalar_loop:
    cmpq    8(%rsp), %r8
    jae     .L_zero_G_next_i
    vmovsd  %xmm0, (%rcx,%r8,8)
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
    movq    %rcx, %r9
    imulq   %rdx, %r9
    addq    %r12, %r9                  # R9 = base_F_k
    xorq    %rax, %rax                 # i = 0
.L_G_EF_i_loop:
    # base_G_i = G_base + i * nl8
    movq    %rax, %r10
    imulq   %rdx, %r10
    addq    %r15, %r10                 # R10 = base_G_i
    # e_val_addr = E_base + i * nj8 + k*8
    movq    24(%rsp), %r11             # E_base
    movq    %rax, %r8
    imulq   %rsi, %r8                  # i * nj8
    addq    %r11, %r8                  # + E_base
    leaq    (%r8,%rcx,8), %r11         # + k*8 -> e_val_addr in R11
    vbroadcastsd (%r11), %ymm2         # broadcast E[i,k]
    xorq    %r8, %r8                   # j = 0
.L_G_EF_vec_loop:
    leaq    3(%r8), %r11
    cmpq    8(%rsp), %r11              # nl
    jae     .L_G_EF_scalar_loop
    vmovupd (%r10,%r8,8), %ymm0
    vmovupd (%r9,%r8,8), %ymm1
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vmovupd %ymm0, (%r10,%r8,8)
    addq    $4, %r8
    jmp     .L_G_EF_vec_loop
.L_G_EF_scalar_loop:
    cmpq    8(%rsp), %r8
    jae     .L_G_EF_next_i
    movsd   (%r10,%r8,8), %xmm0        # load G[i,j]
    movsd   (%r9,%r8,8), %xmm1         # load F[k,j]
    mulsd   %xmm2, %xmm1               # %xmm1 = F * E
    addsd   %xmm1, %xmm0               # %xmm0 = G + F*E
    movsd   %xmm0, (%r10,%r8,8)        # store
    incq    %r8
    jmp     .L_G_EF_scalar_loop
.L_G_EF_next_i:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_G_EF_i_loop
    incq    %rcx
    cmpq    %rbp, %rcx                 # compare k with nj
    jne     .L_G_EF_k_loop
.L_G_EF_done:

    # ------------------------------------------------------------
    # Epilogue: restore registers and return
    # ------------------------------------------------------------
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
