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

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm,
    # r9 = E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F,
    # 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G

    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm

    # Store pointers on stack (safe, we have enough space)
    movq    16(%rbp), %rax
    movq    %rax, -8(%rbp)    # A
    movq    24(%rbp), %rax
    movq    %rax, -16(%rbp)   # B
    movq    32(%rbp), %rax
    movq    %rax, -24(%rbp)   # F
    movq    40(%rbp), %rax
    movq    %rax, -32(%rbp)   # C
    movq    48(%rbp), %rax
    movq    %rax, -40(%rbp)   # D
    movq    56(%rbp), %rax
    movq    %rax, -48(%rbp)   # G

    # ============ Compute E = A * B (ni x nj) ============
    xorl    %r15d, %r15d
.Li_loop:
    cmpq    %r10, %r15
    jge     .Li_done
    xorl    %ebx, %ebx
.Lj_loop:
    cmpq    %r11, %rbx
    jge     .Lj_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lk_loop:
    cmpq    %r12, %rax
    jge     .Lk_done
    # load A[i][k]
    movq    -8(%rbp), %rdx
    imulq   %r12, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rax,8), %xmm1
    # load B[k][j]
    movq    -16(%rbp), %rdx
    imulq   %r11, %rax, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .Lk_loop
.Lk_done:
    # store E[i][j]
    movq    %r9, %rdx
    imulq   %r11, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  %xmm0, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .Lj_loop
.Lj_done:
    incq    %r15
    jmp     .Li_loop
.Li_done:

    # ============ Compute F = C * D (nj x nl) ============
    xorl    %r15d, %r15d
.Li2_loop:
    cmpq    %r11, %r15
    jge     .Li2_done
    xorl    %ebx, %ebx
.Lj2_loop:
    cmpq    %r13, %rbx
    jge     .Lj2_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lk2_loop:
    cmpq    %r14, %rax
    jge     .Lk2_done
    # load C[i][k]
    movq    -32(%rbp), %rdx
    imulq   %r14, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rax,8), %xmm1
    # load D[k][j]
    movq    -40(%rbp), %rdx
    imulq   %r13, %rax, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .Lk2_loop
.Lk2_done:
    # store F[i][j]
    movq    -24(%rbp), %rdx
    imulq   %r13, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  %xmm0, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .Lj2_loop
.Lj2_done:
    incq    %r15
    jmp     .Li2_loop
.Li2_done:

    # ============ Compute G = E * F (ni x nl) ============
    xorl    %r15d, %r15d
.Li3_loop:
    cmpq    %r10, %r15
    jge     .Li3_done
    xorl    %ebx, %ebx
.Lj3_loop:
    cmpq    %r13, %rbx
    jge     .Lj3_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lk3_loop:
    cmpq    %r11, %rax
    jge     .Lk3_done
    # load E[i][k]
    movq    %r9, %rdx
    imulq   %r11, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rax,8), %xmm1
    # load F[k][j]
    movq    -24(%rbp), %rdx
    imulq   %r13, %rax, %rcx
    addq    %rcx, %rdx
    vmovsd  (%rdx,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .Lk3_loop
.Lk3_done:
    # store G[i][j]
    movq    -48(%rbp), %rdx
    imulq   %r13, %r15, %rcx
    addq    %rcx, %rdx
    vmovsd  %xmm0, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .Lj3_loop
.Lj3_done:
    incq    %r15
    jmp     .Li3_loop
.Li3_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size mm3, .-mm3
