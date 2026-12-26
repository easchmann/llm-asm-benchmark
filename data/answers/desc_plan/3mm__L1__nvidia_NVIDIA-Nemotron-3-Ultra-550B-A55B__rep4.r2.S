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
    subq    $256, %rsp            # spill area (keeps 16-byte alignment)

    # ------------------------------------------------------------
    # Spill layout (relative to %rsp after sub):
    #   0-39   : dimensions  ni, nj, nk, nl, nm
    #   40-96  : base pointers E, A, B, F, C, D, G
    #   96-152 : strides    A, B, E, C, D, F, G
    #   152-184: vector bounds nj_vec, nj_rem, nl_vec, nl_rem
    # ------------------------------------------------------------
    # Save register arguments
    movq    %rdi, 0(%rsp)         # ni
    movq    %rsi, 8(%rsp)         # nj
    movq    %rdx, 16(%rsp)        # nk
    movq    %rcx, 24(%rsp)        # nl
    movq    %r8,  32(%rsp)        # nm
    movq    %r9,  40(%rsp)        # base_E

    # Load stack arguments (original RSP+8 .. RSP+48, now at RSP+312 .. RSP+352)
    movq    312(%rsp), %rax       # A
    movq    320(%rsp), %rcx       # B
    movq    328(%rsp), %rdx       # F
    movq    336(%rsp), %rsi       # C
    movq    344(%rsp), %rdi       # D
    movq    352(%rsp), %r8        # G

    movq    %rax, 48(%rsp)        # base_A
    movq    %rcx, 56(%rsp)        # base_B
    movq    %rdx, 64(%rsp)        # base_F
    movq    %rsi, 72(%rsp)        # base_C
    movq    %rdi, 80(%rsp)        # base_D
    movq    %r8,  88(%rsp)        # base_G

    # ------------------------------------------------------------
    # Compute strides (bytes) = dimension * 8
    # ------------------------------------------------------------
    movq    16(%rsp), %rax        # nk
    shlq    $3, %rax
    movq    %rax, 96(%rsp)        # stride_A

    movq    8(%rsp), %rax         # nj
    shlq    $3, %rax
    movq    %rax, 104(%rsp)       # stride_B
    movq    %rax, 112(%rsp)       # stride_E

    movq    32(%rsp), %rax        # nm
    shlq    $3, %rax
    movq    %rax, 120(%rsp)       # stride_C

    movq    24(%rsp), %rax        # nl
    shlq    $3, %rax
    movq    %rax, 128(%rsp)       # stride_D
    movq    %rax, 136(%rsp)       # stride_F
    movq    %rax, 144(%rsp)       # stride_G

    # Vector bounds: nj_vec = nj & ~3, nj_rem = nj & 3
    movq    8(%rsp), %rax         # nj
    movq    %rax, %rcx
    andq    $-4, %rax
    movq    %rax, 152(%rsp)       # nj_vec (elements)
    andq    $3, %rcx
    movq    %rcx, 160(%rsp)       # nj_rem (elements)

    # nl_vec / nl_rem
    movq    24(%rsp), %rax        # nl
    movq    %rax, %rcx
    andq    $-4, %rax
    movq    %rax, 168(%rsp)       # nl_vec
    andq    $3, %rcx
    movq    %rcx, 176(%rsp)       # nl_rem

    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector

    # ============================================================
    # PHASE 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    movq    0(%rsp),  %rbx        # ni
    movq    16(%rsp), %rbp        # nk
    movq    48(%rsp), %r12        # base_A
    movq    56(%rsp), %r13        # base_B
    movq    40(%rsp), %r14        # base_E
    movq    96(%rsp), %r15        # stride_A
    movq    104(%rsp), %r10       # stride_B
    movq    112(%rsp), %r11       # stride_E
    movq    152(%rsp), %r9        # nj_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p1_outer:
    cmpq    %rbx, %rdi
    jge     .L_p1_outer_end

    # rowA = base_A + i * stride_A
    movq    %r12, %rax
    imulq   %rdi, %r15, %rax      # rowA in RAX (3-operand imul preserves stride_A)

    # rowE = base_E + i * stride_E
    movq    %r14, %rcx
    imulq   %rdi, %r11, %rcx      # rowE in RCX

    # Zero rowE (nj elements)
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx    # end of vector part
    movq    %rcx, %rsi
