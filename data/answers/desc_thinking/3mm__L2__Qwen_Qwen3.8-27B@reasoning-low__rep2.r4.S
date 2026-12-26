.code64
.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    subq $96, %rsp

    # Save register arguments to local slots
    movq %rdi, -8(%rbp)       # ni
    movq %rsi, -16(%rbp)      # nj
    movq %rdx, -24(%rbp)      # nk
    movq %rcx, -32(%rbp)      # nl
    movq %r8, -40(%rbp)       # nm
    movq %r9, -48(%rbp)       # E

    # Move stack arguments to local slots (via temp register)
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)      # A
    movq 64(%rbp), %rax
    movq %rax, -64(%rbp)      # B
    movq 72(%rbp), %rax
    movq %rax, -72(%rbp)      # F
    movq 80(%rbp), %rax
    movq %rax, -80(%rbp)      # C
    movq 88(%rbp), %rax
    movq %rax, -88(%rbp)      # D
    movq 96(%rbp), %rax
    movq %rax, -96(%rbp)      # G

    # ============================================================
    # Step 1: E = A * B   (ni x nj = (ni x nk) * (nk x nj))
    # ============================================================
    movq $0, %r12              # i = 0
.mm1_i_test:
    movq -8(%rbp), %rcx        # ni
    cmpq %r12, %rcx
    jge .mm1_done
.mm1_i:
    # rbx = A + i*nk*8
    movq -24(%rbp), %rax       # nk
    imulq %r12, %rax
    salq $3, %rax
    addq -56(%rbp), %rax       # + A
    movq %rax, %rbx

    movq $0, %r13              # j = 0
.mm1_j_test:
    movq -16(%rbp), %rax       # nj
    cmpq %r13, %rax
    jge .mm1_next_i
.mm1_j:
    # r15 = B + j*8 (element (0, j) of B)
    movq %r13, %r15
    salq $3, %r15
    addq -64(%rbp), %r15       # + B

    # stride through B rows = nj*8
    movq -16(%rbp), %rcx
    salq $3, %rcx

    # rax = pointer into row i of A
    movq %rbx, %rax
    movq -24(%rbp), %r14       # nk (k counter)
    xorpd %xmm0, %xmm0
.mm1_k_test:
    testq %r14, %r14
    jle .mm1_store
.mm1_k:
    movsd (%rax), %xmm1
    addq $8, %rax
    movsd (%r15), %xmm2
    addq %rcx, %r15
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    decq %r14
    jne .mm1_k
.mm1_store:
    # E[i*nj + j] = xmm0
    movq -16(%rbp), %rax       # nj
    imulq %r12, %rax
    addq %r13, %rax
    salq $3, %rax
    addq -48(%rbp), %rax       # + E
    movsd %xmm0, (%rax)

    incq %r13
    jmp .mm1_j_test
.mm1_next_i:
    incq %r12
    jmp .mm1_i_test
.mm1_done:

    # ============================================================
    # Step 2: F = C * D   (nj x nl = (nj x nm) * (nm x nl))
    # ============================================================
    movq $0, %r12              # i = 0
.mm2_i_test:
    movq -16(%rbp), %rcx       # nj
    cmpq %r12, %rcx
    jge .mm2_done
.mm2_i:
    # rbx = C + i*nm*8
    movq -40(%rbp), %rax       # nm
    imulq %r12, %rax
    salq $3, %rax
    addq -80(%rbp), %rax       # + C
    movq %rax, %rbx

    movq $0, %r13              # j = 0
.mm2_j_test:
    movq -32(%rbp), %rax       # nl
    cmpq %r13, %rax
    jge .mm2_next_i
.mm2_j:
    # r15 = D + j*8 (element (0, j) of D)
    movq %r13, %r15
    salq $3, %r15
    addq -88(%rbp), %r15       # + D

    # stride through D rows = nl*8
    movq -32(%rbp), %rcx
    salq $3, %rcx

    movq %rbx, %rax
    movq -40(%rbp), %r14       # nm (k counter)
    xorpd %xmm0, %xmm0
.mm2_k_test:
    testq %r14, %r14
    jle .mm2_store
.mm2_k:
    movsd (%rax), %xmm1
    addq $8, %rax
    movsd (%r15), %xmm2
    addq %rcx, %r15
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    decq %r14
    jne .mm2_k
.mm2_store:
    # F[i*nl + j] = xmm0
    movq -32(%rbp), %rax       # nl
    imulq %r12, %rax
    addq %r13, %rax
    salq $3, %rax
    addq -72(%rbp), %rax       # + F
    movsd %xmm0, (%rax)

    incq %r13
    jmp .mm2_j_test
.mm2_next_i:
    incq %r12
    jmp .mm2_i_test
.mm2_done:

    # ============================================================
    # Step 3: G = E * F   (ni x nl = (ni x nj) * (nj x nl))
    # ============================================================
    movq $0, %r12              # i = 0
.mm3_i_test:
    movq -8(%rbp), %rcx        # ni
    cmpq %r12, %rcx
    jge .mm3_done
.mm3_i:
    # rbx = E + i*nj*8
    movq -16(%rbp), %rax       # nj
    imulq %r12, %rax
    salq $3, %rax
    addq -48(%rbp), %rax       # + E
    movq %rax, %rbx

    movq $0, %r13              # j = 0
.mm3_j_test:
    movq -32(%rbp), %rax       # nl
    cmpq %r13, %rax
    jge .mm3_next_i
.mm3_j:
    # r15 = F + j*8 (element (0, j) of F)
    movq %r13, %r15
    salq $3, %r15
    addq -72(%rbp), %r15       # + F

    # stride through F rows = nl*8
    movq -32(%rbp), %rcx
    salq $3, %rcx

    movq %rbx, %rax
    movq -16(%rbp), %r14       # nj (k counter)
    xorpd %xmm0, %xmm0
.mm3_k_test:
    testq %r14, %r14
    jle .mm3_store
.mm3_k:
    movsd (%rax), %xmm1
    addq $8, %rax
    movsd (%r15), %xmm2
    addq %rcx, %r15
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    decq %r14
    jne .mm3_k
.mm3_store:
    # G[i*nl + j] = xmm0
    movq -32(%rbp), %rax       # nl
    imulq %r12, %rax
    addq %r13, %rax
    salq $3, %rax
    addq -96(%rbp), %rax       # + G
    movsd %xmm0, (%rax)

    incq %r13
    jmp .mm3_j_test
.mm3_next_i:
    incq %r12
    jmp .mm3_i_test
.mm3_done:

    # Epilogue: pop in reverse order of push
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
