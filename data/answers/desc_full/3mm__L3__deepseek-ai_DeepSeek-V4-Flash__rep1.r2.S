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

    # Save arguments that are in registers
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %rbx        # nm
    # Note: %r9 = E (6th arg)

    # Retrieve stack arguments (after return addr and saved rbp)
    # At 16(%rbp): E  (6th)
    # At 24(%rbp): A  (7th)
    # At 32(%rbp): B  (8th)
    # At 40(%rbp): F  (9th)
    # At 48(%rbp): C  (10th)
    # At 56(%rbp): D  (11th)
    # At 64(%rbp): G  (12th)
    
    # Save pointers on stack for later use
    pushq   %r9               # E
    pushq   24(%rbp)          # A
    pushq   32(%rbp)          # B
    pushq   40(%rbp)          # F
    pushq   48(%rbp)          # C
    pushq   56(%rbp)          # D
    pushq   64(%rbp)          # G

    # These push operations move rbp, so we need to re-adjust.
    # Let's use rbp-relative offsets that account for the saved registers and pushes.
    # After 5 pushes (rbx,r12,r13,r14,r15) + 7 pushes (the pointers) = 12 pushes total.
    # Let's store them with fixed offsets.

    # We'll keep track: 
    # At 0(%rsp): G
    # At 8(%rsp): D
    # At 16(%rsp): C
    # At 24(%rsp): F
    # At 32(%rsp): B
    # At 40(%rsp): A
    # At 48(%rsp): E

    # ------------------- Compute E = A * B -------------------
    movq    %r15, %r10        # i = 0
.L_E_i:
    xorq    %r10, %r10
.L_E_i_loop:
    cmpq    %r15, %r10
    jge     .L_E_done
    xorq    %r11, %r11        # j = 0
.L_E_j_loop:
    cmpq    %r14, %r11
    jge     .L_E_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_E_k_loop:
    cmpq    %r13, %rax
    jge     .L_E_store
    # A[i][k] = A[i*nk + k]
    movq    %r10, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    # A is at 40(%rsp)
    movq    40(%rsp), %rdx
    movsd   (%rdx,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # B[k][j] = B[k*nj + j]
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    32(%rsp), %rdx
    # Load a single element from B
    movsd   (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_E_k_loop
.L_E_store:
    # E[i][j] = E[i*nj + j]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    48(%rsp), %rdx
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_E_j_loop
.L_E_next_i:
    incq    %r10
    jmp     .L_E_i_loop
.L_E_done:

    # ------------------- Compute F = C * D -------------------
    movq    %r14, %r10        # i = 0
.L_F_i_loop:
    cmpq    %r14, %r10
    jge     .L_F_done
    xorq    %r11, %r11        # j = 0
.L_F_j_loop:
    cmpq    %r12, %r11
    jge     .L_F_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_F_k_loop:
    cmpq    %rbx, %rax
    jge     .L_F_store
    # C[i][k] = C[i*nm + k]
    movq    %r10, %rcx
    imulq   %rbx, %rcx
    addq    %rax, %rcx
    movq    16(%rsp), %rdx    # C
    movsd   (%rdx,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # D[k][j] = D[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    8(%rsp), %rdx     # D
    movsd   (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_F_k_loop
.L_F_store:
    # F[i][j] = F[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    24(%rsp), %rdx    # F
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_F_j_loop
.L_F_next_i:
    incq    %r10
    jmp     .L_F_i_loop
.L_F_done:

    # ------------------- Compute G = E * F -------------------
    movq    %r15, %r10        # i = 0
.L_G_i_loop:
    cmpq    %r15, %r10
    jge     .L_G_done
    xorq    %r11, %r11        # j = 0
.L_G_j_loop:
    cmpq    %r12, %r11
    jge     .L_G_next_i
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax        # k = 0
.L_G_k_loop:
    cmpq    %r14, %rax
    jge     .L_G_store
    # E[i][k] = E[i*nj + k]
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rax, %rcx
    movq    48(%rsp), %rdx    # E
    movsd   (%rdx,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # F[k][j] = F[k*nl + j]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    24(%rsp), %rdx    # F
    movsd   (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    incq    %rax
    jmp     .L_G_k_loop
.L_G_store:
    # G[i][j] = G[i*nl + j]
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %r11, %rcx
    movq    (%rsp), %rdx      # G
    vmovupd %ymm0, (%rdx,%rcx,8)
    incq    %r11
    jmp     .L_G_j_loop
.L_G_next_i:
    incq    %r10
    jmp     .L_G_i_loop
.L_G_done:

    # Cleanup stack (remove the 7 pushes for pointers)
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
