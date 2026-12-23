    .text
    .globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Store dimensions
    movq %rdi, %rbx    # ni
    movq %rsi, %r12    # nj
    movq %rdx, %r13    # nk
    movq %rcx, %r14    # nl
    movq %r8, %r15     # nm

    # Store pointers
    movq %r9, -8(%rbp)          # E
    movq 16(%rbp), %rax
    movq %rax, -16(%rbp)        # A
    movq 24(%rbp), %rax
    movq %rax, -24(%rbp)        # B
    movq 32(%rbp), %rax
    movq %rax, -32(%rbp)        # F
    movq 40(%rbp), %rax
    movq %rax, -40(%rbp)        # C
    movq 48(%rbp), %rax
    movq %rax, -48(%rbp)        # D
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)        # G

    # Compute E = A * B   (ni x nj = ni x nk * nk x nj)
    movq $0, %rdi               # i = 0
.L_outer_E:
    cmpq %rbx, %rdi             # i < ni?
    jge .L_end_outer_E
    movq $0, %rsi               # j = 0
.L_inner_E:
    cmpq %r12, %rsi             # j < nj?
    jge .L_end_inner_E
    xorpd %xmm0, %xmm0          # sum = 0
    movq $0, %rdx               # k = 0
.L_k_E:
    cmpq %r13, %rdx             # k < nk?
    jge .L_end_k_E
    # A[i][k]
    movq -16(%rbp), %rax        # A
    imulq %r13, %rdi, %r8       # i * nk
    addq %rdx, %r8              # + k
    movsd (%rax,%r8,8), %xmm1
    # B[k][j]
    movq -24(%rbp), %rax        # B
    imulq %r12, %rdx, %r8       # k * nj
    addq %rsi, %r8              # + j
    movsd (%rax,%r8,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    jmp .L_k_E
.L_end_k_E:
    # E[i][j] = sum
    movq -8(%rbp), %rax         # E
    imulq %r12, %rdi, %r8       # i * nj
    addq %rsi, %r8              # + j
    movsd %xmm0, (%rax,%r8,8)
    incq %rsi
    jmp .L_inner_E
.L_end_inner_E:
    incq %rdi
    jmp .L_outer_E
.L_end_outer_E:

    # Compute F = C * D   (nj x nl = nj x nm * nm x nl)
    movq $0, %rdi               # i = 0 (row index)
.L_outer_F:
    cmpq %r12, %rdi             # i < nj?
    jge .L_end_outer_F
    movq $0, %rsi               # j = 0 (col index)
.L_inner_F:
    cmpq %r14, %rsi             # j < nl?
    jge .L_end_inner_F
    xorpd %xmm0, %xmm0          # sum = 0
    movq $0, %rdx               # m = 0
.L_m_F:
    cmpq %r15, %rdx             # m < nm?
    jge .L_end_m_F
    # C[i][m]
    movq -40(%rbp), %rax        # C
    imulq %r15, %rdi, %r8       # i * nm
    addq %rdx, %r8              # + m
    movsd (%rax,%r8,8), %xmm1
    # D[m][j]
    movq -48(%rbp), %rax        # D
    imulq %r14, %rdx, %r8       # m * nl
    addq %rsi, %r8              # + j
    movsd (%rax,%r8,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    jmp .L_m_F
.L_end_m_F:
    # F[i][j] = sum
    movq -32(%rbp), %rax        # F
    imulq %r14, %rdi, %r8       # i * nl
    addq %rsi, %r8              # + j
    movsd %xmm0, (%rax,%r8,8)
    incq %rsi
    jmp .L_inner_F
.L_end_inner_F:
    incq %rdi
    jmp .L_outer_F
.L_end_outer_F:

    # Compute G = E * F   (ni x nl = ni x nj * nj x nl)
    movq $0, %rdi               # i = 0
.L_outer_G:
    cmpq %rbx, %rdi             # i < ni?
    jge .L_end_outer_G
    movq $0, %rsi               # j = 0 (col index)
.L_inner_G:
    cmpq %r14, %rsi             # j < nl?
    jge .L_end_inner_G
    xorpd %xmm0, %xmm0          # sum = 0
    movq $0, %rdx               # k = 0 (inner index over nj)
.L_k_G:
    cmpq %r12, %rdx             # k < nj?
    jge .L_end_k_G
    # E[i][k]
    movq -8(%rbp), %rax         # E
    imulq %r12, %rdi, %r8       # i * nj
    addq %rdx, %r8              # + k
    movsd (%rax,%r8,8), %xmm1
    # F[k][j]
    movq -32(%rbp), %rax        # F
    imulq %r14, %rdx, %r8       # k * nl
    addq %rsi, %r8              # + j
    movsd (%rax,%r8,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    jmp .L_k_G
.L_end_k_G:
    # G[i][j] = sum
    movq -56(%rbp), %rax        # G
    imulq %r14, %rdi, %r8       # i * nl
    addq %rsi, %r8              # + j
    movsd %xmm0, (%rax,%r8,8)
    incq %rsi
    jmp .L_inner_G
.L_end_inner_G:
    incq %rdi
    jmp .L_outer_G
.L_end_outer_G:

    # Restore and return
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
