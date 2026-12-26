.globl mm2
.type mm2, @function
mm2:
    .cfi_startproc
    # Save callee-saved registers (RBX, RBP, R12-R15)
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # ---------------------------------------------------------
    # Argument Mapping (System V AMD64 ABI)
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # Stack (at RSP + 48 after 6 pushes):
    #  8(%rsp)  = tmp (8th arg)
    # 16(%rsp)  = A   (9th arg)
    # 24(%rsp)  = B   (10th arg)
    # 32(%rsp)  = C   (11th arg)
    # 40(%rsp)  = D   (12th arg)
    # ---------------------------------------------------------

    # Move dimensions to callee-saved registers
    movq    %rdi, %r14        # r14 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %rbp        # rbp = nl

    # Move matrix pointers to callee-saved registers
    movq    8(%rsp), %rbx     # rbx = tmp
    movq    16(%rsp), %r15    # r15 = A
    # We have 6 callee-saved regs: RBX, RBP, R12, R13, R14, R15.
    # Used: R14(ni), R13(nj), R12(nk), RBP(nl), RBX(tmp), R15(A).
    # Remaining pointers B, C, D must go in caller-saved regs (RDI, R8, R9) or stack.
    # We will keep B, C, D in RDI, R8, R9 and treat them as READ-ONLY base pointers.
    movq    24(%rsp), %rdi    # rdi = B
    movq    32(%rsp), %r8     # r8  = C
    movq    40(%rsp), %r9     # r9  = D

    # Broadcast alpha and beta to XMM regs (use upper regs preserved across calls if needed, but we don't call)
    vmovsd  %xmm0, %xmm8      # xmm8 = alpha
    vmovsd  %xmm1, %xmm9      # xmm9 = beta
    # Broadcast to YMM for vector ops
    vbroadcastsd %xmm8, %ymm8 # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm9 # ymm9 = [beta, beta, beta, beta]

    # =====================================================================
    # PHASE 1: tmp = alpha * A * B
    # tmp (rbx) is ni x nj, A (r15) is ni x nk, B (rdi) is nk x nj
    # =====================================================================

    xorq    %rax, %rax          # rax = i = 0
.L_outer_i:
    cmpq    %r14, %rax
    jge     .L_phase1_done

    # A_row = A + i * nk
    movq    %rax, %rcx
    imulq   %r12, %rcx          # rcx = i * nk
    leaq    (%r15,%rcx,8), %r10 # r10 = A_row (base pointer for this i)

    xorq    %r11, %r11          # r11 = j = 0
.L_outer_j:
    cmpq    %r13, %r11
    jge     .L_next_i

    # Check remaining columns for vectorization (nj - j >= 4)
    movq    %r13, %rcx
    subq    %r11, %rcx          # rcx = nj - j
    cmpq    $4, %rcx
    jl      .L_scalar_j_loop

    # Vectorized Inner Product (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = acc = 0

    xorq    %rcx, %rcx          # rcx = k = 0
