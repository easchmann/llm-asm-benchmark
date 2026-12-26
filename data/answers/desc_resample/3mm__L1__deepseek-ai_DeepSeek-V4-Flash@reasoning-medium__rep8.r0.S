    .section .text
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
    subq $96, %rsp

    # Save arguments to stack locals
    movq %rdi, -8(%rbp)   # ni
    movq %rsi, -16(%rbp)  # nj
    movq %rdx, -24(%rbp)  # nk
    movq %rcx, -32(%rbp)  # nl
    movq %r8,  -40(%rbp)  # nm
    movq %r9,  -48(%rbp)  # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)  # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)  # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)  # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)  # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)  # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)  # G

    # Load sizes into callee-saved registers
    movq -8(%rbp), %r12   # ni
    movq -16(%rbp), %r13  # nj
    movq -24(%rbp), %r14  # nk
    movq -32(%rbp), %r15  # nl
    movq -40(%rbp), %rbx  # nm

    # --- Compute E = A * B ---
    movq -56(%rbp), %rsi  # A_base (will become A_row)
    movq -64(%rbp), %rdx  # B_base
    movq -48(%rbp), %rdi  # E_base (will become E_row)

    movq $0, %rcx         # i = 0
E_i_loop:
    cmpq %r12, %rcx
    jge E_i_end

    # E_row = E_base + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq -48(%rbp), %rax
    movq %rax, %rdi

    # A_row = A_base + i*nk
    movq %rcx, %rax
    imulq %r14, %rax
    shlq $3, %rax
    addq -56(%rbp), %rax
    movq %rax, %rsi

    # nj_block = nj & ~3
    movq %r13, %r10
    andq $-4, %r10

    movq $0, %r8          # j = 0
E_j_vec_loop:
    cmpq %r10, %r8
    jge E_j_vec_end

    vxorpd %ymm0, %ymm0, %ymm0
    movq $0, %r9          # k = 0
E_k_vec_loop:
    cmpq %r14, %r9
    jge E_k_vec_end

    # a = A_row[k]
    movq %r9, %rax
    shlq $3, %rax
    vbroadcastsd (%rsi,%rax), %ymm1

    # load B[k][j..j+3]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovupd (%rdx,%rax), %ymm2

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %r9
    jmp E_k_vec_loop
E_k_vec_end:

    # store E_row[j..j+3]
    movq %r8, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rdi,%rax)

    addq $4, %r8
    jmp E_j_vec_loop
E_j_vec_end:

    # scalar remainder
E_j_scalar_loop:
    cmpq %r13, %r8
    jge E_j_scalar_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r9
E_k_scalar_loop:
    cmpq %r14, %r9
    jge E_k_scalar_end

    movq %r9, %rax
    shlq $3, %rax
    vmovsd (%rsi,%rax), %xmm1

    movq %r9, %rax
    imulq %r13, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovsd (%rdx,%rax), %xmm2

    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp E_k_scalar_loop
E_k_scalar_end:

    movq %r8, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rdi,%rax)

    incq %r8
    jmp E_j_scalar_loop
E_j_scalar_end:

    incq %rcx
    jmp E_i_loop
E_i_end:

    # --- Compute F = C * D ---
    movq -80(%rbp), %rsi  # C_base
    movq -88(%rbp), %rdx  # D_base
    movq -72(%rbp), %rdi  # F_base

    movq $0, %rcx         # i = 0 (over nj)
F_i_loop:
    cmpq %r13, %rcx
    jge F_i_end

    # F_row = F_base + i*nl
    movq %rcx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq -72(%rbp), %rax
    movq %rax, %rdi

    # C_row = C_base + i*nm
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq -80(%rbp), %rax
    movq %rax, %rsi

    # nl_block = nl & ~3
    movq %r15, %r10
    andq $-4, %r10

    movq $0, %r8          # j = 0 (over nl)
F_j_vec_loop:
    cmpq %r10, %r8
    jge F_j_vec_end

    vxorpd %ymm0, %ymm0, %ymm0
    movq $0, %r9          # k = 0 (over nm)
F_k_vec_loop:
    cmpq %rbx, %r9
    jge F_k_vec_end

    # a = C_row[k]
    movq %r9, %rax
    shlq $3, %rax
    vbroadcastsd (%rsi,%rax), %ymm1

    # load D[k][j..j+3]
    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovupd (%rdx,%rax), %ymm2

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %r9
    jmp F_k_vec_loop
F_k_vec_end:

    movq %r8, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rdi,%rax)

    addq $4, %r8
    jmp F_j_vec_loop
F_j_vec_end:

    # scalar remainder
F_j_scalar_loop:
    cmpq %r15, %r8
    jge F_j_scalar_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r9
F_k_scalar_loop:
    cmpq %rbx, %r9
    jge F_k_scalar_end

    movq %r9, %rax
    shlq $3, %rax
    vmovsd (%rsi,%rax), %xmm1

    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovsd (%rdx,%rax), %xmm2

    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp F_k_scalar_loop
F_k_scalar_end:

    movq %r8, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rdi,%rax)

    incq %r8
    jmp F_j_scalar_loop
F_j_scalar_end:

    incq %rcx
    jmp F_i_loop
F_i_end:

    # --- Compute G = E * F ---
    movq -48(%rbp), %rsi  # E_base
    movq -72(%rbp), %rdx  # F_base
    movq -96(%rbp), %rdi  # G_base

    movq $0, %rcx         # i = 0 (over ni)
G_i_loop:
    cmpq %r12, %rcx
    jge G_i_end

    # G_row = G_base + i*nl
    movq %rcx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq -96(%rbp), %rax
    movq %rax, %rdi

    # E_row = E_base + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq -48(%rbp), %rax
    movq %rax, %rsi

    # nl_block = nl & ~3
    movq %r15, %r10
    andq $-4, %r10

    movq $0, %r8          # l = 0 (over nl)
G_l_vec_loop:
    cmpq %r10, %r8
    jge G_l_vec_end

    vxorpd %ymm0, %ymm0, %ymm0
    movq $0, %r9          # k = 0 (over nj)
G_k_vec_loop:
    cmpq %r13, %r9
    jge G_k_vec_end

    # a = E_row[k]
    movq %r9, %rax
    shlq $3, %rax
    vbroadcastsd (%rsi,%rax), %ymm1

    # load F[k][l..l+3]
    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovupd (%rdx,%rax), %ymm2

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    incq %r9
    jmp G_k_vec_loop
G_k_vec_end:

    movq %r8, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rdi,%rax)

    addq $4, %r8
    jmp G_l_vec_loop
G_l_vec_end:

    # scalar remainder
G_l_scalar_loop:
    cmpq %r15, %r8
    jge G_l_scalar_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r9
G_k_scalar_loop:
    cmpq %r13, %r9
    jge G_k_scalar_end

    movq %r9, %rax
    shlq $3, %rax
    vmovsd (%rsi,%rax), %xmm1

    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    shlq $3, %rax
    vmovsd (%rdx,%rax), %xmm2

    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r9
    jmp G_k_scalar_loop
G_k_scalar_end:

    movq %r8, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rdi,%rax)

    incq %r8
    jmp G_l_scalar_loop
G_l_scalar_end:

    incq %rcx
    jmp G_i_loop
G_i_end:

    # Restore registers and return
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm3, .-mm3
