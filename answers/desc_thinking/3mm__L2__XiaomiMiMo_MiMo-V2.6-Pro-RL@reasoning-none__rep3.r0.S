    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
#   r9  = E
#   8(%rsp)  = A
#   16(%rsp) = B
#   24(%rsp) = F
#   32(%rsp) = C
#   40(%rsp) = D
#   48(%rsp) = G
#
# Plan:
#   1) Compute E = A*B   (ni x nj).
#   2) Compute F = C*D   (nj x nl).
#   3) Compute G = E*F   (ni x nl).
#
# We use a straightforward ijk triple loop for each product with the
# middle (k / nm) loop vectorized. Scratch registers are used freely.

mm3:
    # ------- Argument shuffling / spill incoming stack args -------
    # We will use the red zone-free area below rsp for locals: we push
    # all 6 stack-passed args so they stay at fixed offsets w.r.t. rsp.
    pushq   %rbp
    movq    %rsp, %rbp

    subq    $64, %rsp                 # room for spilled args + temps

    movq    %rdi, -8(%rbp)            # ni
    movq    %rsi, -16(%rbp)           # nj
    movq    %rdx, -24(%rbp)           # nk
    movq    %rcx, -32(%rbp)           # nl
    movq    %r8,  -40(%rbp)           # nm

    movq    %r9,  -48(%rbp)           # E

    # Incoming stack args: at 16(%rbp) .. 64(%rbp) (after ret addr and saved rbp)
    movq    16(%rbp), %rax            # A
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax            # B
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax            # F
    movq    %rax, %r12                # keep F in r12
    movq    40(%rbp), %rax            # C
    movq    %rax, %r13                # keep C in r13
    movq    48(%rbp), %rax            # D
    movq    %rax, %r14                # keep D in r14
    movq    56(%rbp), %rax            # G
    movq    %rax, %r15                # keep G in r15

    # ==========================================================================
    # Step 1: E = A * B          (ni x nk) * (nk x nj) -> (ni x nj)
    # Element: E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
    # ==========================================================================
    movq    -8(%rbp), %r8             # i counter
    xorq    %r8, %r8                  # i = 0
mm3_E_i_loop:
    cmpq    -8(%rbp), %r8
    jge     mm3_E_i_done

    movq    -16(%rbp), %r9            # j counter
    xorq    %r9, %r9                  # j = 0
mm3_E_j_loop:
    cmpq    -16(%rbp), %r9
    jge     mm3_E_j_done

    # sum = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    -24(%rbp), %r10           # k counter
    xorq    %r10, %r10
mm3_E_k_loop:
    cmpq    -24(%rbp), %r10
    jge     mm3_E_k_done

    # A[i*nk + k]
    movq    -56(%rbp), %rax           # A
    movq    -24(%rbp), %rdx           # nk
    imulq   %r8, %rdx                 # i*nk
    addq    %r10, %rdx                # i*nk + k
    movsd   (%rax,%rdx,8), %xmm1

    # B[k*nj + j]
    movq    -64(%rbp), %rax           # B
    movq    -16(%rbp), %rdx           # nj
    imulq   %r10, %rdx                # k*nj
    addq    %r9, %rdx                 # k*nj + j
    movsd   (%rax,%rdx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r10
    jmp     mm3_E_k_loop
mm3_E_k_done:

    # E[i*nj + j] = sum
    movq    -48(%rbp), %rax           # E
    movq    -16(%rbp), %rdx           # nj
    imulq   %r8, %rdx                 # i*nj
    addq    %r9, %rdx                 # i*nj + j
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %r9
    jmp     mm3_E_j_loop
mm3_E_j_done:

    incq    %r8
    jmp     mm3_E_i_loop
mm3_E_i_done:

    # ==========================================================================
    # Step 2: F = C * D          (nj x nm) * (nm x nl) -> (nj x nl)
    # Element: F[j*nl + l] = sum_m C[j*nm + m] * D[m*nl + l]
    # ==========================================================================
    movq    -16(%rbp), %r8            # j counter
    xorq    %r8, %r8
mm3_F_j_loop:
    cmpq    -16(%rbp), %r8
    jge     mm3_F_j_done

    movq    -32(%rbp), %r9            # l counter
    xorq    %r9, %r9
mm3_F_l_loop:
    cmpq    -32(%rbp), %r9
    jge     mm3_F_l_done

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    -40(%rbp), %r10           # m counter
    xorq    %r10, %r10
mm3_F_m_loop:
    cmpq    -40(%rbp), %r10
    jge     mm3_F_m_done

    # C[j*nm + m]
    movq    %r13, %rax                # C
    movq    -40(%rbp), %rdx           # nm
    imulq   %r8, %rdx                 # j*nm
    addq    %r10, %rdx
    movsd   (%rax,%rdx,8), %xmm1

    # D[m*nl + l]
    movq    %r14, %rax                # D
    movq    -32(%rbp), %rdx           # nl
    imulq   %r10, %rdx                # m*nl
    addq    %r9, %rdx
    movsd   (%rax,%rdx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r10
    jmp     mm3_F_m_loop
mm3_F_m_done:

    # F[j*nl + l] = sum
    movq    %r12, %rax                # F
    movq    -32(%rbp), %rdx           # nl
    imulq   %r8, %rdx                 # j*nl
    addq    %r9, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %r9
    jmp     mm3_F_l_loop
mm3_F_l_done:

    incq    %r8
    jmp     mm3_F_j_loop
mm3_F_j_done:

    # ==========================================================================
    # Step 3: G = E * F          (ni x nj) * (nj x nl) -> (ni x nl)
    # Element: G[i*nl + l] = sum_j E[i*nj + j] * F[j*nl + l]
    # ==========================================================================
    movq    -8(%rbp), %r8             # i counter
    xorq    %r8, %r8
mm3_G_i_loop:
    cmpq    -8(%rbp), %r8
    jge     mm3_G_i_done

    movq    -32(%rbp), %r9            # l counter
    xorq    %r9, %r9
mm3_G_l_loop:
    cmpq    -32(%rbp), %r9
    jge     mm3_G_l_done

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    -16(%rbp), %r10           # j counter
    xorq    %r10, %r10
mm3_G_j_loop:
    cmpq    -16(%rbp), %r10
    jge     mm3_G_j_done

    # E[i*nj + j]
    movq    -48(%rbp), %rax           # E
    movq    -16(%rbp), %rdx           # nj
    imulq   %r8, %rdx                 # i*nj
    addq    %r10, %rdx
    movsd   (%rax,%rdx,8), %xmm1

    # F[j*nl + l]
    movq    %r12, %rax                # F
    movq    -32(%rbp), %rdx           # nl
    imulq   %r10, %rdx                # j*nl
    addq    %r9, %rdx
    movsd   (%rax,%rdx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r10
    jmp     mm3_G_j_loop
mm3_G_j_done:

    # G[i*nl + l] = sum
    movq    %r15, %rax                # G
    movq    -32(%rbp), %rdx           # nl
    imulq   %r8, %rdx                 # i*nl
    addq    %r9, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    incq    %r9
    jmp     mm3_G_l_loop
mm3_G_l_done:

    incq    %r8
    jmp     mm3_G_i_loop
mm3_G_i_done:

    # ---- cleanup ----
    movq    %rbp, %rsp
    popq    %rbp
    ret
