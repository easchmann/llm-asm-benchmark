.text
.globl mm3
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save stack arguments to local slots
    movq 120(%rsp), %rax   # A
    movq %rax, 0(%rsp)
    movq 128(%rsp), %rcx   # B
    movq %rcx, 8(%rsp)
    movq 136(%rsp), %rdx   # F
    movq %rdx, 16(%rsp)
    movq 144(%rsp), %rsi   # C
    movq %rsi, 24(%rsp)
    movq 152(%rsp), %rdi   # D
    movq %rdi, 32(%rsp)
    movq 160(%rsp), %r8    # G
    movq %r8, 40(%rsp)

    # Parameters:
    # r12 = ni, r13 = nj, rbx = nk, rbp = nl, r14 = nm
    # r9 = E

    # -----------------------------------------------------------------
    # E = A * B,  A: ni x nk, B: nk x nj, E: ni x nj
    # -----------------------------------------------------------------
    movq 0(%rsp), %r15     # A
    movq 8(%rsp), %r10     # B

    xorl %edi, %edi        # i = 0
.L_E_i:
    cmpq %r12, %rdi
    jge .L_E_i_end
    xorl %esi, %esi        # j = 0
.L_E_j:
    cmpq %r13, %rsi
    jge .L_E_j_end
    xorpd %xmm0, %xmm0     # sum = 0.0
    xorl %r8d, %r8d        # k = 0
.L_E_k:
    cmpq %rbx, %r8
    jge .L_E_k_end
    # A[i*nk + k]
    movq %rdi, %rax
    imulq %rbx, %rax
    addq %r8, %rax
    movsd (%r15,%rax,8), %xmm1
    # B[k*nj + j]
    movq %r8, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    mulsd (%r10,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_E_k
.L_E_k_end:
    # E[i*nj + j] = sum
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movsd %xmm0, (%r9,%rax,8)
    incq %rsi
    jmp .L_E_j
.L_E_j_end:
    incq %rdi
    jmp .L_E_i
.L_E_i_end:

    # -----------------------------------------------------------------
    # F = C * D,  C: nj x nm, D: nm x nl, F: nj x nl
    # -----------------------------------------------------------------
    movq 24(%rsp), %r15    # C
    movq 32(%rsp), %r10    # D
    movq 16(%rsp), %r11    # F

    xorl %edi, %edi        # i = 0
.L_F_i:
    cmpq %r13, %rdi        # nj
    jge .L_F_i_end
    xorl %esi, %esi        # j = 0
.L_F_j:
    cmpq %rbp, %rsi        # nl
    jge .L_F_j_end
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d        # k = 0
.L_F_k:
    cmpq %r14, %r8         # nm
    jge .L_F_k_end
    # C[i*nm + k]
    movq %rdi, %rax
    imulq %r14, %rax
    addq %r8, %rax
    movsd (%r15,%rax,8), %xmm1
    # D[k*nl + j]
    movq %r8, %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    mulsd (%r10,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_F_k
.L_F_k_end:
    # F[i*nl + j] = sum
    movq %rdi, %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    movsd %xmm0, (%r11,%rax,8)
    incq %rsi
    jmp .L_F_j
.L_F_j_end:
    incq %rdi
    jmp .L_F_i
.L_F_i_end:

    # -----------------------------------------------------------------
    # G = E * F,  E: ni x nj, F: nj x nl, G: ni x nl
    # -----------------------------------------------------------------
    movq 16(%rsp), %r10    # F (base pointer)
    movq 40(%rsp), %r11    # G

    xorl %edi, %edi        # i = 0
.L_G_i:
    cmpq %r12, %rdi        # ni
    jge .L_G_i_end
    xorl %esi, %esi        # j = 0
.L_G_j:
    cmpq %rbp, %rsi        # nl
    jge .L_G_j_end
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d        # k = 0
.L_G_k:
    cmpq %r13, %r8         # nj
    jge .L_G_k_end
    # E[i*nj + k]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %r8, %rax
    movsd (%r9,%rax,8), %xmm1
    # F[k*nl + j]
    movq %r8, %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    mulsd (%r10,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    jmp .L_G_k
.L_G_k_end:
    # G[i*nl + j] = sum
    movq %rdi, %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    movsd %xmm0, (%r11,%rax,8)
    incq %rsi
    jmp .L_G_j
.L_G_j_end:
    incq %rdi
    jmp .L_G_i
.L_G_i_end:

    # -----------------------------------------------------------------
    # Cleanup and return
    # -----------------------------------------------------------------
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
