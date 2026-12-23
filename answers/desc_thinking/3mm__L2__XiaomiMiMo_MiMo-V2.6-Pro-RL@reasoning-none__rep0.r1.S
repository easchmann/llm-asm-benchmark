# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# Computes G(i,l) = sum_j E(i,j) * F(j,l)
# where E = A*B (ni x nj) and F = C*D (nj x nl).

    .section .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After prologue, stack args are at:
    # arg7 (A)  at 16(%rbp)
    # arg8 (B)  at 24(%rbp)
    # arg9 (F)  at 32(%rbp)
    # arg10 (C) at 40(%rbp)
    # arg11 (D) at 48(%rbp)
    # arg12 (G) at 56(%rbp)

    # We'll allocate 6 scratch slots on stack for longs we need later.
    subq    $48, %rsp

    # Cache arguments
    movq    %rdi, %r12        # r12 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r14        # r14 = nk
    movq    %rcx, %r15        # r15 = nl
    movq    %r8,  %rbx        # rbx = nm

    # Store pointers (as data type double* but stored as 64-bit)
    movq    %r9,        -8(%rbp)   # -8  = E
    movq    16(%rbp),   -16(%rbp)  # -16 = A
    movq    24(%rbp),   -24(%rbp)  # -24 = B
    movq    32(%rbp),   -32(%rbp)  # -32 = F
    movq    40(%rbp),   -40(%rbp)  # -40 = C
    movq    48(%rbp),   -48(%rbp)  # -48 = D
    # G at 56(%rbp)

# ---------------------------------------------------------------
# Zero out E (ni x nj)
# ---------------------------------------------------------------
    movq    -8(%rbp), %rdi       # E
    movq    %r12, %rax
    imulq   %r13, %rax           # total = ni*nj
    pxor    %xmm0, %xmm0
    movq    %rax, %rcx
zero_E:
    cmpq    $2, %rcx
    jb      zero_E1
    movaps  %xmm0, (%rdi)
    addq    $16, %rdi
    subq    $2, %rcx
    jmp     zero_E
zero_E1:
    testq   %rcx, %rcx
    jz      zero_E_Done
    movsd   %xmm0, (%rdi)
zero_E_Done:

# ---------------------------------------------------------------
# Zero out F (nj x nl)
# ---------------------------------------------------------------
    movq    -32(%rbp), %rdi      # F
    movq    %r13, %rax
    imulq   %r15, %rax
    pxor    %xmm0, %xmm0
    movq    %rax, %rcx
zero_F:
    cmpq    $2, %rcx
    jb      zero_F1
    movaps  %xmm0, (%rdi)
    addq    $16, %rdi
    subq    $2, %rcx
    jmp     zero_F
zero_F1:
    testq   %rcx, %rcx
    jz      zero_F_Done
    movsd   %xmm0, (%rdi)
zero_F_Done:

# ---------------------------------------------------------------
# E = A * B
#   E[i][j] += sum_k A[i][k] * B[k][j]
# ---------------------------------------------------------------
    xorq    %rax, %rax           # i = 0
e_i_loop:
    cmpq    %r12, %rax
    jge     e_i_done

    xorq    %r8, %r8             # k = 0
e_k_loop:
    cmpq    %r14, %r8
    jge     e_k_done

    # Compute &A[i][k]
    movq    %rax, %rdx
    imulq   %r14, %rdx           # i*nk
    addq    %r8, %rdx            # i*nk + k
    movq    -16(%rbp), %rsi      # A
    movsd   (%rsi, %rdx, 8), %xmm1   # xmm1 = A[i][k]

    # Compute base of B[k] (ptr B + k*nj*8)
    movq    %r8, %rdx
    imulq   %r13, %rdx           # k*nj
    movq    -24(%rbp), %rsi      # B
    leaq    (%rsi, %rdx, 8), %rsi  # ptr to B[k][0]

    # Compute base of E[i] (ptr E + i*nj*8)
    movq    %rax, %rdx
    imulq   %r13, %rdx           # i*nj
    movq    -8(%rbp), %rdi       # E
    leaq    (%rdi, %rdx, 8), %rdi  # ptr to E[i][0]

    # Broadcast
    unpcklpd %xmm1, %xmm1
    movapd  %xmm1, %xmm2

    # Loop j = 0..nj-1, accumulate
    xorq    %rdx, %rdx           # j
    movq    %r13, %r9
1:
    cmpq    %rdx, %r9
    jle     2f
    movlpd  (%rsi, %rdx, 8), %xmm3
    movhpd  8(%rsi, %rdx, 8), %xmm3
    mulpd   %xmm1, %xmm3
    movlpd  (%rdi, %rdx, 8), %xmm4
    movhpd  8(%rdi, %rdx, 8), %xmm4
    addpd   %xmm3, %xmm4
    movlpd  %xmm4, (%rdi, %rdx, 8)
    movhpd  %xmm4, 8(%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     1b
2:
    # Handle scalar remainder if nj odd
    movq    %r13, %r9
    decq    %r9
    cmpq    %rdx, %r9
    jl      3f
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rdi, %rdx, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi, %rdx, 8)
3:
    incq    %r8
    jmp     e_k_loop

