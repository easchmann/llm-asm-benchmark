# x86-64 assembly for mm3: G = (A*B) * (C*D)
# Uses AVX2 (YMM, 4 doubles per vector). No AVX-512, no FMA.
# System V ABI, GNU assembler, AT&T syntax.

.section .text
.align 16
.globl mm3
.type mm3,@function

mm3:
    # ---------- Prologue: save callee-saved registers ----------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------- Move register arguments to callee-saved registers ----------
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm
    movq    %r9,  %rbp        # E (base pointer, used in phase 1 and 3)

    # ============================================================
    # Phase 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r14 = nk
    #   %r8  = A base, %r9 = B base, %rbp = E base
    #   %rax = strideL (nk*8), %rcx = strideR (nj*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r10 = A_row_ptr, %r11 = E_row_ptr

    movq    56(%rsp), %r8     # A
    movq    64(%rsp), %r9     # B

    movq    %r14, %rax        # nk
    salq    $3, %rax          # strideL = nk*8
    movq    %r13, %rcx        # nj
    salq    $3, %rcx          # strideR = strideO = nj*8

    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector

    xorq    %rdi, %rdi            # i = 0
.p2align 4
.L_p1_i:
    # Compute A_row_ptr = A_base + i * strideL
    movq    %rdi, %r10
    imulq   %rax, %r10
    addq    %r8, %r10             # %r10 = A_row_ptr
    # Compute E_row_ptr = E_base + i * strideO
    movq    %rdi, %r11
    imulq   %rcx, %r11
    addq    %rbp, %r11            # %r11 = E_row_ptr

    # Zero output row E[i] (vector part)
    movq    %r13, %r8
    andq    $-4, %r8              # %r8 = nj_vec
    xorq    %rdx, %rdx            # j = 0
