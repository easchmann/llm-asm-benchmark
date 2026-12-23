    .text
    .globl mm3
    .p2align 4
mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp

    # Save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)

    # Dimensions
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8,  %r15          # nm

    # Pointers
    movq %r9, -48(%rbp)      # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)     # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)     # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)     # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)     # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)     # G

    # E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    xorl %edi, %edi
.L_E_i:
    cmpq %rbx, %rdi
    jge .L_E_i_end
    xorl %esi, %esi
.L_E_j:
    cmpq %r12, %rsi
    jge .L_E_j_end
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L_E_k:
    cmpq %r13, %rdx
    jge .L_E_k_end

    # A[i*nk + k]
    movq -56(%rbp), %rax
    movq %rdi, %r8
    imulq %r13, %r8
    addq %rdx, %r8
    movsd (%rax,%r8,8), %xmm1

    # B[k*nj + j]
    movq -64(%rbp), %rax
    movq %rdx, %r8
    imulq %r12, %r8
    addq %rsi, %r8
    movsd (%rax,%r8,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_E_k
.L_E_k_end:

    # E[i*nj + j] = sum
    movq -48(%rbp), %rax
    movq %rdi, %r8
    imulq %r12, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rax,%r8,8)

    incq %rsi
    jmp .L_E_j
.L_E_j_end:
    incq %rdi
    jmp .L_E_i
.L_E_i_end:

    # F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    xorl %edi, %edi
.L_F_i:
    cmpq %r12, %rdi
    jge .L_F_i_end
    xorl %esi, %esi
.L_F_j:
    cmpq %r14, %rsi
    jge .L_F_j_end
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L_F_m:
    cmpq %r15, %rdx
    jge .L_F_m_end

    # C[i*nm + m]
    movq -80(%rbp), %rax
    movq %rdi, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    movsd (%rax,%r8,8), %xmm1

    # D[m*nl + j]
    movq -88(%rbp), %rax
    movq %rdx, %r8
    imulq %r14, %r8
    addq %rsi, %r8
    movsd (%rax,%r8,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_F_m
.L_F_m_end:

    # F[i*nl + j] = sum
    movq -72(%rbp), %rax
    movq %rdi, %r8
    imulq %r14, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rax,%r8,8)

    incq %rsi
    jmp .L_F_j
.L_F_j_end:
    incq %rdi
    jmp .L_F_i
.L_F_i_end:

    # G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    xorl %edi, %edi
.L_G_i:
    cmpq %rbx, %rdi
    jge .L_G_i_end
    xorl %esi, %esi
.L_G_j:
    cmpq %r14, %rsi
    jge .L_G_j_end
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L_G_k:
    cmpq %r12, %rdx
    jge .L_G_k_end

    # E[i*nj + k]
    movq -48(%rbp), %rax
    movq %rdi, %r8
    imulq %r12, %r8
    addq %rdx, %r8
    movsd (%rax,%r8,8), %xmm1

    # F[k*nl + j]
    movq -72(%rbp), %rax
    movq %rdx, %r8
    imulq %r14, %r8
    addq %rsi, %r8
    movsd (%rax,%r8,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_G_k
.L_G_k_end:

    # G[i*nl + j] = sum
    movq -96(%rbp), %rax
    movq %rdi, %r8
    imulq %r14, %r8
    addq %rsi, %r8
    movsd %xmm0, (%rax,%r8,8)

    incq %rsi
    jmp .L_G_j
.L_G_j_end:
    incq %rdi
    jmp .L_G_i
.L_G_i_end:

    # Restore callee-saved registers
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15

    movq %rbp, %rsp
    popq %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