.L_p1_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p1_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p1_zero_vec
.L_p1_zero_scalar:
    movq    160(%rsp), %rax       # nj_rem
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
    imulq   %rsi, %r10, %rdx      # rowB in RDX

    # Vector inner loop over j (step 4 elements)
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
    movq    160(%rsp), %rax       # nj_rem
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
    movq    8(%rsp),  %rbx        # nj
    movq    32(%rsp), %rbp        # nm
    movq    72(%rsp), %r12        # base_C
    movq    80(%rsp), %r13        # base_D
    movq    64(%rsp), %r14        # base_F
    movq    120(%rsp), %r15       # stride_C
    movq    128(%rsp), %r10       # stride_D
    movq    136(%rsp), %r11       # stride_F
    movq    168(%rsp), %r9        # nl_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p2_outer:
    cmpq    %rbx, %rdi
    jge     .L_p2_outer_end

    # rowC = base_C + i * stride_C
    movq    %r12, %rax
    imulq   %rdi, %r15, %rax

    # rowF = base_F + i * stride_F
    movq    %r14, %rcx
    imulq   %rdi, %r11, %rcx

    # Zero rowF (nl elements)
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx
    movq    %rcx, %rsi
.L_p2_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p2_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p2_zero_vec
.L_p2_zero_scalar:
    movq    176(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p2_zero_done
    leaq    (%rcx,%r9,8), %rsi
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
    imulq   %rsi, %r10, %rdx

    # Vector inner loop over j
    xorq    %r8, %r8
.L_p2_inner_vec:
    cmpq    %r9, %r8
    jge     .L_p2_inner_scalar
    vmovupd (%rdx,%r8,8), %ymm2
    vmovupd (%rcx,%r8,8), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_p2_inner_vec

.L_p2_inner_scalar:
    movq    176(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p2_inner_done
    leaq    (%rdx,%r8,8), %r10
    leaq    (%rcx,%r8,8), %r11
    xorq    %rdx, %rdx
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
    movq    0(%rsp),  %rbx        # ni
    movq    8(%rsp),  %rbp        # nj
    movq    40(%rsp), %r12        # base_E
    movq    64(%rsp), %r13        # base_F
    movq    88(%rsp), %r14        # base_G
    movq    112(%rsp), %r15       # stride_E
    movq    136(%rsp), %r10       # stride_F
    movq    144(%rsp), %r11       # stride_G
    movq    168(%rsp), %r9        # nl_vec (elements)

    xorq    %rdi, %rdi            # i = 0
.L_p3_outer:
    cmpq    %rbx, %rdi
    jge     .L_p3_outer_end

    # rowE = base_E + i * stride_E
    movq    %r12, %rax
    imulq   %rdi, %r15, %rax

    # rowG = base_G + i * stride_G
    movq    %r14, %rcx
    imulq   %rdi, %r11, %rcx

    # Zero rowG (nl elements)
    movq    %rcx, %rdx
    leaq    (%rcx,%r9,8), %rdx
    movq    %rcx, %rsi
.L_p3_zero_vec:
    cmpq    %rdx, %rsi
    jge     .L_p3_zero_scalar
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .L_p3_zero_vec
.L_p3_zero_scalar:
    movq    176(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p3_zero_done
    leaq    (%rcx,%r9,8), %rsi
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
    imulq   %rsi, %r10, %rdx

    # Vector inner loop over j
    xorq    %r8, %r8
.L_p3_inner_vec:
    cmpq    %r9, %r8
    jge     .L_p3_inner_scalar
    vmovupd (%rdx,%r8,8), %ymm2
    vmovupd (%rcx,%r8,8), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L_p3_inner_vec

.L_p3_inner_scalar:
    movq    176(%rsp), %rax       # nl_rem
    testq   %rax, %rax
    jz      .L_p3_inner_done
    leaq    (%rdx,%r8,8), %r10
    leaq    (%rcx,%r8,8), %r11
    xorq    %rdx, %rdx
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
