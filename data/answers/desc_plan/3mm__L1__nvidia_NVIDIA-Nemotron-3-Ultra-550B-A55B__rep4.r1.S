.text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # After 6 pushes, RSP is 16-byte aligned (48 bytes pushed)
    # Stack arguments (original RSP+8 ... RSP+48) are now at RSP+56 ... RSP+96
    subq    $256, %rsp            # spill area (keeps 16-byte alignment)

    # ------------------------------------------------------------
    # Load register arguments (System V AMD64)
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    # ------------------------------------------------------------
    movq    %rdi, 56(%rsp)        # ni
    movq    %rsi, 64(%rsp)        # nj
    movq    %rdx, 72(%rsp)        # nk
    movq    %rcx, 80(%rsp)        # nl
    movq    %r8,  88(%rsp)        # nm
    movq    %r9,  96(%rsp)        # base_E

    # ------------------------------------------------------------
    # Load stack arguments (now at RSP+256+56 = RSP+312 etc.)
    # But easier: they are at fixed offsets from current RSP:
    #   56+256 = 312(%rsp) = A
    #   64+256 = 320(%rsp) = B
    #   72+256 = 328(%rsp) = F
    #   80+256 = 336(%rsp) = C
    #   88+256 = 344(%rsp) = D
    #   96+256 = 352(%rsp) = G
    # ------------------------------------------------------------
    movq    312(%rsp), %rax       # A
    movq    320(%rsp), %rcx       # B
    movq    328(%rsp), %rdx       # F
    movq    336(%rsp), %rsi       # C
    movq    344(%rsp), %rdi       # D
    movq    352(%rsp), %r8        # G

    # Store base pointers in spill area (low 256 bytes)
    movq    %rax, 0(%rsp)         # base_A
    movq    %rcx, 8(%rsp)         # base_B
    movq    %rdx, 16(%rsp)        # base_F
    movq    %rsi, 24(%rsp)        # base_C
    movq    %rdi, 32(%rsp)        # base_D
    movq    %r8,  40(%rsp)        # base_G

    # ------------------------------------------------------------
    # Compute strides (bytes) = dimension * 8
    # Use shift left 3 (multiply by 8)
    # Store in spill area: 48=stride_A, 56=stride_B, 64=stride_E,
    # 72=stride_C, 80=stride_D, 88=stride_F, 96=stride_G
    # ------------------------------------------------------------
    movq    72(%rsp), %rax        # nk
    shlq    $3, %rax
    movq    %rax, 48(%rsp)        # stride_A

    movq    64(%rsp), %rax        # nj
    shlq    $3, %rax
    movq    %rax, 56(%rsp)        # stride_B
    movq    %rax, 64(%rsp)        # stride_E

    movq    88(%rsp), %rax        # nm
    shlq    $3, %rax
    movq    %rax, 72(%rsp)        # stride_C

    movq    80(%rsp), %rax        # nl
    shlq    $3, %rax
    movq    %rax, 80(%rsp)        # stride_D
    movq    %rax, 88(%rsp)        # stride_F
    movq    %rax, 96(%rsp)        # stride_G

    # Precompute vector loop bounds: nj_vec = nj & ~3, nj_rem = nj & 3
    movq    64(%rsp), %rax        # nj
    movq    %rax, %rcx
    andq    $-4, %rax             # nj_vec
    movq    %rax, 104(%rsp)       # nj_vec (elements)
    andq    $3, %rcx              # nj_rem
    movq    %rcx, 112(%rsp)       # nj_rem (elements)

    # Similarly for nl (used in phase 2 and 3)
    movq    80(%rsp), %rax        # nl
    movq    %rax, %rcx
    andq    $-4, %rax
    movq    %rax, 120(%rsp)       # nl_vec
    andq    $3, %rcx
    movq    %rcx, 128(%rsp)       # nl_rem

    # Zero vector for initialization
    vxorpd  %ymm0, %ymm0, %ymm0

    # ============================================================
    # PHASE 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   RBX = ni (outer loop limit)
    #   RBP = nk (middle loop limit)
    #   R12 = base_A
    #   R13 = base_B
    #   R14 = base_E
    #   R15 = stride_A
    #   R10 = stride_B
    #   R11 = stride_E
    #   RDI = i (row index)
    #   RSI = k (reduction index)
    #   RAX = rowA pointer
    #   RCX = rowE pointer
    #   RDX = rowB pointer
    #   R8  = j_vec (inner loop counter)
    #   R9  = nj_vec (vector loop limit in elements)
    #   (nj_rem in memory at 112(%rsp))
    # ------------------------------------------------------------
    movq    56(%rsp), %rbx        # ni
    movq    72(%rsp), %rbp        # nk
    movq    0(%rsp),  %r12        # base_A
    movq    8(%rsp),  %r13        # base_B
    movq    96(%rsp), %r14        # base_E
    movq    48(%rsp), %r15        # stride_A
    movq    56(%rsp), %r10        # stride_B
    movq    64(%rsp), %r11        # stride_E
    movq    104(%rsp), %r9        # nj_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p1_outer:
    cmpq    %rbx, %rdi
    jge     .L_p1_outer_end

    # rowA = base_A + i * stride_A
    movq    %r12, %rax
    imulq   %rdi, %r15
    addq    %r15, %rax            # rowA in RAX

    # rowE = base_E + i * stride_E
    movq    %r14, %rcx
    imulq   %rdi, %r11
    addq    %r11, %rcx            # rowE in RCX

    # Zero rowE (nj elements)
    # Vector zeroing
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx    # rowE + nj_vec*8 = end of vector part
    movq    %rcx, %rsi
