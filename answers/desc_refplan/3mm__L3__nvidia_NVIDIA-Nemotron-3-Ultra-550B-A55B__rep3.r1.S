.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushes, caller's stack arguments are at:
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
    # Registers on entry (System V): rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # Red-zone slots (below %rsp, no need to adjust stack pointer):
    # -8:  q (full columns)
    # -16: r (inner dimension)
    # -24: stride_X = 8*q
    # -32: stride_Y = 8*r

.macro MATMUL p_reg base_X_reg base_Y_reg base_Z_reg
    # p_reg, base_X_reg, base_Y_reg, base_Z_reg are registers holding the values.
    # Stack slots: -8: q, -16: r, -24: stride_X, -32: stride_Y
    # Kernel registers:
    #   %rbx = i, %rbp = k, %rax = j
    #   %r12 = base_Z (constant)
    #   %r13 = current row of X
    #   %r14 = current row of Y
    #   %r15 = current row of Z
    #   %r10 = q_vec
    #   %r11 = p
    #   %ymm0 = broadcast Y[i][k]
    #   %ymm1, %ymm2 = temporaries

    movq    \base_X_reg, %r13
    movq    \base_Y_reg, %r14
    movq    \base_Z_reg, %r12
    movq    \p_reg, %r11
    xorq    %rbx, %rbx             # i = 0

.L_outer_\@:
    cmpq    %r11, %rbx
    jge     .L_outer_done_\@

    # Zero row i of X (length q)
    movq    -8(%rsp), %rax         # q
    movq    %rax, %r10
    andq    $-4, %r10              # q_vec = q & -4
    movq    %r13, %r15             # pointer to row of X
    xorq    %rax, %rax             # index = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec_\@:
    cmpq    %r10, %rax
    jge     .L_zero_scalar_\@
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec_\@
.L_zero_scalar_\@:
    cmpq    -8(%rsp), %rax
    jge     .L_zero_done_\@
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .L_zero_scalar_\@
.L_zero_done_\@:

    # k loop
    xorq    %rbp, %rbp             # k = 0
    movq    %r12, %r15             # r15 = base_Z (row 0 of Z)
.L_k_loop_\@:
    cmpq    -16(%rsp), %rbp
    jge     .L_k_done_\@

    # Broadcast Y[i][k]
    vbroadcastsd (%r14,%rbp,8), %ymm0

    # Vectorized j loop
    xorq    %rax, %rax             # j = 0
.L_j_vec_\@:
    cmpq    %r10, %rax
    jge     .L_j_scalar_\@
    vmovupd (%r15,%rax,8), %ymm1   # load Z[k][j..j+3]
    vmovupd (%r13,%rax,8), %ymm2   # load X[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = ymm1 * ymm0
    vaddpd  %ymm1, %ymm2, %ymm2    # ymm2 = ymm2 + ymm1
    vmovupd %ymm2, (%r13,%rax,8)   # store X[i][j..j+3]
    addq    $4, %rax
    jmp     .L_j_vec_\@

.L_j_scalar_\@:
    cmpq    -8(%rsp), %rax
    jge     .L_j_done_\@
    movsd   (%r15,%rax,8), %xmm1   # load Z[k][j]
    mulsd   %xmm0, %xmm1           # xmm1 *= Y[i][k]
    addsd   (%r13,%rax,8), %xmm1   # xmm1 += X[i][j]
    movsd   %xmm1, (%r13,%rax,8)   # store X[i][j]
    incq    %rax
    jmp     .L_j_scalar_\@
.L_j_done_\@:

    incq    %rbp
    addq    -24(%rsp), %r15        # r15 += stride_X (next row of Z)
    jmp     .L_k_loop_\@
.L_k_done_\@:

    # Advance to next row i
    incq    %rbx
    addq    -24(%rsp), %r13        # r13 += stride_X
    addq    -32(%rsp), %r14        # r14 += stride_Y
    jmp     .L_outer_\@
.L_outer_done_\@:
.endm

# ------------------------------------------------------------
# Product 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
# p = ni (rdi), r = nk (rdx), q = nj (rsi)
# base_X = E (r9), base_Y = A (56(%rsp)), base_Z = B (64(%rsp))
    movq    %rsi, -8(%rsp)         # q = nj
    movq    %rdx, -16(%rsp)        # r = nk
    leaq    (,%rsi,8), %rax        # 8*nj
    movq    %rax, -24(%rsp)        # stride_X = 8*q
    leaq    (,%rdx,8), %rax        # 8*nk
    movq    %rax, -32(%rsp)        # stride_Y = 8*r
    movq    56(%rsp), %r10         # A -> r10
    movq    64(%rsp), %r11         # B -> r11
    MATMUL %rdi %r9 %r10 %r11

# ------------------------------------------------------------
# Product 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
# p = nj (rsi), r = nm (r8), q = nl (rcx)
# base_X = F (72(%rsp)), base_Y = C (80(%rsp)), base_Z = D (88(%rsp))
    movq    %rcx, -8(%rsp)         # q = nl
    movq    %r8, -16(%rsp)         # r = nm
    leaq    (,%rcx,8), %rax        # 8*nl
    movq    %rax, -24(%rsp)        # stride_X = 8*q
    leaq    (,%r8,8), %rax         # 8*nm
    movq    %rax, -32(%rsp)        # stride_Y = 8*r
    movq    72(%rsp), %r10         # F -> r10
    movq    80(%rsp), %r11         # C -> r11
    movq    88(%rsp), %r12         # D -> r12
    MATMUL %rsi %r10 %r11 %r12

# ------------------------------------------------------------
# Product 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
# p = ni (rdi), r = nj (rsi), q = nl (rcx)
# base_X = G (96(%rsp)), base_Y = E (r9), base_Z = F (72(%rsp))
    movq    %rcx, -8(%rsp)         # q = nl
    movq    %rsi, -16(%rsp)        # r = nj
    leaq    (,%rcx,8), %rax        # 8*nl
    movq    %rax, -24(%rsp)        # stride_X = 8*q
    leaq    (,%rsi,8), %rax        # 8*nj
    movq    %rax, -32(%rsp)        # stride_Y = 8*r
    movq    96(%rsp), %r10         # G -> r10
    movq    72(%rsp), %r11         # F -> r11
    MATMUL %rdi %r10 %r9 %r11

# Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm3, .-mm3
