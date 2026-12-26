.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout after 6 pushes:
    # A at 56(%rsp), B at 64(%rsp), F at 72(%rsp)
    # C at 80(%rsp), D at 88(%rsp), G at 96(%rsp)

    # Save original parameter registers for later use
    movq %rdi, %r10       # save ni
    movq %rsi, %r11       # save nj
    movq %rdx, %r12       # save nk
    movq %rcx, %r13       # save nl
    movq %r8, %r14        # save nm
    movq %r9, %r15        # save E base

    # ========== Product 1: E = A * B ==========
    # rdi=ni, rsi=nj, rdx=nk
    # Load A and B bases
    movq 56(%rsp), %rax   # A base
    movq 64(%rsp), %rbx   # B base
    pushq %rax            # save A base temporarily
    pushq %rbx            # save B base temporarily
    movq %r10, %rdi       # ni
    movq %r11, %rsi       # nj
    movq %r12, %rdx       # nk

    # Zero entire E matrix first
    xorl %ebp, %ebp       # i = 0
.L1_zero_i:
    cmpq %rdi, %rbp
    jge .L1_zero_done
    movq %r15, %rax
    imulq %rsi, %rax
    leaq (%r15,%rax,8), %rcx  # &E[i][0]
    imulq %rsi, %rbp, %r8
    # zero row i of E
    xorl %r9d, %r9d
.L1_zero_j:
    cmpq %rsi, %r9
    jge .L1_zero_j_done
    movq $0, (%rcx,%r9,8)
    incq %r9
    jmp .L1_zero_j
.L1_zero_j_done:
    incq %rbp
    jmp .L1_zero_i
.L1_zero_done:

    # E = A * B
    popq %rbx             # B base
    popq %rax             # A base
    pushq %rax            # save A base again
    pushq %rbx            # save B base again

    xorl %ebp, %ebp       # i = 0
.L1_i:
    cmpq %rdi, %rbp
    jge .L1_done
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # &A[i][0] = A + i*nk*8
    imulq %rdx, %rbp, %r8
    leaq (%rax,%r8,8), %r9   # &A[i][0]
    xorl %r8d, %r8d       # k = 0
.L1_k:
    cmpq %rdx, %r8
    jge .L1_i_next
    vbroadcastsd (%r9,%r8,8), %ymm0
    # j loop
    movq %rsi, %rcx
    andq $-4, %rcx        # vector count
    xorl %r10d, %r10d     # j = 0
.L1_j_vec:
    cmpq %rcx, %r10
    jge .L1_j_tail
    # B[k][j] address: rbx + (k*nj + j)*8
    imulq %rsi, %r8, %r11
    addq %r10, %r11
    leaq (%rbx,%r11,8), %r11
    vmovupd (%r11), %ymm1
    # E[i][j] address
    imulq %rsi, %rbp, %r11
    addq %r10, %r11
    leaq (%r15,%r11,8), %r11
    vmovupd (%r11), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq $4, %r10
    jmp .L1_j_vec
.L1_j_tail:
    cmpq %rsi, %r10
    jge .L1_k_next
    imulq %rsi, %r8, %r11
    addq %r10, %r11
    leaq (%rbx,%r11,8), %r11
    vmovsd (%r11), %xmm1
    imulq %rsi, %rbp, %r11
    addq %r10, %r11
    leaq (%r15,%r11,8), %r11
    vmovsd (%r11), %xmm2
    vmulpd %xmm1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11)
    incq %r10
    jmp .L1_j_tail
.L1_k_next:
    incq %r8
    jmp .L1_k
.L1_i_next:
    incq %rbp
    jmp .L1_i
.L1_done:

    # Restore A, B bases
    popq %rbx
    popq %rax

    # ========== Product 2: F = C * D ==========
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # F is at 72(%rsp), C at 80(%rsp), D at 88(%rsp)
    movq 80(%rsp), %rax   # C base
    movq 88(%rsp), %rbx   # D base
    movq 72(%rsp), %r9    # F base (use additional register)
    pushq %rax
    pushq %rbx
    pushq %r9

    # Zero entire F matrix
    movq %r13, %rcx       # nl
    movq %r11, %rsi       # nj
    xorl %ebp, %ebp       # i = 0
.L2_zero_i:
    cmpq %rsi, %rbp
    jge .L2_zero_done
    movq 16(%rsp), %r9    # F base
    imulq %rcx, %rbp, %r8
    leaq (%r9,%r8,8), %r10
    xorl %r14d, %r14d
.L2_zero_j:
    cmpq %rcx, %r14
    jge .L2_zero_j_done
    movq $0, (%r10,%r14,8)
    incq %r14
    jmp .L2_zero_j
.L2_zero_j_done:
    incq %rbp
    jmp .L2_zero_i
.L2_zero_done:

    # F = C * D using same loop structure
    popq %r9              # F base
    popq %rbx             # D base
    popq %rax             # C base
    pushq %rax
    pushq %rbx
    pushq %r9

    movq %r11, %rsi       # nj
    movq %r14, %r8        # nm
    movq %r13, %rcx       # nl

    xorl %ebp, %ebp       # i = 0