.L_p1_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p1_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p1_zero_vec
.L_p1_zero_scalar:
    movq    112(%rsp), %rax       # nj_rem
    testq   %rax, %rax
    jz      .L_p1_zero_done
    leaq    (%rcx,%r9,8), %rsi    # start of remainder
.L_p1_zero_scalar_loop:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .L_p1_zero_scalar_loop
.L_p1_zero_done:

    # Middle loop over k
    xorq    %rsi, %rsi            # k = 0
.L_p1_middle:
    cmpq    %rbp, %rsi
    jge     .L_p1_middle_end

    # a = rowA[k]
    vmovsd  (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # rowB = base_B + k * stride_B
    movq    %r13, %rdx
    imulq   %rsi, %r10
    addq    %r10, %rdx            # rowB in RDX

    # Vector inner loop over j (step 4)
    xorq    %r8, %r8              # j_vec = 0
.L_p1_inner_vec:
    cmpq    %r9, %r8
    jge     .L_p1_inner_scalar
    vmovupd (%rdx,%r8,8), %ymm2   # load 4 elements from B
    vmovupd (%rcx,%r8,8), %ymm3   # load 4 elements from E
    vfmadd231pd %ymm2, %ymm1, %ymm3  # ymm3 = ymm3 + ymm1 * ymm2
    vmovupd %ymm3, (%rcx,%r8,8)   # store back to E
    addq    $4, %r8
    jmp     .L_p1_inner_vec

.L_p1_inner_scalar:
    movq    112(%rsp), %rax       # nj_rem
    testq   %rax, %rax
    jz      .L_p1_inner_done
    leaq    (%rdx,%r8,8), %r10    # rowB_rem
    leaq    (%rcx,%r8,8), %r11    # rowE_rem
    xorq    %rdx, %rdx            # remainder index
.L_p1_inner_scalar_loop:
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rdx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_p1_inner_scalar_loop

.L_p1_inner_done:
    incq    %rsi
    jmp     .L_p1_middle
.L_p1_middle_end:

    incq    %rdi
    jmp     .L_p1_outer
.L_p1_outer_end:

    # ============================================================
    # PHASE 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Registers:
    #   RBX = nj (outer loop limit)
    #   RBP = nm (middle loop limit)
    #   R12 = base_C
    #   R13 = base_D
    #   R14 = base_F
    #   R15 = stride_C
    #   R10 = stride_D
    #   R11 = stride_F
    #   RDI = i (row index)
    #   RSI = k (reduction index)
    #   RAX = rowC pointer
    #   RCX = rowF pointer
    #   RDX = rowD pointer
    #   R8  = j_vec (inner loop counter)
    #   R9  = nl_vec (vector loop limit in elements)
    #   (nl_rem in memory at 128(%rsp))
    # ------------------------------------------------------------
    movq    64(%rsp), %rbx        # nj
    movq    88(%rsp), %rbp        # nm
    movq    24(%rsp), %r12        # base_C
    movq    32(%rsp), %r13        # base_D
    movq    16(%rsp), %r14        # base_F
    movq    72(%rsp), %r15        # stride_C
    movq    80(%rsp), %r10        # stride_D
    movq    88(%rsp), %r11        # stride_F
    movq    120(%rsp), %r9        # nl_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p2_outer:
    cmpq    %rbx, %rdi
    jge     .L_p2_outer_end

    # rowC = base_C + i * stride_C
    movq    %r12, %rax
    imulq   %rdi, %r15
    addq    %r15, %rax            # rowC in RAX

    # rowF = base_F + i * stride_F
    movq    %r14, %rcx
    imulq   %rdi, %r11
    addq    %r11, %rcx            # rowF in RCX

    # Zero rowF (nl elements)
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx    # end of vector part
    movq    %rcx, %rsi
.L_p2_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p2_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p2_zero_vec
.L_p2_zero_scalar:
    movq    128(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p2_zero_done
    leaq    (%rcx,%r9,8), %rsi    # start of remainder
.L_p2_zero_scalar_loop:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .L_p2_zero_scalar_loop
.L_p2_zero_done:

    # Middle loop over k
    xorq    %rsi, %rsi            # k = 0
.L_p2_middle:
    cmpq    %rbp, %rsi
    jge     .L_p2_middle_end

    # c = rowC[k]
    vmovsd  (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # rowD = base_D + k * stride_D
    movq    %r13, %rdx
    imulq   %rsi, %r10
    addq    %r10, %rdx            # rowD in RDX

    # Vector inner loop over j (step 4)
    xorq    %r8, %r8              # j_vec = 0
.L_p2_inner_vec:
    cmpq    %r9, %r8
    jge     .L_p2_inner_scalar
    vmovupd (%rdx,%r8,8), %ymm2   # load 4 elements from D
    vmovupd (%rcx,%r8,8), %ymm3   # load 4 elements from F
    vfmadd231pd %ymm2, %ymm1, %ymm3  # ymm3 = ymm3 + ymm1 * ymm2
    vmovupd %ymm3, (%rcx,%r8,8)   # store back to F
    addq    $4, %r8
    jmp     .L_p2_inner_vec

.L_p2_inner_scalar:
    movq    128(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p2_inner_done
    leaq    (%rdx,%r8,8), %r10    # rowD_rem
    leaq    (%rcx,%r8,8), %r11    # rowF_rem
    xorq    %rdx, %rdx            # remainder index
.L_p2_inner_scalar_loop:
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rdx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_p2_inner_scalar_loop

.L_p2_inner_done:
    incq    %rsi
    jmp     .L_p2_middle
.L_p2_middle_end:

    incq    %rdi
    jmp     .L_p2_outer
.L_p2_outer_end:

    # ============================================================
    # PHASE 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Registers:
    #   RBX = ni (outer loop limit)
    #   RBP = nj (middle loop limit)
    #   R12 = base_E
    #   R13 = base_F
    #   R14 = base_G
    #   R15 = stride_E
    #   R10 = stride_F
    #   R11 = stride_G
    #   RDI = i (row index)
    #   RSI = k (reduction index)
    #   RAX = rowE pointer
    #   RCX = rowG pointer
    #   RDX = rowF pointer
    #   R8  = j_vec (inner loop counter)
    #   R9  = nl_vec (vector loop limit in elements)
    #   (nl_rem in memory at 128(%rsp))
    # ------------------------------------------------------------
    movq    56(%rsp), %rbx        # ni
    movq    64(%rsp), %rbp        # nj
    movq    96(%rsp), %r12        # base_E
    movq    16(%rsp), %r13        # base_F
    movq    40(%rsp), %r14        # base_G
    movq    64(%rsp), %r15        # stride_E
    movq    88(%rsp), %r10        # stride_F
    movq    96(%rsp), %r11        # stride_G
    movq    120(%rsp), %r9        # nl_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p3_outer:
    cmpq    %rbx, %rdi
    jge     .L_p3_outer_end

    # rowE = base_E + i * stride_E
    movq    %r12, %rax
    imulq   %rdi, %r15
    addq    %r15, %rax            # rowE in RAX

    # rowG = base_G + i * stride_G
    movq    %r14, %rcx
    imulq   %rdi, %r11
    addq    %r11, %rcx            # rowG in RCX

    # Zero rowG (nl elements)
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx    # end of vector part
    movq    %rcx, %rsi
.L_p3_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p3_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p3_zero_vec
.L_p3_zero_scalar:
    movq    128(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p3_zero_done
    leaq    (%rcx,%r9,8), %rsi    # start of remainder
.L_p3_zero_scalar_loop:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jnz     .L_p3_zero_scalar_loop
.L_p3_zero_done:

    # Middle loop over k
    xorq    %rsi, %rsi            # k = 0
.L_p3_middle:
    cmpq    %rbp, %rsi
    jge     .L_p3_middle_end

    # e = rowE[k]
    vmovsd  (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # rowF = base_F + k * stride_F
    movq    %r13, %rdx
    imulq   %rsi, %r10
    addq    %r10, %rdx            # rowF in RDX

    # Vector inner loop over j (step 4)
    xorq    %r8, %r8              # j_vec = 0
.L_p3_inner_vec:
    cmpq    %r9, %r8
    jge     .L_p3_inner_scalar
    vmovupd (%rdx,%r8,8), %ymm2   # load 4 elements from F
    vmovupd (%rcx,%r8,8), %ymm3   # load 4 elements from G
    vfmadd231pd %ymm2, %ymm1, %ymm3  # ymm3 = ymm3 + ymm1 * ymm2
    vmovupd %ymm3, (%rcx,%r8,8)   # store back to G
    addq    $4, %r8
    jmp     .L_p3_inner_vec

.L_p3_inner_scalar:
    movq    128(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p3_inner_done
    leaq    (%rdx,%r8,8), %r10    # rowF_rem
    leaq    (%rcx,%r8,8), %r11    # rowG_rem
    xorq    %rdx, %rdx            # remainder index
.L_p3_inner_scalar_loop:
    vmovsd  (%r10,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rdx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .L_p3_inner_scalar_loop

.L_p3_inner_done:
    incq    %rsi
    jmp     .L_p3_middle
.L_p3_middle_end:

    incq    %rdi
    jmp     .L_p3_outer
.L_p3_outer_end:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