e_k_done:
    incq    %rax
    jmp     e_i_loop
e_i_done:

# ---------------------------------------------------------------
# F = C * D
#   F[j][l] += sum_m C[j][m] * D[m][l]
# ---------------------------------------------------------------
    xorq    %rax, %rax           # j = 0
f_j_loop:
    cmpq    %r13, %rax
    jge     f_j_done

    xorq    %r8, %r8             # m = 0
f_m_loop:
    cmpq    %rbx, %r8            # rbx = nm
    jge     f_m_done

    # &C[j][m]
    movq    %rax, %rdx
    imulq   %rbx, %rdx           # j*nm
    addq    %r8, %rdx
    movq    -40(%rbp), %rsi      # C
    movsd   (%rsi, %rdx, 8), %xmm1

    # base of D[m] (D + m*nl*8)
    movq    %r8, %rdx
    imulq   %r15, %rdx           # m*nl
    movq    -48(%rbp), %rsi      # D
    leaq    (%rsi, %rdx, 8), %rsi

    # base of F[j] (F + j*nl*8)
    movq    %rax, %rdx
    imulq   %r15, %rdx           # j*nl
    movq    -32(%rbp), %rdi      # F
    leaq    (%rdi, %rdx, 8), %rdi

    unpcklpd %xmm1, %xmm1

    xorq    %rdx, %rdx
    movq    %r15, %r9
1:
    cmpq    %rdx, %r9
    jle     2f
    movlpd  (%rsi, %rdx, 8), %xmm3
    movhpd  8(%rsi, %rdx, 8), %xmm3
    mulpd   %xmm1, %xmm3
    movlpd  (%rdi, %rdx, 8), %xmm4
    movhpd  8(%rdi, %rdx, 8), %xmm4
    addpd   %xmm3, %xmm4
    movlpd  %xmm4, (%rdi, %rdx, 8)
    movhpd  %xmm4, 8(%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     1b
2:
    movq    %r15, %r9
    decq    %r9
    cmpq    %rdx, %r9
    jl      3f
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rdi, %rdx, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi, %rdx, 8)
3:
    incq    %r8
    jmp     f_m_loop

f_m_done:
    incq    %rax
    jmp     f_j_loop
f_j_done:

# ---------------------------------------------------------------
# G = E * F
#   G[i][l] = sum_j E[i][j] * F[j][l]
# ---------------------------------------------------------------
    # Zero G
    movq    56(%rbp), %rdi       # G
    movq    %r12, %rax
    imulq   %r15, %rax
    pxor    %xmm0, %xmm0
    movq    %rax, %rcx
zero_G:
    cmpq    $2, %rcx
    jb      zero_G1
    movaps  %xmm0, (%rdi)
    addq    $16, %rdi
    subq    $2, %rcx
    jmp     zero_G
zero_G1:
    testq   %rcx, %rcx
    jz      zero_G_Done
    movsd   %xmm0, (%rdi)
zero_G_Done:

    xorq    %rax, %rax           # i = 0
g_i_loop:
    cmpq    %r12, %rax
    jge     g_i_done

    xorq    %r8, %r8             # j = 0
g_j_loop:
    cmpq    %r13, %r8
    jge     g_j_done

    # &E[i][j]
    movq    %rax, %rdx
    imulq   %r13, %rdx
    addq    %r8, %rdx
    movq    -8(%rbp), %rsi
    movsd   (%rsi, %rdx, 8), %xmm1

    # base of F[j]
    movq    %r8, %rdx
    imulq   %r15, %rdx
    movq    -32(%rbp), %rsi
    leaq    (%rsi, %rdx, 8), %rsi

    # base of G[i]
    movq    %rax, %rdx
    imulq   %r15, %rdx
    movq    56(%rbp), %rdi
    leaq    (%rdi, %rdx, 8), %rdi

    unpcklpd %xmm1, %xmm1

    xorq    %rdx, %rdx
    movq    %r15, %r9
1:
    cmpq    %rdx, %r9
    jle     2f
    movlpd  (%rsi, %rdx, 8), %xmm3
    movhpd  8(%rsi, %rdx, 8), %xmm3
    mulpd   %xmm1, %xmm3
    movlpd  (%rdi, %rdx, 8), %xmm4
    movhpd  8(%rdi, %rdx, 8), %xmm4
    addpd   %xmm3, %xmm4
    movlpd  %xmm4, (%rdi, %rdx, 8)
    movhpd  %xmm4, 8(%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     1b
2:
    movq    %r15, %r9
    decq    %r9
    cmpq    %rdx, %r9
    jl      3f
    movsd   (%rsi, %rdx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rdi, %rdx, 8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi, %rdx, 8)
3:
    incq    %r8
    jmp     g_j_loop

g_j_done:
    incq    %rax
    jmp     g_i_loop
g_i_done:

    # Epilogue
    leaq    -40(%rbp), %rsp      # restore rsp (skip scratch): 5 pushes * 8 = 40
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