.L2_i:
    cmpq %rsi, %rbp
    jge .L2_done
    # &C[i][0] = C + i*nm*8
    imulq %r8, %rbp, %rdi
    popq %rax
    pushq %rax
    leaq (%rax,%rdi,8), %r11   # &C[i][0]
    xorl %r10d, %r10d     # k = 0
.L2_k:
    cmpq %r8, %r10
    jge .L2_i_next
    vbroadcastsd (%r11,%r10,8), %ymm0
    # j loop over nl
    movq %rcx, %rdi
    andq $-4, %rdi
    xorl %r12d, %r12d     # j = 0
.L2_j_vec:
    cmpq %rdi, %r12
    jge .L2_j_tail
    # D[k][j] = rbx + (k*nl + j)*8
    imulq %rcx, %r10, %r13
    addq %r12, %r13
    leaq (%rbx,%r13,8), %r13
    vmovupd (%r13), %ymm1
    # F[i][j] = r9 + (i*nl + j)*8
    imulq %rcx, %rbp, %r13
    addq %r12, %r13
    movq 16(%rsp), %r9
    leaq (%r9,%r13,8), %r13
    vmovupd (%r13), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    addq $4, %r12
    jmp .L2_j_vec
.L2_j_tail:
    cmpq %rcx, %r12
    jge .L2_k_next
    imulq %rcx, %r10, %r13
    addq %r12, %r13
    leaq (%rbx,%r13,8), %r13
    vmovsd (%r13), %xmm1
    imulq %rcx, %rbp, %r13
    addq %r12, %r13
    movq 16(%rsp), %r9
    leaq (%r9,%r13,8), %r13
    vmovsd (%r13), %xmm2
    vmulpd %xmm1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13)
    incq %r12
    jmp .L2_j_tail
.L2_k_next:
    incq %r10
    jmp .L2_k
.L2_i_next:
    incq %rbp
    jmp .L2_i
.L2_done:

    # Clean up stack pushes
    popq %r9
    popq %rbx
    popq %rax

    # ========== Product 3: G = E * F ==========
    # rdi=ni, rsi=nj, rcx=nl
    # E base in r15, F base from stack, G at 96(%rsp)
    movq %r10, %rdi       # ni
    movq %r11, %rsi       # nj
    movq %r13, %rcx       # nl
    movq 96(%rsp), %rax   # G base
    movq 72(%rsp), %rbx   # F base

    # Zero entire G matrix
    xorl %ebp, %ebp       # i = 0
.L3_zero_i:
    cmpq %rdi, %rbp
    jge .L3_zero_done
    imulq %rcx, %rbp, %r8
    leaq (%rax,%r8,8), %r9
    xorl %r10d, %r10d
.L3_zero_j:
    cmpq %rcx, %r10
    jge .L3_zero_j_done
    movq $0, (%r9,%r10,8)
    incq %r10
    jmp .L3_zero_j
.L3_zero_j_done:
    incq %rbp
    jmp .L3_zero_i
.L3_zero_done:

    # G = E * F
    xorl %ebp, %ebp       # i = 0
.L3_i:
    cmpq %rdi, %rbp
    jge .L3_done
    # &E[i][0] = E + i*nj*8
    imulq %rsi, %rbp, %r8
    leaq (%r15,%r8,8), %r9   # &E[i][0]
    xorl %r10d, %r10d     # k = 0
.L3_k:
    cmpq %rsi, %r10
    jge .L3_i_next
    vbroadcastsd (%r9,%r10,8), %ymm0
    # j loop over nl
    movq %rcx, %rdi
    andq $-4, %rdi
    xorl %r12d, %r12d     # j = 0
.L3_j_vec:
    cmpq %rdi, %r12
    jge .L3_j_tail
    # F[k][j] = rbx + (k*nl + j)*8
    imulq %rcx, %r10, %r13
    addq %r12, %r13
    leaq (%rbx,%r13,8), %r13
    vmovupd (%r13), %ymm1
    # G[i][j] = rax + (i*nl + j)*8
    imulq %rcx, %rbp, %r13
    addq %r12, %r13
    leaq (%rax,%r13,8), %r13
    vmovupd (%r13), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    addq $4, %r12
    jmp .L3_j_vec
.L3_j_tail:
    cmpq %rcx, %r12
    jge .L3_k_next
    imulq %rcx, %r10, %r13
    addq %r12, %r13
    leaq (%rbx,%r13,8), %r13
    vmovsd (%r13), %xmm1
    imulq %rcx, %rbp, %r13
    addq %r12, %r13
    leaq (%rax,%r13,8), %r13
    vmovsd (%r13), %xmm2
    vmulpd %xmm1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13)
    incq %r12
    jmp .L3_j_tail
.L3_k_next:
    incq %r10
    jmp .L3_k
.L3_i_next:
    incq %rbp
    jmp .L3_i
.L3_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
.size mm3, .-mm3
