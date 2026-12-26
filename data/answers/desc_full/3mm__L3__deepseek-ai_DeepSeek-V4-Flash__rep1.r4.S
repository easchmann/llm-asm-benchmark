.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save all necessary values in callee-saved registers
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %rbx        # nm
    
    # Stack layout after pushes:
    # 16(%rbp): return address (8 bytes)
    # 8(%rbp):  saved rbp
    # 0(%rbp):  saved rbx
    # -8(%rbp): saved r12
    # -16(%rbp): saved r13
    # -24(%rbp): saved r14
    # -32(%rbp): saved r15
    
    # Arguments on stack (push order):
    # E (6th arg) at 16(%rbp)
    # A (7th arg) at 24(%rbp)
    # B (8th arg) at 32(%rbp)
    # F (9th arg) at 40(%rbp)
    # C (10th arg) at 48(%rbp)
    # D (11th arg) at 56(%rbp)
    # G (12th arg) at 64(%rbp)

    # ------------------- Compute E = A * B -------------------
    # E has ni rows, nj cols
    xorq    %r10, %r10        # i = 0
.L_E_i:
    cmpq    %r15, %r10
    jge     .L_E_done
    xorq    %r11, %r11        # j = 0
.L_E_j:
    cmpq    %r14, %r11
    jge     .L_E_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_E_k:
    cmpq    %r13, %rax
    jge     .L_E_store
    # A[i][k] = A[i*nk + k]
    movq    %r10, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    movq    24(%rbp), %rdx    # A
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # B[k][j] = B[k*nj + j]
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    32(%rbp), %rdx    # B
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_E_k
.L_E_store:
    # E[i][j] = E[i*nj + j]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    16(%rbp), %rdx    # E (6th arg)
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_E_j
.L_E_next_i:
    incq    %r10
    jmp     .L_E_i
.L_E_done:

    # ------------------- Compute F = C * D -------------------
    # F has nj rows, nl cols
    xorq    %r10, %r10        # i = 0
.L_F_i:
    cmpq    %r14, %r10
    jge     .L_F_done
    xorq    %r11, %r11        # j = 0
.L_F_j:
    cmpq    %r12, %r11
    jge     .L_F_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_F_k:
    cmpq    %rbx, %rax
    jge     .L_F_store
    # C[i][k] = C[i*nm + k]
    movq    %r10, %rcx
    imulq   %rbx, %rcx
    addq    %rax, %rcx
    movq    48(%rbp), %rdx    # C (10th arg)
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # D[k][j] = D[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    56(%rbp), %rdx    # D (11th arg)
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_F_k
.L_F_store:
    # F[i][j] = F[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    40(%rbp), %rdx    # F (9th arg)
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_F_j
.L_F_next_i:
    incq    %r10
    jmp     .L_F_i
.L_F_done:

    # ------------------- Compute G = E * F -------------------
    # G has ni rows, nl cols
    xorq    %r10, %r10        # i = 0
.L_G_i:
    cmpq    %r15, %r10
    jge     .L_G_done
    xorq    %r11, %r11        # j = 0
.L_G_j:
    cmpq    %r12, %r11
    jge     .L_G_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_G_k:
    cmpq    %r14, %rax
    jge     .L_G_store
    # E[i][k] = E[i*nj + k]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rax, %rcx
    movq    16(%rbp), %rdx    # E (6th arg)
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # F[k][j] = F[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    40(%rbp), %rdx    # F (9th arg)
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_G_k
.L_G_store:
    # G[i][j] = G[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    64(%rbp), %rdx    # G (12th arg)
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_G_j
.L_G_next_i:
    incq    %r10
    jmp     .L_G_i
.L_G_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
