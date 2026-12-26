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

    # Stack layout after 6 pushes (48 bytes):
    #   0(%rsp)   = saved r15
    #   8(%rsp)   = saved r14
    #   16(%rsp)  = saved r13
    #   24(%rsp)  = saved r12
    #   32(%rsp)  = saved rbp
    #   40(%rsp)  = saved rbx
    #   48(%rsp)  = return address
    #   56(%rsp)  = A (7th arg)
    #   64(%rsp)  = B (8th arg)
    #   72(%rsp)  = F (9th arg)
    #   80(%rsp)  = C (10th arg)
    #   88(%rsp)  = D (11th arg)
    #   96(%rsp)  = G (12th arg)

    # ============================================================
    # Phase 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r14 = nk
    #   %rbp = E base
    #   %rax = strideA (nk*8), %rcx = strideB = strideE (nj*8)
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r8  = A_row_ptr, %r9 = B_row_ptr, %r10 = E_row_ptr
    #   %r11 = vec_count, %r10 = rem_count (reuse)

    movq    %r14, %rax
    salq    $3, %rax                # strideA = nk*8
    movq    %r13, %rcx
    salq    $3, %rcx                # strideB = strideE = nj*8

    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector

    xorq    %rdi, %rdi              # i = 0
.p2align 4
.L_p1_i:
    # A_row_ptr = A + i*strideA
    movq    56(%rsp), %r8           # A base
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %r11, %r8               # %r8 = A_row_ptr

    # E_row_ptr = E + i*strideE
    movq    %rbp, %r10              # E base
    movq    %rdi, %r11
    imulq   %rcx, %r11
    addq    %r11, %r10              # %r10 = E_row_ptr

    # Zero output row E[i] using scalar stores
    xorq    %rdx, %rdx
