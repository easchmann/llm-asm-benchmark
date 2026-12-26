.text
.globl mm3
mm3:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save integer arguments in callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # nm

    # Save pointers to local stack slots
    movq %r9, 0(%rsp)          # E
    movq 16(%rbp), %rax
    movq %rax, 8(%rsp)         # A
    movq 24(%rbp), %rax
    movq %rax, 16(%rsp)        # B
    movq 32(%rbp), %rax
    movq %rax, 24(%rsp)        # F
    movq 40(%rbp), %rax
    movq %rax, 32(%rsp)        # C
    movq 48(%rbp), %rax
    movq %rax, 40(%rsp)        # D
    movq 56(%rbp), %rax
    movq %rax, 48(%rsp)        # G

    # ========== Compute E = A * B ==========
    # E: ni x nj, A: ni x nk, B: nk x nj
    movq 0(%rsp), %rdi         # E
    movq 8(%rsp), %rsi         # A
    movq 16(%rsp), %rdx        # B

    xorl %ecx, %ecx            # i = 0
.L_eb_i:
    cmpq %r12, %rcx
    jge .L_eb_done
    # A_row = A + i*nk
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    movq %rax, %r8
    # E_row = E + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    movq %rax, %r9

    xorl %r10d, %r10d          # j = 0
.L_eb_j:
    cmpq %r13, %r10
    jge .L_eb_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d          # k = 0
.L_eb_k:
    cmpq %r14, %r11
    jge .L_eb_store
    movsd (%r8,%r11,8), %xmm1  # A[i][k]
    movq %r11, %rax
    imulq %r13, %rax           # k*nj
    addq %r10, %rax            # +j
    movsd (%rdx,%rax,8), %xmm2  # B[k][j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .L_eb_k
.L_eb_store:
    movsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .L_eb_j
.L_eb_next_i:
    incq %rcx
    jmp .L_eb_i
.L_eb_done:

    # ========== Compute F = C * D ==========
    # F: nj x nl, C: nj x nm, D: nm x nl
    movq 24(%rsp), %rdi        # F
    movq 32(%rsp), %rsi        # C
    movq 40(%rsp), %rdx        # D

    xorl %ecx, %ecx            # i = 0
.L_cd_i:
    cmpq %r13, %rcx            # nj
    jge .L_cd_done
    # C_row = C + i*nm
    movq %rcx, %rax
    imulq %rbx, %rax
    addq %rsi, %rax
    movq %rax, %r8
    # F_row = F + i*nl
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdi, %rax
    movq %rax, %r9

    xorl %r10d, %r10d          # j = 0
.L_cd_j:
    cmpq %r15, %r10
    jge .L_cd_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d          # k = 0
.L_cd_k:
    cmpq %rbx, %r11
    jge .L_cd_store
    movsd (%r8,%r11,8), %xmm1  # C[i][k]
    movq %r11, %rax
    imulq %r15, %rax           # k*nl
    addq %r10, %rax            # +j
    movsd (%rdx,%rax,8), %xmm2  # D[k][j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .L_cd_k
.L_cd_store:
    movsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .L_cd_j
.L_cd_next_i:
    incq %rcx
    jmp .L_cd_i
.L_cd_done:

    # ========== Compute G = E * F ==========
    # G: ni x nl, E: ni x nj, F: nj x nl
    movq 0(%rsp), %rdi         # E
    movq 24(%rsp), %rsi        # F
    movq 48(%rsp), %rdx        # G

    xorl %ecx, %ecx            # i = 0
.L_ef_i:
    cmpq %r12, %rcx
    jge .L_ef_done
    # E_row = E + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    movq %rax, %r8
    # G_row = G + i*nl
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    movq %rax, %r9

    xorl %r10d, %r10d          # j = 0
.L_ef_j:
    cmpq %r15, %r10
    jge .L_ef_next_i
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r11d, %r11d          # k = 0
.L_ef_k:
    cmpq %r13, %r11
    jge .L_ef_store
    movsd (%r8,%r11,8), %xmm1  # E[i][k]
    movq %r11, %rax
    imulq %r15, %rax           # k*nl
    addq %r10, %rax            # +j
    movsd (%rsi,%rax,8), %xmm2  # F[k][j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r11
    jmp .L_ef_k
.L_ef_store:
    movsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .L_ef_j
.L_ef_next_i:
    incq %rcx
    jmp .L_ef_i
.L_ef_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
