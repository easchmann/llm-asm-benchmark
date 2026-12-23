.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp

    # Store arguments (6 register args + 6 stack args)
    movq %rdi, -8(%rbp)    # ni
    movq %rsi, -16(%rbp)   # nj
    movq %rdx, -24(%rbp)   # nk
    movq %rcx, -32(%rbp)   # nl
    movq %r8, -40(%rbp)    # nm
    movq %r9, -48(%rbp)    # E
    movq 16(%rbp), %rax    # A
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax    # B
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax    # F
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax    # C
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax    # D
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax    # G
    movq %rax, -96(%rbp)

    # ----------  E = A * B  (ni x nj) ----------
    xorl %r12d, %r12d      # i = 0
.L_AE_loop_i:
    movq -8(%rbp), %rax   # ni
    cmpq %rax, %r12
    jge .L_AE_done_i
    # r14 = i*nk, r15 = i*nj
    movq -24(%rbp), %rax  # nk
    imulq %r12, %rax
    movq %rax, %r14
    movq -16(%rbp), %rax  # nj
    imulq %r12, %rax
    movq %rax, %r15
    xorl %r13d, %r13d     # j = 0
.L_AE_loop_j:
    movq -16(%rbp), %rax  # nj
    cmpq %rax, %r13
    jge .L_AE_next_i
    xorpd %xmm0, %xmm0    # sum = 0.0
    xorl %ebx, %ebx       # k = 0
.L_AE_loop_k:
    movq -24(%rbp), %rax  # nk
    cmpq %rax, %rbx
    jge .L_AE_store
    # load A[i*nk + k]
    movq %r14, %rcx
    addq %rbx, %rcx
    movq -56(%rbp), %rax  # A
    movsd (%rax,%rcx,8), %xmm1
    # load B[k*nj + j]
    movq -16(%rbp), %rax  # nj
    imulq %rbx, %rax
    addq %r13, %rax
    movq -64(%rbp), %rcx  # B
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rbx
    jmp .L_AE_loop_k
.L_AE_store:
    # E[i*nj + j] = sum
    movq %r15, %rcx
    addq %r13, %rcx
    movq -48(%rbp), %rax  # E
    movsd %xmm0, (%rax,%rcx,8)
    incq %r13
    jmp .L_AE_loop_j
.L_AE_next_i:
    incq %r12
    jmp .L_AE_loop_i
.L_AE_done_i:

    # ----------  F = C * D  (nj x nl) ----------
    xorl %r12d, %r12d     # i = 0
.L_CF_loop_i:
    movq -16(%rbp), %rax  # nj
    cmpq %rax, %r12
    jge .L_CF_done_i
    # r14 = i*nm, r15 = i*nl
    movq -40(%rbp), %rax  # nm
    imulq %r12, %rax
    movq %rax, %r14
    movq -32(%rbp), %rax  # nl
    imulq %r12, %rax
    movq %rax, %r15
    xorl %r13d, %r13d     # j = 0
.L_CF_loop_j:
    movq -32(%rbp), %rax  # nl
    cmpq %rax, %r13
    jge .L_CF_next_i
    xorpd %xmm0, %xmm0    # sum = 0.0
    xorl %ebx, %ebx       # k = 0
.L_CF_loop_k:
    movq -40(%rbp), %rax  # nm
    cmpq %rax, %rbx
    jge .L_CF_store
    # load C[i*nm + k]
    movq %r14, %rcx
    addq %rbx, %rcx
    movq -80(%rbp), %rax  # C
    movsd (%rax,%rcx,8), %xmm1
    # load D[k*nl + j]
    movq -32(%rbp), %rax  # nl
    imulq %rbx, %rax
    addq %r13, %rax
    movq -88(%rbp), %rcx  # D
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rbx
    jmp .L_CF_loop_k
.L_CF_store:
    # F[i*nl + j] = sum
    movq %r15, %rcx
    addq %r13, %rcx
    movq -72(%rbp), %rax  # F
    movsd %xmm0, (%rax,%rcx,8)
    incq %r13
    jmp .L_CF_loop_j
.L_CF_next_i:
    incq %r12
    jmp .L_CF_loop_i
.L_CF_done_i:

    # ----------  G = E * F  (ni x nl) ----------
    xorl %r12d, %r12d     # i = 0
.L_EFG_loop_i:
    movq -8(%rbp), %rax   # ni
    cmpq %rax, %r12
    jge .L_EFG_done_i
    # r14 = i*nj, r15 = i*nl
    movq -16(%rbp), %rax  # nj
    imulq %r12, %rax
    movq %rax, %r14
    movq -32(%rbp), %rax  # nl
    imulq %r12, %rax
    movq %rax, %r15
    xorl %r13d, %r13d     # j = 0
.L_EFG_loop_j:
    movq -32(%rbp), %rax  # nl
    cmpq %rax, %r13
    jge .L_EFG_next_i
    xorpd %xmm0, %xmm0    # sum = 0.0
    xorl %ebx, %ebx       # k = 0
.L_EFG_loop_k:
    movq -16(%rbp), %rax  # nj
    cmpq %rax, %rbx
    jge .L_EFG_store
    # load E[i*nj + k]
    movq %r14, %rcx
    addq %rbx, %rcx
    movq -48(%rbp), %rax  # E
    movsd (%rax,%rcx,8), %xmm1
    # load F[k*nl + j]
    movq -32(%rbp), %rax  # nl
    imulq %rbx, %rax
    addq %r13, %rax
    movq -72(%rbp), %rcx  # F
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rbx
    jmp .L_EFG_loop_k
.L_EFG_store:
    # G[i*nl + j] = sum
    movq %r15, %rcx
    addq %r13, %rcx
    movq -96(%rbp), %rax  # G
    movsd %xmm0, (%rax,%rcx,8)
    incq %r13
    jmp .L_EFG_loop_j
.L_EFG_next_i:
    incq %r12
    jmp .L_EFG_loop_i
.L_EFG_done_i:

    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