.L_p1_zero:
    vmovsd  %xmm0, (%r10, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r13, %rdx
    jl      .L_p1_zero

    # Middle loop k
    xorq    %rsi, %rsi              # k = 0
.p2align 4
.L_p1_k:
    # Broadcast A[i,k] = A_row_ptr + k*8
    vbroadcastsd (%r8, %rsi, 8), %ymm1

    # B_row_ptr = B + k*strideB
    movq    64(%rsp), %r9           # B base
    movq    %rsi, %r11
    imulq   %rcx, %r11
    addq    %r11, %r9               # %r9 = B_row_ptr

    # Vectorized inner loop: process 4 columns at a time
    movq    %r13, %r11
    shrq    $2, %r11                # %r11 = nj/4 (vector iteration count)
    movq    %r13, %r10
    andq    $3, %r10                # %r10 = nj%4 (remainder count)
    xorq    %rdx, %rdx              # j = 0 (column index in doubles)

    testq   %r11, %r11
    je      .L_p1_rem               # skip vector loop if nj < 4
.p2align 4
.L_p1_vec:
    vmovupd (%r9, %rdx, 8), %ymm2
    vmovupd (%r10, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)
    addq    $4, %rdx
    decq    %r11
    jne     .L_p1_vec

.L_p1_rem:
    testq   %r10, %r10
    je      .L_p1_k_next
.L_p1_sca:
    vmovsd  (%r9, %rdx, 8), %xmm2
    vmovsd  (%r10, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r10, %rdx, 8)
    addq    $1, %rdx
    decq    %r10
    jne     .L_p1_sca

.L_p1_k_next:
    addq    $1, %rsi
    cmpq    %r14, %rsi
    jl      .L_p1_k

    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .L_p1_i

    # ============================================================
    # Phase 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    # Registers:
    #   %r13 = nj, %rbx = nm, %r15 = nl
    #   %rax = strideC (nm*8), %rcx = strideD = strideF (nl*8)
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r8  = C_row_ptr, %r9 = D_row_ptr, %r10 = F_row_ptr
    #   %r11 = vec_count, %r10 = rem_count (reuse)

    movq    %rbx, %rax
    salq    $3, %rax                # strideC = nm*8
    movq    %r15, %rcx
    salq    $3, %rcx                # strideD = strideF = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rdi, %rdi              # i = 0
.p2align 4
.L_p2_i:
    # C_row_ptr = C + i*strideC
    movq    80(%rsp), %r8           # C base
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %r11, %r8               # %r8 = C_row_ptr

    # F_row_ptr = F + i*strideF
    movq    72(%rsp), %r10          # F base
    movq    %rdi, %r11
    imulq   %rcx, %r11
    addq    %r11, %r10              # %r10 = F_row_ptr

    # Zero output row F[i] (scalar)
    xorq    %rdx, %rdx
.L_p2_zero:
    vmovsd  %xmm0, (%r10, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r15, %rdx
    jl      .L_p2_zero

    # Middle loop k
    xorq    %rsi, %rsi              # k = 0
.p2align 4
.L_p2_k:
    # Broadcast C[i,k] = C_row_ptr + k*8
    vbroadcastsd (%r8, %rsi, 8), %ymm1

    # D_row_ptr = D + k*strideD
    movq    88(%rsp), %r9           # D base
    movq    %rsi, %r11
    imulq   %rcx, %r11
    addq    %r11, %r9               # %r9 = D_row_ptr

    # Vectorized inner loop
    movq    %r15, %r11
    shrq    $2, %r11                # nl/4
    movq    %r15, %r10
    andq    $3, %r10                # nl%4
    xorq    %rdx, %rdx

    testq   %r11, %r11
    je      .L_p2_rem
.p2align 4
.L_p2_vec:
    vmovupd (%r9, %rdx, 8), %ymm2
    vmovupd (%r10, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)
    addq    $4, %rdx
    decq    %r11
    jne     .L_p2_vec

.L_p2_rem:
    testq   %r10, %r10
    je      .L_p2_k_next
.L_p2_sca:
    vmovsd  (%r9, %rdx, 8), %xmm2
    vmovsd  (%r10, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r10, %rdx, 8)
    addq    $1, %rdx
    decq    %r10
    jne     .L_p2_sca

.L_p2_k_next:
    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jl      .L_p2_k

    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .L_p2_i

    # ============================================================
    # Phase 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    # Registers:
    #   %r12 = ni, %r13 = nj, %r15 = nl
    #   %rbp = E base, %r9 = F base (from stack)
    #   %rax = strideE (nj*8), %rcx = strideF = strideG (nl*8)
    #   %rdi = i, %rsi = k, %rdx = j
    #   %r8  = E_row_ptr, %r10 = G_row_ptr, %r11 = F_row_ptr
    #   %r11 = vec_count, %r10 = rem_count (reuse)

    movq    %r13, %rax
    salq    $3, %rax                # strideE = nj*8
    movq    %r15, %rcx
    salq    $3, %rcx                # strideF = strideG = nl*8

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    72(%rsp), %r9           # F base

    xorq    %rdi, %rdi              # i = 0
.p2align 4
.L_p3_i:
    # E_row_ptr = E + i*strideE
    movq    %rbp, %r8               # E base
    movq    %rdi, %r11
    imulq   %rax, %r11
    addq    %r11, %r8               # %r8 = E_row_ptr

    # G_row_ptr = G + i*strideG
    movq    96(%rsp), %r10          # G base
    movq    %rdi, %r11
    imulq   %rcx, %r11
    addq    %r11, %r10              # %r10 = G_row_ptr

    # Zero output row G[i] (scalar)
    xorq    %rdx, %rdx
.L_p3_zero:
    vmovsd  %xmm0, (%r10, %rdx, 8)
    addq    $1, %rdx
    cmpq    %r15, %rdx
    jl      .L_p3_zero

    # Middle loop k
    xorq    %rsi, %rsi              # k = 0
.p2align 4
.L_p3_k:
    # Broadcast E[i,k] = E_row_ptr + k*8
    vbroadcastsd (%r8, %rsi, 8), %ymm1

    # F_row_ptr = F_base + k*strideF
    movq    %rsi, %r11
    imulq   %rcx, %r11
    addq    %r9, %r11               # %r11 = F_row_ptr

    # Vectorized inner loop
    movq    %r15, %r11
    shrq    $2, %r11                # nl/4
    movq    %r15, %r10
    andq    $3, %r10                # nl%4
    xorq    %rdx, %rdx

    testq   %r11, %r11
    je      .L_p3_rem
.p2align 4
.L_p3_vec:
    vmovupd (%r11, %rdx, 8), %ymm2
    vmovupd (%r10, %rdx, 8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r10, %rdx, 8)
    addq    $4, %rdx
    decq    %r11
    jne     .L_p3_vec

.L_p3_rem:
    testq   %r10, %r10
    je      .L_p3_k_next
.L_p3_sca:
    vmovsd  (%r11, %rdx, 8), %xmm2
    vmovsd  (%r10, %rdx, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm3
    vmovsd  %xmm3, (%r10, %rdx, 8)
    addq    $1, %rdx
    decq    %r10
    jne     .L_p3_sca

.L_p3_k_next:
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
