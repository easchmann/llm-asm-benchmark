    .text
    .globl mm3
mm3:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq %rdi, -8(%rbp)    # ni
    movq %rsi, -16(%rbp)   # nj
    movq %rdx, -24(%rbp)   # nk
    movq %rcx, -32(%rbp)   # nl
    movq %r8, -40(%rbp)    # nm
    movq %r9, -48(%rbp)    # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)   # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)   # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)   # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)   # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)   # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)   # G

    # Load dimensions into callee‑saved registers
    movq -8(%rbp), %r12    # ni
    movq -16(%rbp), %r13   # nj
    movq -24(%rbp), %r14   # nk
    movq -32(%rbp), %r15   # nl
    movq -40(%rbp), %rbx   # nm

    # ----------------------------------------------
    # E = A * B   (ni x nj)
    # ----------------------------------------------
    movq -56(%rbp), %r8    # A base
    movq -64(%rbp), %r9    # B base
    movq -48(%rbp), %r10   # E base

    xorq %r11, %r11        # i = 0
E_i_loop:
    cmpq %r12, %r11
    jge E_i_done
    xorq %rsi, %rsi        # j = 0
E_j_loop:
    cmpq %r13, %rsi
    jge E_j_done
    xorpd %xmm0, %xmm0     # sum = 0
    xorq %rcx, %rcx        # k = 0
E_k_loop:
    cmpq %r14, %rcx
    jge E_k_done
    # Compute A[i][k]
    movq %r11, %rax
    imulq %r14, %rax       # i*nk
    addq %rcx, %rax        # + k
    movq %r8, %rdx
    movsd (%rdx,%rax,8), %xmm1
    # Compute B[k][j]
    movq %rcx, %rax
    imulq %r13, %rax       # k*nj
    addq %rsi, %rax        # + j
    movq %r9, %rdx
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp E_k_loop
E_k_done:
    # Store E[i][j]
    movq %r11, %rax
    imulq %r13, %rax       # i*nj
    addq %rsi, %rax        # + j
    movq %r10, %rdx
    movsd %xmm0, (%rdx,%rax,8)
    incq %rsi
    jmp E_j_loop
E_j_done:
    incq %r11
    jmp E_i_loop
E_i_done:

    # ----------------------------------------------
    # F = C * D   (nj x nl)
    # ----------------------------------------------
    movq -80(%rbp), %r8    # C base
    movq -88(%rbp), %r9    # D base
    movq -72(%rbp), %r10   # F base

    xorq %r11, %r11        # i = 0
F_i_loop:
    cmpq %r13, %r11        # i < nj ?
    jge F_i_done
    xorq %rsi, %rsi        # j = 0
F_j_loop:
    cmpq %r15, %rsi        # j < nl ?
    jge F_j_done
    xorpd %xmm0, %xmm0     # sum = 0
    xorq %rcx, %rcx        # k = 0
F_k_loop:
    cmpq %rbx, %rcx        # k < nm ?
    jge F_k_done
    # Compute C[i][k]
    movq %r11, %rax
    imulq %rbx, %rax       # i*nm
    addq %rcx, %rax        # + k
    movq %r8, %rdx
    movsd (%rdx,%rax,8), %xmm1
    # Compute D[k][j]
    movq %rcx, %rax
    imulq %r15, %rax       # k*nl
    addq %rsi, %rax        # + j
    movq %r9, %rdx
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp F_k_loop
F_k_done:
    # Store F[i][j]
    movq %r11, %rax
    imulq %r15, %rax       # i*nl
    addq %rsi, %rax        # + j
    movq %r10, %rdx
    movsd %xmm0, (%rdx,%rax,8)
    incq %rsi
    jmp F_j_loop
F_j_done:
    incq %r11
    jmp F_i_loop
F_i_done:

    # ----------------------------------------------
    # G = E * F   (ni x nl)
    # ----------------------------------------------
    movq -48(%rbp), %r8    # E base
    movq -72(%rbp), %r9    # F base
    movq -96(%rbp), %r10   # G base

    xorq %r11, %r11        # i = 0
G_i_loop:
    cmpq %r12, %r11        # i < ni ?
    jge G_i_done
    xorq %rsi, %rsi        # j = 0
G_j_loop:
    cmpq %r15, %rsi        # j < nl ?
    jge G_j_done
    xorpd %xmm0, %xmm0     # sum = 0
    xorq %rcx, %rcx        # k = 0
G_k_loop:
    cmpq %r13, %rcx        # k < nj ?
    jge G_k_done
    # Compute E[i][k]
    movq %r11, %rax
    imulq %r13, %rax       # i*nj
    addq %rcx, %rax        # + k
    movq %r8, %rdx
    movsd (%rdx,%rax,8), %xmm1
    # Compute F[k][j]
    movq %rcx, %rax
    imulq %r15, %rax       # k*nl
    addq %rsi, %rax        # + j
    movq %r9, %rdx
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp G_k_loop
G_k_done:
    # Store G[i][j]
    movq %r11, %rax
    imulq %r15, %rax       # i*nl
    addq %rsi, %rax        # + j
    movq %r10, %rdx
    movsd %xmm0, (%rdx,%rax,8)
    incq %rsi
    jmp G_j_loop
G_j_done:
    incq %r11
    jmp G_i_loop
G_i_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $128, %rsp
    popq %rbp
    ret
