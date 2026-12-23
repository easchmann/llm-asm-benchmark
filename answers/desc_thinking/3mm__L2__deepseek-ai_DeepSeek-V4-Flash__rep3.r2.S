    .text
    .globl mm3
    .type mm3, @function

mm3:
    # System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args at 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C,
    #             40(%rsp)=D, 48(%rsp)=G
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers (which we will restore)
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8, %rbx         # nm
    movq    %r9, -8(%rbp)     # E

    # Load pointers from stack
    movq    16(%rbp), %rax    # A
    movq    %rax, -16(%rbp)
    movq    24(%rbp), %rax    # B
    movq    %rax, -24(%rbp)
    movq    32(%rbp), %rax    # F
    movq    %rax, -32(%rbp)
    movq    40(%rbp), %rax    # C
    movq    %rax, -40(%rbp)
    movq    48(%rbp), %rax    # D
    movq    %rax, -48(%rbp)
    movq    56(%rbp), %rax    # G
    movq    %rax, -56(%rbp)

    # ---------- Compute E = A * B ----------
    movq    -16(%rbp), %rax   # A
    movq    -24(%rbp), %rcx   # B
    movq    -8(%rbp), %rdx    # E
    # r12=ni, r13=nj, r14=nk

    xorq    %r8, %r8          # i = 0
.L_E_i:
    cmpq    %r12, %r8
    jge     .L_E_done
    xorq    %r9, %r9          # j = 0
.L_E_j:
    cmpq    %r13, %r9
    jge     .L_E_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10        # k = 0
.L_E_k:
    cmpq    %r14, %r10
    jge     .L_E_store
    movq    %r8, %r11
    imulq   %r14, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    movq    %r10, %r11
    imulq   %r13, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_E_k
.L_E_store:
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r9, %r11
    movsd   %xmm0, (%rdx,%r11,8)
    incq    %r9
    jmp     .L_E_j
.L_E_next_i:
    incq    %r8
    jmp     .L_E_i
.L_E_done:

    # ---------- Compute F = C * D ----------
    movq    -40(%rbp), %rax   # C
    movq    -48(%rbp), %rcx   # D
    movq    -32(%rbp), %rdx   # F
    # r13=nj, r15=nl, rbx=nm

    xorq    %r8, %r8          # i = 0
.L_F_i:
    cmpq    %r13, %r8
    jge     .L_F_done
    xorq    %r9, %r9          # j = 0
.L_F_j:
    cmpq    %r15, %r9
    jge     .L_F_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10        # k = 0
.L_F_k:
    cmpq    %rbx, %r10
    jge     .L_F_store
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_F_k
.L_F_store:
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   %xmm0, (%rdx,%r11,8)
    incq    %r9
    jmp     .L_F_j
.L_F_next_i:
    incq    %r8
    jmp     .L_F_i
.L_F_done:

    # ---------- Compute G = E * F ----------
    movq    -8(%rbp), %rax    # E
    movq    -32(%rbp), %rcx   # F
    movq    -56(%rbp), %rdx   # G
    # r12=ni, r13=nj (for k), r15=nl

    xorq    %r8, %r8          # i = 0
.L_G_i:
    cmpq    %r12, %r8
    jge     .L_G_done
    xorq    %r9, %r9          # j = 0
.L_G_j:
    cmpq    %r15, %r9
    jge     .L_G_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10        # k = 0
.L_G_k:
    cmpq    %r13, %r10
    jge     .L_G_store
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_G_k
.L_G_store:
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   %xmm0, (%rdx,%r11,8)
    incq    %r9
    jmp     .L_G_j
.L_G_next_i:
    incq    %r8
    jmp     .L_G_i
.L_G_done:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
