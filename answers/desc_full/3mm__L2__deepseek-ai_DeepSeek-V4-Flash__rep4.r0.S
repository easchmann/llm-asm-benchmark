    .text
    .globl mm3
    .type mm3, @function

mm3:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp          # align stack (not strictly needed, but good practice)

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk,
    # rcx = nl, r8 = nm,
    # r9 = E, stack+16 = A, +24 = B, +32 = F,
    # +40 = C, +48 = D, +56 = G

    movq    %rdi, %r10        # r10 = ni
    movq    %rsi, %r11        # r11 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %r13        # r13 = nl
    movq    %r8,  %r14        # r14 = nm

    # Load pointer arguments
    movq    16(%rbp), %rax    # rax = A
    movq    %rax, -8(%rbp)    # store A
    movq    24(%rbp), %rax    # rax = B
    movq    %rax, -16(%rbp)   # store B
    movq    32(%rbp), %rax    # rax = F
    movq    %rax, -24(%rbp)   # store F
    movq    40(%rbp), %rax    # rax = C
    movq    %rax, -32(%rbp)   # store C
    movq    48(%rbp), %rax    # rax = D
    movq    %rax, -40(%rbp)   # store D
    movq    56(%rbp), %rax    # rax = G
    movq    %rax, -48(%rbp)   # store G

    # Compute E = A * B (ni x nj)
    # We'll use r15 as denominator for loops
    xorl    %r15d, %r15d
i_loop:
    cmpq    %r10, %r15
    jge     i_done
    xorl    %ebx, %ebx        # j = 0
j_loop:
    cmpq    %r11, %rbx
    jge     j_done
    # compute dot product for E[i][j]
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0
    xorl    %eax, %eax        # k = 0
k_loop:
    cmpq    %r12, %rax
    jge     k_done
    # get A[i][k] = A + i*nk + k
    movq    -8(%rbp), %rdx    # A pointer
    imulq   %r12, %r15, %rcx  # i*nk
    addq    %rcx, %rdx
    leaq    (%rdx,%rax,8), %rcx  # address of A[i][k]
    vmovsd  (%rcx), %xmm1

    # get B[k][j] = B + k*nj + j
    movq    -16(%rbp), %rdx   # B pointer
    imulq   %r11, %rax, %rcx  # k*nj
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx  # address of B[k][j]
    vmovsd  (%rcx), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     k_loop
k_done:
    # store E[i][j] = sum
    movq    %r9, %rdx         # E pointer
    imulq   %r11, %r15, %rcx  # i*nj
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx
    vmovsd  %xmm0, (%rcx)
    incq    %rbx
    jmp     j_loop
j_done:
    incq    %r15
    jmp     i_loop
i_done:

    # Compute F = C * D (nj x nl)
    # We'll use r15 for i (rows of C), rbx for j (cols of D)
    xorl    %r15d, %r15d
i2_loop:
    cmpq    %r11, %r15
    jge     i2_done
    xorl    %ebx, %ebx        # j = 0
j2_loop:
    cmpq    %r13, %rbx
    jge     j2_done
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0
    xorl    %eax, %eax        # k = 0
k2_loop:
    cmpq    %r14, %rax
    jge     k2_done
    # get C[i][k] = C + i*nm + k
    movq    -32(%rbp), %rdx   # C pointer
    imulq   %r14, %r15, %rcx  # i*nm
    addq    %rcx, %rdx
    leaq    (%rdx,%rax,8), %rcx
    vmovsd  (%rcx), %xmm1

    # get D[k][j] = D + k*nl + j
    movq    -40(%rbp), %rdx   # D pointer
    imulq   %r13, %rax, %rcx  # k*nl
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx
    vmovsd  (%rcx), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     k2_loop
k2_done:
    # store F[i][j] = sum
    movq    -24(%rbp), %rdx   # F pointer
    imulq   %r13, %r15, %rcx  # i*nl
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx
    vmovsd  %xmm0, (%rcx)
    incq    %rbx
    jmp     j2_loop
j2_done:
    incq    %r15
    jmp     i2_loop
i2_done:

    # Compute G = E * F (ni x nl)
    # Use r15 for i, rbx for j
    xorl    %r15d, %r15d
i3_loop:
    cmpq    %r10, %r15
    jge     i3_done
    xorl    %ebx, %ebx        # j = 0
j3_loop:
    cmpq    %r13, %rbx
    jge     j3_done
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0.0
    xorl    %eax, %eax        # k = 0
k3_loop:
    cmpq    %r11, %rax
    jge     k3_done
    # get E[i][k] = E + i*nj + k
    movq    %r9, %rdx         # E pointer
    imulq   %r11, %r15, %rcx  # i*nj
    addq    %rcx, %rdx
    leaq    (%rdx,%rax,8), %rcx
    vmovsd  (%rcx), %xmm1

    # get F[k][j] = F + k*nl + j
    movq    -24(%rbp), %rdx   # F pointer
    imulq   %r13, %rax, %rcx  # k*nl
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx
    vmovsd  (%rcx), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     k3_loop
k3_done:
    # store G[i][j] = sum
    movq    -48(%rbp), %rdx   # G pointer
    imulq   %r13, %r15, %rcx  # i*nl
    addq    %rcx, %rdx
    leaq    (%rdx,%rbx,8), %rcx
    vmovsd  %xmm0, (%rcx)
    incq    %rbx
    jmp     j3_loop
j3_done:
    incq    %r15
    jmp     i3_loop
i3_done:

    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
