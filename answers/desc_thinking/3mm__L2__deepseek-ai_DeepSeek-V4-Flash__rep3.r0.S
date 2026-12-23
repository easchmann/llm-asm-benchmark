    .text
    .globl mm3
    .type mm3, @function

mm3:
    # System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
    #           stack: A at 8(%rsp), B at 16(%rsp), F at 24(%rsp),
    #                  C at 32(%rsp), D at 40(%rsp), G at 48(%rsp)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8, %rbx          # nm

    # Load pointers from stack
    movq    8(%rbp), %rax      # A
    movq    %rax, -8(%rbp)     # local A
    movq    16(%rbp), %rax     # B
    movq    %rax, -16(%rbp)    # local B
    movq    24(%rbp), %rax     # F
    movq    %rax, -24(%rbp)    # local F
    movq    32(%rbp), %rax     # C
    movq    %rax, -32(%rbp)    # local C
    movq    40(%rbp), %rax     # D
    movq    %rax, -40(%rbp)    # local D
    movq    48(%rbp), %rax     # G
    movq    %rax, -48(%rbp)    # local G

    # E is in r9 (already a pointer)
    movq    %r9, -56(%rbp)     # local E

    # ---------- Compute E = A * B (ni x nk times nk x nj => ni x nj) ----------
    movq    -8(%rbp), %rax     # A
    movq    -16(%rbp), %rcx    # B
    movq    -56(%rbp), %rdx    # E

    xorq    %r8, %r8           # i = 0
.L_loop_i_E:
    cmpq    %r12, %r8
    jge     .L_done_E
    xorq    %r9, %r9           # j = 0
.L_loop_j_E:
    cmpq    %r13, %r9
    jge     .L_next_i_E

    # compute dot product for E[i][j]
    xorps   %xmm0, %xmm0       # sum = 0
    xorq    %r10, %r10         # k = 0
.L_loop_k_E:
    cmpq    %r14, %r10
    jge     .L_store_E

    # A[i][k] = A[i*nk + k]
    imulq   %r14, %r8
    addq    %r10, %r8
    movsd   (%rax,%r8,8), %xmm1
    subq    %r10, %r8
    subq    %r14, %r8          # restore i*nk

    # B[k][j] = B[k*nj + j]
    imulq   %r13, %r10
    addq    %r9, %r10
    movsd   (%rcx,%r10,8), %xmm2
    subq    %r9, %r10
    subq    %r13, %r10         # restore k*nj

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_loop_k_E

.L_store_E:
    # E[i][j] = E[i*nj + j]
    imulq   %r13, %r8
    addq    %r9, %r8
    movsd   %xmm0, (%rdx,%r8,8)
    subq    %r9, %r8
    subq    %r13, %r8          # restore i*nj

    incq    %r9
    jmp     .L_loop_j_E

.L_next_i_E:
    incq    %r8
    jmp     .L_loop_i_E

.L_done_E:

    # ---------- Compute F = C * D (nj x nm times nm x nl => nj x nl) ----------
    movq    -32(%rbp), %rax    # C
    movq    -40(%rbp), %rcx    # D
    movq    -24(%rbp), %rdx    # F

    xorq    %r8, %r8           # i = 0
.L_loop_i_F:
    cmpq    %r13, %r8
    jge     .L_done_F
    xorq    %r9, %r9           # j = 0
.L_loop_j_F:
    cmpq    %r15, %r9
    jge     .L_next_i_F

    xorps   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.L_loop_k_F:
    cmpq    %rbx, %r10
    jge     .L_store_F

    # C[i][k] = C[i*nm + k]
    imulq   %rbx, %r8
    addq    %r10, %r8
    movsd   (%rax,%r8,8), %xmm1
    subq    %r10, %r8
    subq    %rbx, %r8

    # D[k][j] = D[k*nl + j]
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   (%rcx,%r10,8), %xmm2
    subq    %r9, %r10
    subq    %r15, %r10

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_loop_k_F

.L_store_F:
    # F[i][j] = F[i*nl + j]
    imulq   %r15, %r8
    addq    %r9, %r8
    movsd   %xmm0, (%rdx,%r8,8)
    subq    %r9, %r8
    subq    %r15, %r8

    incq    %r9
    jmp     .L_loop_j_F

.L_next_i_F:
    incq    %r8
    jmp     .L_loop_i_F

.L_done_F:

    # ---------- Compute G = E * F (ni x nj times nj x nl => ni x nl) ----------
    movq    -56(%rbp), %rax    # E
    movq    -24(%rbp), %rcx    # F
    movq    -48(%rbp), %rdx    # G

    xorq    %r8, %r8           # i = 0
.L_loop_i_G:
    cmpq    %r12, %r8
    jge     .L_done_G
    xorq    %r9, %r9           # j = 0
.L_loop_j_G:
    cmpq    %r15, %r9
    jge     .L_next_i_G

    xorps   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.L_loop_k_G:
    cmpq    %r13, %r10
    jge     .L_store_G

    # E[i][k] = E[i*nj + k]
    imulq   %r13, %r8
    addq    %r10, %r8
    movsd   (%rax,%r8,8), %xmm1
    subq    %r10, %r8
    subq    %r13, %r8

    # F[k][j] = F[k*nl + j]
    imulq   %r15, %r10
    addq    %r9, %r10
    movsd   (%rcx,%r10,8), %xmm2
    subq    %r9, %r10
    subq    %r15, %r10

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_loop_k_G

.L_store_G:
    # G[i][j] = G[i*nl + j]
    imulq   %r15, %r8
    addq    %r9, %r8
    movsd   %xmm0, (%rdx,%r8,8)
    subq    %r9, %r8
    subq    %r15, %r8

    incq    %r9
    jmp     .L_loop_j_G

.L_next_i_G:
    incq    %r8
    jmp     .L_loop_i_G

.L_done_G:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
