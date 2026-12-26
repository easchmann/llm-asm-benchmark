.text
.globl mm3
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save original register arguments on stack (they will be overwritten)
    movq %rdi, 0(%rsp)     # ni
    movq %rsi, 8(%rsp)     # nj
    movq %rdx, 16(%rsp)    # nk
    movq %rcx, 24(%rsp)    # nl
    movq %r8, 32(%rsp)     # nm
    movq %r9, 40(%rsp)     # E

    # Load stack arguments (after pushed registers)
    # Original stack layout after push: rsp+48 = A, +56 = B, +64 = F, +72 = C, +80 = D, +88 = G
    movq 80(%rsp), %rax    # A
    movq %rax, 48(%rsp)
    movq 88(%rsp), %rax    # B
    movq %rax, 56(%rsp)
    movq 96(%rsp), %rax    # F
    movq %rax, 64(%rsp)
    movq 104(%rsp), %rax   # C
    movq %rax, 72(%rsp)
    movq 112(%rsp), %rax   # D
    movq %rax, 80(%rsp)
    movq 120(%rsp), %rax   # G
    movq %rax, 88(%rsp)

    # ===== E = A * B, dimensions: ni x nj = ni x nk * nk x nj =====
    movq 0(%rsp), %rbp     # ni
    movq 8(%rsp), %r12     # nj
    movq 16(%rsp), %r13    # nk
    movq 40(%rsp), %r14    # E
    movq 48(%rsp), %r15    # A
    movq 56(%rsp), %rbx    # B

    xorl %edi, %edi        # i = 0
.L_E_row:
    cmpq %rdi, %rbp
    jle .L_E_done

    # zero row i of E
    movq %r14, %r8         # row pointer
    imulq %r12, %rdi
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_E_zero_vec:
    cmpq %r12, %r9
    jge .L_E_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_E_zero_vec
.L_E_zero_done:
    movq %r12, %r10
    andq $-4, %r10
.L_E_zero_scalar:
    cmpq %r10, %r12
    je .L_E_zero_tail_done
    movq %r10, %r11
.L_E_zero_scalar_loop:
    cmpq %r12, %r11
    jge .L_E_zero_tail_done
    movl $0, (%r8,%r11,8)
    incq %r11
    jmp .L_E_zero_scalar_loop
.L_E_zero_tail_done:

    # k loop
    xorl %edx, %edx        # k = 0
.L_E_k_loop:
    cmpq %r13, %rdx
    jge .L_E_row_done

    # broadcast A[i][k]
    movq %r15, %rax
    imulq %r13, %rdi       # i*nk
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # vector part j = 0..nj-4 step 4
    movq $0, %r9
.L_E_j_vec:
    cmpq %r10, %r9
    jge .L_E_j_scalar
    movq %rbx, %rax
    imulq %r12, %rdx       # k*nj
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_E_j_vec
.L_E_j_scalar:
    movq %r10, %r9
.L_E_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_E_k_done
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_E_j_scalar_loop
.L_E_k_done:
    incq %rdx
    jmp .L_E_k_loop
.L_E_row_done:
    # restore i, move to next row
    movq 0(%rsp), %rdi
    incq %rdi
    movq %rdi, 0(%rsp)
    addq %r12, %r14        # advance E row by nj
    addq %r13, %r15        # advance A row by nk
    jmp .L_E_row
.L_E_done:

    # ===== F = C * D, dimensions: nj x nl = nj x nm * nm x nl =====
    movq 8(%rsp), %rbp     # nj
    movq 24(%rsp), %r12    # nl
    movq 32(%rsp), %r13    # nm
    movq 64(%rsp), %r14    # F
    movq 72(%rsp), %r15    # C
    movq 80(%rsp), %rbx    # D

    xorl %edi, %edi
.L_F_row:
    cmpq %rdi, %rbp
    jle .L_F_done

    movq %r14, %r8
    imulq %r12, %rdi
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_F_zero_vec:
    cmpq %r12, %r9
    jge .L_F_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_F_zero_vec
