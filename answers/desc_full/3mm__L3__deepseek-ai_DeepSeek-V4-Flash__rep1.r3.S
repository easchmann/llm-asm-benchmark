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

    # Save arguments
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %rbx        # nm
    # Note: %r9 = E (6th arg)

    # Stack layout after pushq %rbp; movq %rsp,%rbp; pushq rbx-r15 (5 pushes)
    # so at:
    # 16(%rbp): E   (6th arg)
    # 24(%rbp): A   (7th arg)
    # 32(%rbp): B   (8th arg)
    # 40(%rbp): F   (9th arg)
    # 48(%rbp): C   (10th arg)
    # 56(%rbp): D   (11th arg)
    # 64(%rbp): G   (12th arg)
    
    # Save pointers on stack for later use
    pushq   %r9               # E   at 0(%rsp)
    pushq   24(%rbp)          # A   at 8(%rsp)
    pushq   32(%rbp)          # B   at 16(%rsp)
    pushq   40(%rbp)          # F   at 24(%rsp)
    pushq   48(%rbp)          # C   at 32(%rsp)
    pushq   56(%rbp)          # D   at 40(%rsp)
    pushq   64(%rbp)          # G   at 48(%rsp)

    # Now rsp points to G, and we can use fixed offsets:
    # 48(%rsp): G
    # 40(%rsp): D
    # 32(%rsp): C
    # 24(%rsp): F
    # 16(%rsp): B
    #  8(%rsp): A
    #  0(%rsp): E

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
    movq    8(%rsp), %rdx     # A
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # B[k][j] = B[k*nj + j]
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    16(%rsp), %rdx    # B
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_E_k
.L_E_store:
    # E[i][j] = E[i*nj + j]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    0(%rsp), %rdx     # E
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
    movq    32(%rsp), %rdx    # C
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # D[k][j] = D[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    40(%rsp), %rdx    # D
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_F_k
.L_F_store:
    # F[i][j] = F[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    24(%rsp), %rdx    # F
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
    movq    0(%rsp), %rdx     # E
    vbroadcastsd (%rdx,%rcx,8), %ymm1
    # F[k][j] = F[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    24(%rsp), %rdx    # F
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_G_k
.L_G_store:
    # G[i][j] = G[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    48(%rsp), %rdx    # G
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_G_j
.L_G_next_i:
    incq    %r10
    jmp     .L_G_i
.L_G_done:

    # Cleanup stack (remove the 7 pushes we did)
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
