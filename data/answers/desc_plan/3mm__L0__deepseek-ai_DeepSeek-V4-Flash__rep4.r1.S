    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp               # align

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
    # stack: A, B, F, C, D, G

    movq    %rdi, %rbx             # ni
    movq    %rsi, %r12             # nj
    movq    %rdx, %r13             # nk
    movq    %rcx, %r14             # nl
    movq    %r8,  %r15             # nm
    movq    %r9,  %rbp             # E

    # Load stack args: offsets after 7 pushes (6 pushes + subq) = 56 bytes added
    # Original: [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    movq    64(%rsp), %rax         # A
    movq    72(%rsp), %r9          # B
    movq    80(%rsp), %rcx         # F
    movq    88(%rsp), %rdx         # C
    movq    96(%rsp), %rsi         # D
    movq    104(%rsp), %rdi        # G

    # Store these pointers for later use
    movq    %rax, 48(%rsp)         # save A
    movq    %r9,  40(%rsp)         # save B
    movq    %rcx, 32(%rsp)         # save F
    movq    %rdx, 24(%rsp)         # save C
    movq    %rsi, 16(%rsp)         # save D
    movq    %rdi,  8(%rsp)         # save G

    # -------------------------------------------------------------
    # Compute E = A * B  (ni x nj)
    # E = rbp, A = at 48(%rsp), B = at 40(%rsp)
    movq    %rbx, %rax             # i = 0
.L1_i:
    cmpq    %rbx, %rax
    jge     .L1_done

    # A_row = A + i*nk*8
    movq    48(%rsp), %rdi
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rdi,%rcx,8), %rdi    # A_row

    # E_row = E + i*nj*8
    movq    %rbp, %rsi
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rsi,%rcx,8), %rsi    # E_row

    xorq    %rcx, %rcx             # j = 0
.L1_j:
    cmpq    %r12, %rcx
    jge     .L1_next_i

    # E[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # B_base = B
    movq    40(%rsp), %r8

    # inner loop k
    xorq    %r9, %r9               # k = 0
.L1_k:
    cmpq    %r13, %r9
    jge     .L1_next_j

    # load A[i][k] = *(A_row + k*8)
    movsd   (%rdi,%r9,8), %xmm0
    # load B[k][j] = *(B + k*nj*8 + j*8)
    movq    %r9, %r10
    imulq   %r12, %r10             # k*nj
    addq    %rcx, %r10             # +j
    movsd   (%r8,%r10,8), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   (%rdx), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)

    incq    %r9
    jmp     .L1_k
.L1_next_j:
    incq    %rcx
    jmp     .L1_j
.L1_next_i:
    incq    %rax
    jmp     .L1_i
.L1_done:

    # -------------------------------------------------------------
    # Compute F = C * D  (nj x nl)
    # C = at 24(%rsp), D = at 16(%rsp), F = at 32(%rsp)
    movq    %r12, %rax             # i = 0 (nj)
.L2_i:
    cmpq    %r12, %rax
    jge     .L2_done

    # C_row = C + i*nm*8
    movq    24(%rsp), %rdi
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rdi,%rcx,8), %rdi    # C_row

    # F_row = F + i*nl*8
    movq    32(%rsp), %rsi
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx,8), %rsi    # F_row

    xorq    %rcx, %rcx             # j = 0 (nl)
.L2_j:
    cmpq    %r14, %rcx
    jge     .L2_next_i

    # F[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # D_base = D
    movq    16(%rsp), %r8

    # inner loop k (nm)
    xorq    %r9, %r9               # k = 0
.L2_k:
    cmpq    %r15, %r9
    jge     .L2_next_j

    # load C[i][k] = *(C_row + k*8)
    movsd   (%rdi,%r9,8), %xmm0
    # load D[k][j] = *(D + k*nl*8 + j*8)
    movq    %r9, %r10
    imulq   %r14, %r10             # k*nl
    addq    %rcx, %r10             # +j
    movsd   (%r8,%r10,8), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   (%rdx), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)

    incq    %r9
    jmp     .L2_k
.L2_next_j:
    incq    %rcx
    jmp     .L2_j
.L2_next_i:
    incq    %rax
    jmp     .L2_i
.L2_done:

    # -------------------------------------------------------------
    # Compute G = E * F  (ni x nl)
    # E = rbp, F = at 32(%rsp), G = at 8(%rsp)
    movq    %rbx, %rax             # i = 0 (ni)
.L3_i:
    cmpq    %rbx, %rax
    jge     .L3_done

    # E_row = E + i*nj*8
    movq    %rbp, %rdi
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rdi,%rcx,8), %rdi    # E_row

    # G_row = G + i*nl*8
    movq    8(%rsp), %rsi
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx,8), %rsi    # G_row

    xorq    %rcx, %rcx             # j = 0 (nl)
.L3_j:
    cmpq    %r14, %rcx
    jge     .L3_next_i

    # G[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # F_base = F
    movq    32(%rsp), %r8

    # inner loop k (nj)
    xorq    %r9, %r9               # k = 0
.L3_k:
    cmpq    %r12, %r9
    jge     .L3_next_j

    # load E[i][k] = *(E_row + k*8)
    movsd   (%rdi,%r9,8), %xmm0
    # load F[k][j] = *(F + k*nl*8 + j*8)
    movq    %r9, %r10
    imulq   %r14, %r10             # k*nl
    addq    %rcx, %r10             # +j
    movsd   (%r8,%r10,8), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   (%rdx), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)

    incq    %r9
    jmp     .L3_k
.L3_next_j:
    incq    %rcx
    jmp     .L3_j
.L3_next_i:
    incq    %rax
    jmp     .L3_i
.L3_done:

    # Epilogue
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mm3, .-mm3
