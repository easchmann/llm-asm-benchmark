.globl mm3
.text
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save dimensions
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl
    movq %r8, %rbx       # nm

    # Save E pointer to rbp
    movq %r9, %rbp       # E

    # After 6 pushes, stack offsets are:
    # 48(%rsp) = A
    # 56(%rsp) = B
    # 64(%rsp) = F
    # 72(%rsp) = C
    # 80(%rsp) = D
    # 88(%rsp) = G

    # ---------- E = A * B ----------
    movq 48(%rsp), %rax  # A
    movq 56(%rsp), %rcx  # B
    xorq %r8, %r8        # i = 0
E_i:
    cmpq %r12, %r8
    jge E_done
    xorq %r9, %r9        # j = 0
E_j:
    cmpq %r13, %r9
    jge E_next_i
    xorps %xmm0, %xmm0   # sum = 0
    xorq %r10, %r10      # k = 0
E_k:
    cmpq %r14, %r10
    jge E_store
    # A[i][k]
    movq %r8, %r11
    imulq %r14, %r11
    addq %r10, %r11
    leaq (%rax,%r11,8), %r11
    movsd (%r11), %xmm1
    # B[k][j]
    movq %r10, %r11
    imulq %r13, %r11
    addq %r9, %r11
    leaq (%rcx,%r11,8), %r11
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp E_k
E_store:
    movq %r8, %r11
    imulq %r13, %r11
    addq %r9, %r11
    leaq (%rbp,%r11,8), %r11
    movsd %xmm0, (%r11)
    incq %r9
    jmp E_j
E_next_i:
    incq %r8
    jmp E_i
E_done:

    # ---------- F = C * D ----------
    movq 72(%rsp), %rax  # C
    movq 80(%rsp), %rcx  # D
    movq 64(%rsp), %rdx  # F
    xorq %r8, %r8        # i = 0 (over nj)
F_i:
    cmpq %r13, %r8
    jge F_done
    xorq %r9, %r9        # j = 0 (over nl)
F_j:
    cmpq %r15, %r9
    jge F_next_i
    xorps %xmm0, %xmm0
    xorq %r10, %r10      # m = 0
F_m:
    cmpq %rbx, %r10
    jge F_store
    # C[i][m]
    movq %r8, %r11
    imulq %rbx, %r11
    addq %r10, %r11
    leaq (%rax,%r11,8), %r11
    movsd (%r11), %xmm1
    # D[m][j]
    movq %r10, %r11
    imulq %r15, %r11
    addq %r9, %r11
    leaq (%rcx,%r11,8), %r11
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp F_m
F_store:
    movq %r8, %r11
    imulq %r15, %r11
    addq %r9, %r11
    leaq (%rdx,%r11,8), %r11
    movsd %xmm0, (%r11)
    incq %r9
    jmp F_j
F_next_i:
    incq %r8
    jmp F_i
F_done:

    # ---------- G = E * F ----------
    # E is at rbp, F is at rdx
    movq %rbp, %rax      # E
    movq %rdx, %rcx      # F
    movq 88(%rsp), %rdi  # G
    xorq %r8, %r8        # i = 0 (over ni)
G_i:
    cmpq %r12, %r8
    jge G_done
    xorq %r9, %r9        # j = 0 (over nl)
G_j:
    cmpq %r15, %r9
    jge G_next_i
    xorps %xmm0, %xmm0
    xorq %r10, %r10      # q = 0 (over nj)
G_q:
    cmpq %r13, %r10
    jge G_store
    # E[i][q]
    movq %r8, %r11
    imulq %r13, %r11
    addq %r10, %r11
    leaq (%rax,%r11,8), %r11
    movsd (%r11), %xmm1
    # F[q][j]
    movq %r10, %r11
    imulq %r15, %r11
    addq %r9, %r11
    leaq (%rcx,%r11,8), %r11
    movsd (%r11), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp G_q
G_store:
    movq %r8, %r11
    imulq %r15, %r11
    addq %r9, %r11
    leaq (%rdi,%r11,8), %r11
    movsd %xmm0, (%r11)
    incq %r9
    jmp G_j
G_next_i:
    incq %r8
    jmp G_i
G_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
