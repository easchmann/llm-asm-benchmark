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
    subq    $64, %rsp               # local storage for pointers

    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: [rsp+120]=A, [rsp+128]=B, [rsp+136]=F, [rsp+144]=C, [rsp+152]=D, [rsp+160]=G

    movq    %rdi, %rbx              # ni
    movq    %rsi, %r12              # nj
    movq    %rdx, %r13              # nk
    movq    %rcx, %r14              # nl
    movq    %r8,  %r15              # nm
    movq    %r9,  %rbp              # E

    # Load stack args
    movq    120(%rsp), %rax         # A
    movq    %rax, 0(%rsp)           # store A
    movq    128(%rsp), %rax         # B
    movq    %rax, 8(%rsp)           # store B
    movq    136(%rsp), %rax         # F
    movq    %rax, 16(%rsp)          # store F
    movq    144(%rsp), %rax         # C
    movq    %rax, 24(%rsp)          # store C
    movq    152(%rsp), %rax         # D
    movq    %rax, 32(%rsp)          # store D
    movq    160(%rsp), %rax         # G
    movq    %rax, 40(%rsp)          # store G

    # ------------------------------------------------------------------
    # Loop 1: E = A * B   (ni x nj)
    # E = %rbp, A = 0(%rsp), B = 8(%rsp)
    xorq    %rax, %rax              # i = 0
.L1_i:
    cmpq    %rbx, %rax
    jge     .L1_done

    # A_row = A + i*nk*8
    movq    0(%rsp), %rdi
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rdi,%rcx,8), %rdi     # A_row

    # E_row = E + i*nj*8
    movq    %rbp, %rsi
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rsi,%rcx,8), %rsi     # E_row

    xorq    %rcx, %rcx              # j = 0
.L1_j:
    cmpq    %r12, %rcx
    jge     .L1_next_i

    # E[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # B_base = B
    movq    8(%rsp), %r8

    # inner k
    xorq    %r9, %r9                # k = 0
.L1_k:
    cmpq    %r13, %r9
    jge     .L1_next_j

    movsd   (%rdi,%r9,8), %xmm0     # A[i][k]
    movq    %r9, %r10
    imulq   %r12, %r10              # k*nj
    addq    %rcx, %r10              # +j
    movsd   (%r8,%r10,8), %xmm1     # B[k][j]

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

    # ------------------------------------------------------------------
    # Loop 2: F = C * D   (nj x nl)
    # C = 24(%rsp), D = 32(%rsp), F = 16(%rsp)
    xorq    %rax, %rax              # i = 0 (nj)
.L2_i:
    cmpq    %r12, %rax
    jge     .L2_done

    # C_row = C + i*nm*8
    movq    24(%rsp), %rdi
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rdi,%rcx,8), %rdi     # C_row

    # F_row = F + i*nl*8
    movq    16(%rsp), %rsi
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx,8), %rsi     # F_row

    xorq    %rcx, %rcx              # j = 0 (nl)
.L2_j:
    cmpq    %r14, %rcx
    jge     .L2_next_i

    # F[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # D_base = D
    movq    32(%rsp), %r8

    xorq    %r9, %r9                # k = 0 (nm)
.L2_k:
    cmpq    %r15, %r9
    jge     .L2_next_j

    movsd   (%rdi,%r9,8), %xmm0     # C[i][k]
    movq    %r9, %r10
    imulq   %r14, %r10              # k*nl
    addq    %rcx, %r10              # +j
    movsd   (%r8,%r10,8), %xmm1     # D[k][j]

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

    # ------------------------------------------------------------------
    # Loop 3: G = E * F   (ni x nl)
    # E = %rbp, F = 16(%rsp), G = 40(%rsp)
    xorq    %rax, %rax              # i = 0 (ni)
.L3_i:
    cmpq    %rbx, %rax
    jge     .L3_done

    # E_row = E + i*nj*8
    movq    %rbp, %rdi
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rdi,%rcx,8), %rdi     # E_row

    # G_row = G + i*nl*8
    movq    40(%rsp), %rsi
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx,8), %rsi     # G_row

    xorq    %rcx, %rcx              # j = 0 (nl)
.L3_j:
    cmpq    %r14, %rcx
    jge     .L3_next_i

    # G[i][j] = 0
    movq    %rsi, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # F_base = F
    movq    16(%rsp), %r8

    xorq    %r9, %r9                # k = 0 (nj)
.L3_k:
    cmpq    %r12, %r9
    jge     .L3_next_j

    movsd   (%rdi,%r9,8), %xmm0     # E[i][k]
    movq    %r9, %r10
    imulq   %r14, %r10              # k*nl
    addq    %rcx, %r10              # +j
    movsd   (%r8,%r10,8), %xmm1     # F[k][j]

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
    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mm3, .-mm3
