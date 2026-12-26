.section .text
.align 16
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Load stack arguments (B, C, D) into r10, r11, r12
    # Stack layout after 6 pushes (48 bytes):
    #   56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D
    # ------------------------------------------------------------
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # ------------------------------------------------------------
    # Register assignment at this point:
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl
    #   r8  = tmp (base), r9  = A (base)
    #   r10 = B (base), r11 = C (base), r12 = D (base)
    #   xmm0 = alpha, xmm1 = beta
    # ------------------------------------------------------------

    # Broadcast beta to ymm3 for vector scaling in phase 2
    vbroadcastsd %xmm1, %ymm3

    # Save A base in r14 (will be used as row pointer in phase 1)
    movq    %r9, %r14

    # Compute strides and limits for phase 1
    movq    %rsi, %r11          # nj
    shlq    $3, %r11            # r11 = 8*nj (stride for tmp and B rows)
    movq    %rdx, %r12          # nk
    shlq    $3, %r12            # r12 = 8*nk (stride for A rows)
    movq    %rsi, %r9
    andq    $-4, %r9            # nj & -4 (elements)
    shlq    $3, %r9             # r9 = (nj & -4) * 8  (vector byte limit)
    # Zero vector for initialization
    vxorpd  %ymm4, %ymm4, %ymm4

    # Initialize row pointers for phase 1
    movq    %r8, %r13           # tmp row pointer (starts at tmp base)
    xorq    %rbx, %rbx          # i = 0

# ============================================================
# Phase 1: tmp = alpha * A * B
# ============================================================
.phase1_i_loop:
    # Zero tmp row (r13, length nj)
    # Vector part
    testq   %r9, %r9
    jz      .phase1_zero_scalar
    xorq    %rax, %rax
.phase1_zero_vec:
    vmovupd %ymm4, (%r13, %rax)
    addq    $32, %rax
    cmpq    %r9, %rax
    jne     .phase1_zero_vec

.phase1_zero_scalar:
    # Scalar tail: rax already at vector limit, go to nj*8 = r11
    cmpq    %r11, %rax
    je      .phase1_zero_done
    vmovq   %xmm4, (%r13, %rax)
    addq    $8, %rax
    jmp     .phase1_zero_scalar
.phase1_zero_done:

    # Loop over k
    xorq    %rbp, %rbp          # k = 0
    movq    %r10, %r15          # B row pointer (row 0)
.phase1_k_loop:
    # Load alpha * A[i][k] and broadcast
    vmovsd  (%r14, %rbp, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized j loop
    testq   %r9, %r9
    jz      .phase1_k_scalar
    xorq    %rax, %rax
.phase1_k_vec:
    vmovupd (%r15, %rax), %ymm5         # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5         # multiply by alpha*A[i][k]
    vaddpd  (%r13, %rax), %ymm5, %ymm5  # add to tmp[i][j..j+3]
    vmovupd %ymm5, (%r13, %rax)         # store back
    addq    $32, %rax
    cmpq    %r9, %rax
    jne     .phase1_k_vec

.phase1_k_scalar:
    # Scalar tail: rax at vector limit, go to nj*8 = r11
    cmpq    %r11, %rax
    je      .phase1_k_scalar_done
    vmovsd  (%r15, %rax), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r13, %rax), %xmm5, %xmm5
    vmovsd  %xmm5, (%r13, %rax)
    addq    $8, %rax
    jmp     .phase1_k_scalar
.phase1_k_scalar_done:

    # Next k
    addq    $1, %rbp
    addq    %r11, %r15          # advance B row pointer by 8*nj
    cmpq    %rdx, %rbp          # compare k with nk
    jne     .phase1_k_loop

    # Next i
    addq    %r11, %r13          # advance tmp row pointer by 8*nj
    addq    %r12, %r14          # advance A row pointer by 8*nk
    addq    $1, %rbx
    cmpq    %rdi, %rbx          # compare i with ni
    jne     .phase1_i_loop

# ============================================================
# Phase 2: D = beta * D + tmp * C
# ============================================================
    # Reload C and D bases from stack
    movq    64(%rsp), %r11      # C base
    movq    72(%rsp), %r12      # D base

    # Compute strides and limits for phase 2 from preserved size registers
    # rsi = nj, rcx = nl
    movq    %rsi, %rdx
    shlq    $3, %rdx            # rdx = 8*nj (stride for tmp rows)
    movq    %rcx, %r10
    shlq    $3, %r10            # r10 = 8*nl (stride for C and D rows)
    movq    %rcx, %r9
    andq    $-4, %r9
    shlq    $3, %r9             # r9 = (nl & -4) * 8 (vector byte limit)

    # Initialize row pointers
    movq    %r8, %r13           # tmp row pointer = tmp base
    movq    %r12, %r14          # D row pointer = D base
    xorq    %rbx, %rbx          # i = 0

.phase2_i_loop:
    # Scale D row by beta (vector part)
    testq   %r9, %r9
    jz      .phase2_scale_scalar
    xorq    %rax, %rax
.phase2_scale_vec:
    vmovupd (%r14, %rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax)
    addq    $32, %rax
    cmpq    %r9, %rax
    jne     .phase2_scale_vec

.phase2_scale_scalar:
    cmpq    %r10, %rax
    je      .phase2_scale_done
    vmovsd  (%r14, %rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax)
    addq    $8, %rax
    jmp     .phase2_scale_scalar
.phase2_scale_done:

    # Loop over j (0 .. nj-1)
    xorq    %rbp, %rbp          # j = 0
    movq    %r11, %r15          # C row pointer (row 0)
.phase2_j_loop:
    # Broadcast tmp[i][j]
    vmovsd  (%r13, %rbp, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized l loop
    testq   %r9, %r9
    jz      .phase2_j_scalar
    xorq    %rax, %rax
.phase2_j_vec:
    vmovupd (%r15, %rax), %ymm5         # load C[j][l..l+3]
    vmulpd  %ymm2, %ymm5, %ymm5         # multiply by tmp[i][j]
    vaddpd  (%r14, %rax), %ymm5, %ymm5  # add to D[i][l..l+3]
    vmovupd %ymm5, (%r14, %rax)         # store back
    addq    $32, %rax
    cmpq    %r9, %rax
    jne     .phase2_j_vec

.phase2_j_scalar:
    cmpq    %r10, %rax
    je      .phase2_j_scalar_done
    vmovsd  (%r15, %rax), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r14, %rax), %xmm5, %xmm5
    vmovsd  %xmm5, (%r14, %rax)
    addq    $8, %rax
    jmp     .phase2_j_scalar
.phase2_j_scalar_done:

    # Next j
    addq    $1, %rbp
    addq    %r10, %r15          # advance C row pointer by 8*nl
    cmpq    %rsi, %rbp          # compare j with nj
    jne     .phase2_j_loop

    # Next i
    addq    %rdx, %r13          # advance tmp row pointer by 8*nj
    addq    %r10, %r14          # advance D row pointer by 8*nl
    addq    $1, %rbx
    cmpq    %rdi, %rbx          # compare i with ni
    jne     .phase2_i_loop

# ------------------------------------------------------------
# Epilogue
# ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