.L_inner_k_vec:
    cmpq    %r12, %rcx
    jge     .L_store_tmp_vec

    # Load A[i][k] and broadcast to YMM
    vmovsd  (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [Aik, Aik, Aik, Aik]

    # B_row = B + k * nj
    movq    %rcx, %rdx
    imulq   %r13, %rdx          # rdx = k * nj
    leaq    (%rdi,%rdx,8), %rdx # rdx = B_row

    # Load B[k][j:j+4]
    vmovupd (%rdx,%r11,8), %ymm2

    # FMA: acc += Aik * B_vec
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rcx
    jmp     .L_inner_k_vec

.L_store_tmp_vec:
    # Scale by alpha
    vmulpd  %ymm8, %ymm0, %ymm0 # ymm0 *= alpha
    # Store to tmp[i][j:j+4]
    vmovupd %ymm0, (%rbx,%r11,8)

    addq    $4, %r11            # j += 4
    jmp     .L_outer_j

# Scalar loop for remaining j (nj - j < 4)
.L_scalar_j_loop:
    vxorpd  %xmm0, %xmm0, %xmm0 # xmm0 = acc = 0

    xorq    %rcx, %rcx          # rcx = k = 0
.L_scalar_inner_k:
    cmpq    %r12, %rcx
    jge     .L_scalar_store_tmp

    # Load A[i][k]
    vmovsd  (%r10,%rcx,8), %xmm1

    # B_row = B + k * nj
    movq    %rcx, %rdx
    imulq   %r13, %rdx          # rdx = k * nj
    leaq    (%rdi,%rdx,8), %rdx # rdx = B_row

    # Load B[k][j], multiply, accumulate
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .L_scalar_inner_k

.L_scalar_store_tmp:
    vmulsd  %xmm8, %xmm0, %xmm0 # acc *= alpha
    vmovsd  %xmm0, (%rbx,%r11,8) # tmp[i][j]

    incq    %r11                # j += 1
    jmp     .L_outer_j

.L_next_i:
    incq    %rax
    jmp     .L_outer_i

.L_phase1_done:

    # =====================================================================
    # PHASE 2: D = beta * D + tmp * C
    # D (r9) is ni x nl, tmp (rbx) is ni x nj, C (r8) is nj x nl
    # =====================================================================

    xorq    %rax, %rax          # rax = i = 0
.L_outer_i2:
    cmpq    %r14, %rax
    jge     .L_done

    # tmp_row = tmp + i * nj
    movq    %rax, %rcx
    imulq   %r13, %rcx          # rcx = i * nj
    leaq    (%rbx,%rcx,8), %r10 # r10 = tmp_row

    # D_row = D + i * nl
    movq    %rax, %rcx
    imulq   %rbp, %rcx          # rcx = i * nl
    leaq    (%r9,%rcx,8), %rdx  # rdx = D_row

    xorq    %r11, %r11          # r11 = j = 0
.L_outer_j2:
    cmpq    %rbp, %r11          # nl
    jge     .L_next_i2

    # Check remaining columns (nl - j >= 4)
    movq    %rbp, %rcx
    subq    %r11, %rcx          # rcx = nl - j
    cmpq    $4, %rcx
    jl      .L_scalar_j_loop2

    # Load D[i][j:j+4] and scale by beta
    vmovupd (%rdx,%r11,8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0 # ymm0 = beta * D_val

    xorq    %rcx, %rcx          # rcx = k = 0
.L_inner_k2_vec:
    cmpq    %r13, %rcx          # nj
    jge     .L_store_D_vec

    # Load tmp[i][k] and broadcast
    vmovsd  (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [tmp_ik, ...]

    # C_row = C + k * nl
    movq    %rcx, %rsi
    imulq   %rbp, %rsi          # rsi = k * nl
    leaq    (%r8,%rsi,8), %rsi  # rsi = C_row

    # Load C[k][j:j+4]
    vmovupd (%rsi,%r11,8), %ymm2

    # FMA: acc += tmp_ik * C_vec
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rcx
    jmp     .L_inner_k2_vec

.L_store_D_vec:
    vmovupd %ymm0, (%rdx,%r11,8) # D[i][j:j+4] = acc

    addq    $4, %r11            # j += 4
    jmp     .L_outer_j2

# Scalar loop for remaining j (nl - j < 4)
.L_scalar_j_loop2:
    vmovsd  (%rdx,%r11,8), %xmm0 # Load D[i][j]
    vmulsd  %xmm9, %xmm0, %xmm0  # acc = beta * D_val

    xorq    %rcx, %rcx          # rcx = k = 0
.L_scalar_inner_k2:
    cmpq    %r13, %rcx          # nj
    jge     .L_scalar_store_D

    # Load tmp[i][k]
    vmovsd  (%r10,%rcx,8), %xmm1

    # C_row = C + k * nl
    movq    %rcx, %rsi
    imulq   %rbp, %rsi          # rsi = k * nl
    leaq    (%r8,%rsi,8), %rsi  # rsi = C_row

    # Load C[k][j], multiply, accumulate
    vmovsd  (%rsi,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rcx
    jmp     .L_scalar_inner_k2

.L_scalar_store_D:
    vmovsd  %xmm0, (%rdx,%r11,8) # D[i][j] = acc

    incq    %r11                # j += 1
    jmp     .L_outer_j2

.L_next_i2:
    incq    %rax
    jmp     .L_outer_i2

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    .cfi_endproc
    ret
.size mm2, .-mm2