.L_p1_zero_vec:
    vmovupd %ymm0, (%r11, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r8, %rdx
    jl      .L_p1_zero_vec
    # Zero remainder (scalar)
    movq    %r13, %r8             # nj
.L_p1_zero_sca:
    vmovsd  %xmm0, (%r11, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jl      .L_p1_zero_sca

    # Middle loop k
    xorq    %rsi, %rsi            # k = 0
.p2align 4
.L_p1_k:
    # Broadcast A[i,k] = A_row_ptr + k*8
    vbroadcastsd (%r10, %rsi, 8), %ymm1

    # Compute B_row_ptr = B_base + k * strideR
    movq    %rsi, %r8
    imulq   %rcx, %r8
    addq    %r9, %r8              # %r8 = B_row_ptr

    # Inner vector loop j
    movq    %r13, %r9
    andq    $-4, %r9              # %r9 = nj_vec
    xorq    %rdx, %rdx            # j = 0
.L_p1_j_vec:
    vmovupd (%r8, %rdx, 8), %ymm2
    vmovupd (%r11, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jl      .L_p1_j_vec

    # Remainder loop (scalar)
    movq    %r13, %r9             # nj
.L_p1_j_sca:
    vmovsd  (%r8, %rdx, 8), %xmm2
    vmovsd  (%r11, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r11, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r9, %rdx
    jl      .L_p1_j_sca

    addq    $1, %rsi
    cmpq    %r14, %rsi
    jl      .L_p1_k

    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .L_p1_i

    # ============================================================
    # Phase 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Save E base on stack (8 bytes, keep 16-byte alignment)
    subq    $8, %rsp
    movq    %rbp, (%rsp)          # save E base

    # Registers:
    #   %r13 = nj, %rbx = nm, %r15 = nl
    #   %r8  = C base, %r9 = D base, %r10 = F base
    #   %rax = strideL (nm*8), %rcx = strideR (nl*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r11 = C_row_ptr, %rbp = F_row_ptr

    movq    80(%rsp), %r8         # C (offset adjusted for subq $8)
    movq    88(%rsp), %r9         # D
    movq    72(%rsp), %r10        # F

    movq    %rbx, %rax            # nm
    salq    $3, %rax              # strideL = nm*8
    movq    %r15, %rcx            # nl
    salq    $3, %rcx              # strideR = strideO = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdi, %rdi            # i = 0
.p2align 4
.L_p2_i:
    # Compute C_row_ptr = C_base + i * strideL
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %r8, %r11             # %r11 = C_row_ptr
    # Compute F_row_ptr = F_base + i * strideO
    movq    %rdi, %rbp
    imulq   %rcx, %rbp
    addq    %r10, %rbp            # %rbp = F_row_ptr

    # Zero output row F[i] (vector part)
    movq    %r15, %r8
    andq    $-4, %r8              # %r8 = nl_vec
    xorq    %rdx, %rdx            # j = 0
.L_p2_zero_vec:
    vmovupd %ymm0, (%rbp, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r8, %rdx
    jl      .L_p2_zero_vec
    # Zero remainder (scalar)
    movq    %r15, %r8             # nl
.L_p2_zero_sca:
    vmovsd  %xmm0, (%rbp, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jl      .L_p2_zero_sca

    # Middle loop k
    xorq    %rsi, %rsi            # k = 0
.p2align 4
.L_p2_k:
    # Broadcast C[i,k] = C_row_ptr + k*8
    vbroadcastsd (%r11, %rsi, 8), %ymm1

    # Compute D_row_ptr = D_base + k * strideR
    movq    %rsi, %r8
    imulq   %rcx, %r8
    addq    %r9, %r8              # %r8 = D_row_ptr

    # Inner vector loop j
    movq    %r15, %r9
    andq    $-4, %r9              # %r9 = nl_vec
    xorq    %rdx, %rdx            # j = 0
.L_p2_j_vec:
    vmovupd (%r8, %rdx, 8), %ymm2
    vmovupd (%rbp, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rbp, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r9, %rdx
    jl      .L_p2_j_vec

    # Remainder loop (scalar)
    movq    %r15, %r9             # nl
.L_p2_j_sca:
    vmovsd  (%r8, %rdx, 8), %xmm2
    vmovsd  (%rbp, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%rbp, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r9, %rdx
    jl      .L_p2_j_sca

    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jl      .L_p2_k

    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .L_p2_i

    # Restore E base
    movq    (%rsp), %rbp
    addq    $8, %rsp

    # ============================================================
    # Phase 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r15 = nl
    #   %rbp = E base, %r10 = F base, %r11 = G base
    #   %rax = strideL (nj*8), %rcx = strideR (nl*8) = strideO
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r8  = E_row_ptr, %r9 = G_row_ptr

    movq    72(%rsp), %r10        # F
    movq    96(%rsp), %r11        # G

    movq    %r13, %rax            # nj
    salq    $3, %rax              # strideL = nj*8
    movq    %r15, %rcx            # nl
    salq    $3, %rcx              # strideR = strideO = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdi, %rdi            # i = 0
.p2align 4
.L_p3_i:
    # Compute E_row_ptr = E_base + i * strideL
    movq    %rdi, %r8
    imulq   %rax, %r8
    addq    %rbp, %r8             # %r8 = E_row_ptr
    # Compute G_row_ptr = G_base + i * strideO
    movq    %rdi, %r9
    imulq   %rcx, %r9
    addq    %r11, %r9             # %r9 = G_row_ptr

    # Zero output row G[i] (vector part)
    movq    %r15, %r11
    andq    $-4, %r11             # %r11 = nl_vec
    xorq    %rdx, %rdx            # j = 0
.L_p3_zero_vec:
    vmovupd %ymm0, (%r9, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jl      .L_p3_zero_vec
    # Zero remainder (scalar)
    movq    %r15, %r11            # nl
.L_p3_zero_sca:
    vmovsd  %xmm0, (%r9, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r11, %rdx
    jl      .L_p3_zero_sca

    # Middle loop k
    xorq    %rsi, %rsi            # k = 0
.p2align 4
.L_p3_k:
    # Broadcast E[i,k] = E_row_ptr + k*8
    vbroadcastsd (%r8, %rsi, 8), %ymm1

    # Compute F_row_ptr = F_base + k * strideR
    movq    %rsi, %r11
    imulq   %rcx, %r11
    addq    %r10, %r11            # %r11 = F_row_ptr

    # Inner vector loop j
    movq    %r15, %r8
    andq    $-4, %r8              # %r8 = nl_vec
    xorq    %rdx, %rdx            # j = 0
.L_p3_j_vec:
    vmovupd (%r11, %rdx, 8), %ymm2
    vmovupd (%r9, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r9, %rdx, 8)
    addq    $4, %rdx
    cmpq    %r8, %rdx
    jl      .L_p3_j_vec

    # Remainder loop (scalar)
    movq    %r15, %r8             # nl
.L_p3_j_sca:
    vmovsd  (%r11, %rdx, 8), %xmm2
    vmovsd  (%r9, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r9, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jl      .L_p3_j_sca

    addq    $1, %rsi
    cmpq    %r13, %rsi
    jl      .L_p3_k

    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .L_p3_i

    # ---------- Epilogue ----------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