.L_F_zero_done:
    movq %r12, %r10
    andq $-4, %r10
.L_F_zero_scalar:
    cmpq %r10, %r12
    je .L_F_zero_tail_done
    movq %r10, %r11
.L_F_zero_scalar_loop:
    cmpq %r12, %r11
    jge .L_F_zero_tail_done
    movl $0, (%r8,%r11,8)
    incq %r11
    jmp .L_F_zero_scalar_loop
.L_F_zero_tail_done:

    xorl %edx, %edx
.L_F_k_loop:
    cmpq %r13, %rdx
    jge .L_F_row_done

    movq %r15, %rax
    imulq %r13, %rdi
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq $0, %r9
.L_F_j_vec:
    cmpq %r10, %r9
    jge .L_F_j_scalar
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_F_j_vec
.L_F_j_scalar:
    movq %r10, %r9
.L_F_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_F_k_done
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_F_j_scalar_loop
.L_F_k_done:
    incq %rdx
    jmp .L_F_k_loop
.L_F_row_done:
    movq 8(%rsp), %rdi
    incq %rdi
    movq %rdi, 8(%rsp)
    addq %r12, %r14
    addq %r13, %r15
    jmp .L_F_row
.L_F_done:

    # ===== G = E * F, dimensions: ni x nl = ni x nj * nj x nl =====
    movq 0(%rsp), %rbp     # ni
    movq 24(%rsp), %r12    # nl
    movq 8(%rsp), %r13     # nj
    movq 88(%rsp), %r14    # G
    movq 40(%rsp), %r15    # E
    movq 64(%rsp), %rbx    # F

    xorl %edi, %edi
.L_G_row:
    cmpq %rdi, %rbp
    jle .L_G_done

    movq %r14, %r8
    imulq %r12, %rdi
    leaq (%r14,%rdi,8), %r8
    xorl %r9d, %r9d
.L_G_zero_vec:
    cmpq %r12, %r9
    jge .L_G_zero_done
    vxorps %ymm0, %ymm0, %ymm0
    vmovups %ymm0, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_G_zero_vec
.L_G_zero_done:
    movq %r12, %r10
    andq $-4, %r10
.L_G_zero_scalar:
    cmpq %r10, %r12
    je .L_G_zero_tail_done
    movq %r10, %r11
.L_G_zero_scalar_loop:
    cmpq %r12, %r11
    jge .L_G_zero_tail_done
    movl $0, (%r8,%r11,8)
    incq %r11
    jmp .L_G_zero_scalar_loop
.L_G_zero_tail_done:

    xorl %edx, %edx
.L_G_k_loop:
    cmpq %r13, %rdx
    jge .L_G_row_done

    movq %r15, %rax
    imulq %r13, %rdi
    leaq (%r15,%rdi,8), %rcx
    movq (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq $0, %r9
.L_G_j_vec:
    cmpq %r10, %r9
    jge .L_G_j_scalar
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r8,%r9,8)
    addq $4, %r9
    jmp .L_G_j_vec
.L_G_j_scalar:
    movq %r10, %r9
.L_G_j_scalar_loop:
    cmpq %r12, %r9
    jge .L_G_k_done
    movq %rbx, %rax
    imulq %r12, %rdx
    leaq (%rbx,%rdx,8), %rcx
    movsd (%rcx,%r9,8), %xmm1
    movsd (%r8,%r9,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    movsd %xmm2, (%r8,%r9,8)
    incq %r9
    jmp .L_G_j_scalar_loop
.L_G_k_done:
    incq %rdx
    jmp .L_G_k_loop
.L_G_row_done:
    movq 0(%rsp), %rdi
    incq %rdi
    movq %rdi, 0(%rsp)
    addq %r13, %r14        # advance G row by nl
    addq %r13, %r15        # advance E row by nj
    jmp .L_G_row
.L_G_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
