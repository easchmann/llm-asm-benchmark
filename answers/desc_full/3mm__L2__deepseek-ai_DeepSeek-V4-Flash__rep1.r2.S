.text
.globl mm3
mm3:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp

    # Store sizes and pointers on stack
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # Stack after 6 pushes and 80-byte sub: offset = 48+80+8 = 136 for first stack arg
    movq 136(%rsp), %rax
    movq %rax, 48(%rsp)  # A
    movq 144(%rsp), %rax
    movq %rax, 56(%rsp)  # B
    movq 152(%rsp), %rax
    movq %rax, 64(%rsp)  # F
    movq 160(%rsp), %rax
    movq %rax, 72(%rsp)  # C
    movq 168(%rsp), %rax
    movq %rax, 80(%rsp)  # D
    movq 176(%rsp), %rax
    movq %rax, 88(%rsp)  # G

    # ============ Compute E = A * B (ni x nj) ============
    movq 0(%rsp), %r12   # ni
    movq 8(%rsp), %r13   # nj
    movq 16(%rsp), %r14  # nk
    movq 40(%rsp), %r15  # E base

    xorq %r8, %r8        # i = 0
.L_E_i:
    cmpq %r12, %r8
    jge .L_E_done
    xorq %r9, %r9        # j = 0
.L_E_j:
    cmpq %r13, %r9
    jge .L_E_jdone
    xorpd %xmm0, %xmm0
    xorq %r10, %r10      # k = 0
.L_E_k:
    cmpq %r14, %r10
    jge .L_E_kdone
    # Load A[i,k]
    movq 48(%rsp), %rax
    movq %r8, %rbx
    imulq %r14, %rbx
    addq %r10, %rbx
    shlq $3, %rbx
    addq %rbx, %rax
    movsd (%rax), %xmm1
    # Load B[k,j]
    movq 56(%rsp), %rbx
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rbx
    movsd (%rbx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_E_k
.L_E_kdone:
    # Store E[i,j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    shlq $3, %rax
    addq %r15, %rax
    movsd %xmm0, (%rax)
    incq %r9
    jmp .L_E_j
.L_E_jdone:
    incq %r8
    jmp .L_E_i
.L_E_done:

    # ============ Compute F = C * D (nj x nl) ============
    # reload loop variables from stack
    movq 8(%rsp), %r12   # nj (rows of C)
    movq 32(%rsp), %r13  # nm (cols of C, rows of D)
    movq 24(%rsp), %r14  # nl (cols of D)
    movq 64(%rsp), %r15  # F base

    xorq %r8, %r8        # i = 0
.L_F_i:
    cmpq %r12, %r8
    jge .L_F_done
    xorq %r9, %r9        # j = 0
.L_F_j:
    cmpq %r14, %r9
    jge .L_F_jdone
    xorpd %xmm0, %xmm0
    xorq %r10, %r10      # k = 0
.L_F_k:
    cmpq %r13, %r10
    jge .L_F_kdone
    # Load C[i,k]
    movq 72(%rsp), %rax
    movq %r8, %rbx
    imulq %r13, %rbx
    addq %r10, %rbx
    shlq $3, %rbx
    addq %rbx, %rax
    movsd (%rax), %xmm1
    # Load D[k,j]
    movq 80(%rsp), %rbx
    movq %r10, %rcx
    imulq %r14, %rcx
    addq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rbx
    movsd (%rbx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_F_k
.L_F_kdone:
    # Store F[i,j]
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    shlq $3, %rax
    addq %r15, %rax
    movsd %xmm0, (%rax)
    incq %r9
    jmp .L_F_j
.L_F_jdone:
    incq %r8
    jmp .L_F_i
.L_F_done:

    # ============ Compute G = E * F (ni x nl) ============
    movq 0(%rsp), %r12   # ni
    movq 8(%rsp), %r13   # nj
    movq 24(%rsp), %r14  # nl
    movq 40(%rsp), %r15  # E
    movq 64(%rsp), %rbx  # F
    movq 88(%rsp), %rbp  # G

    xorq %r8, %r8        # i = 0
.L_G_i:
    cmpq %r12, %r8
    jge .L_G_done
    xorq %r9, %r9        # j = 0
.L_G_j:
    cmpq %r14, %r9
    jge .L_G_jdone
    xorpd %xmm0, %xmm0
    xorq %r10, %r10      # k = 0
.L_G_k:
    cmpq %r13, %r10
    jge .L_G_kdone
    # Load E[i,k]
    movq %r15, %rax
    movq %r8, %rcx
    imulq %r13, %rcx
    addq %r10, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm1
    # Load F[k,j]
    movq %rbx, %rax
    movq %r10, %rcx
    imulq %r14, %rcx
    addq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_G_k
.L_G_kdone:
    # Store G[i,j]
    movq %rbp, %rax
    movq %r8, %rcx
    imulq %r14, %rcx
    addq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd %xmm0, (%rax)
    incq %r9
    jmp .L_G_j
.L_G_jdone:
    incq %r8
    jmp .L_G_i
.L_G_done:

    # Restore registers and return
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
