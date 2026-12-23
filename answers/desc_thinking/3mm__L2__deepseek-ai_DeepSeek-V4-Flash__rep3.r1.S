    .text
    .globl mm3
    .type mm3, @function

mm3:
    # System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
    #           stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C,
    #                  40(%rsp)=D, 48(%rsp)=G
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8, -40(%rbp)     # nm
    movq    %r9, -48(%rbp)     # E

    # Load pointers from stack
    movq    64(%rbp), %rax     # A  (8 + 5*8 = 48, +16 for pushes = 64? Actually after subq $64, rsp changed, but %rbp still points to saved rbp)
    # Wait: at this point, rbp = saved rbp. Stack layout: [rbp] saved rbp, [rbp+8] ret addr, [rbp+16]... arguments
    # After 5 pushes, rbp points to saved rbp, then 5*8 = 40 bytes of saved regs, then rbp+8 ret, rbp+16 first stack arg
    # So A is at rbp+16, B at rbp+24, F at rbp+32, C at rbp+40, D at rbp+48, G at rbp+56
    movq    16(%rbp), %rax     # A
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax     # B
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax     # F
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax     # C
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax     # D
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax     # G
    movq    %rax, -96(%rbp)

    # ---------- Compute E = A * B ----------
    movq    -56(%rbp), %rax    # A
    movq    -64(%rbp), %rcx    # B
    movq    -48(%rbp), %rdx    # E
    movq    -8(%rbp), %r12     # ni
    movq    -16(%rbp), %r13    # nj
    movq    -24(%rbp), %r14    # nk

    xorq    %r8, %r8           # i = 0
.L_E_i:
    cmpq    %r12, %r8
    jge     .L_E_done
    xorq    %r9, %r9           # j = 0
.L_E_j:
    cmpq    %r13, %r9
    jge     .L_E_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.L_E_k:
    cmpq    %r14, %r10
    jge     .L_E_store
    # A[i][k] = A[i*nk + k]
    movq    %r8, %r11
    imulq   %r14, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    # B[k][j] = B[k*nj + j]
    movq    %r10, %r11
    imulq   %r13, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_E_k
.L_E_store:
    # E[i][j] = E[i*nj + j]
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
    movq    -80(%rbp), %rax    # C
    movq    -88(%rbp), %rcx    # D
    movq    -72(%rbp), %rdx    # F
    movq    -16(%rbp), %r13    # nj
    movq    -32(%rbp), %r15    # nl
    movq    -40(%rbp), %rbx    # nm

    xorq    %r8, %r8           # i = 0
.L_F_i:
    cmpq    %r13, %r8
    jge     .L_F_done
    xorq    %r9, %r9           # j = 0
.L_F_j:
    cmpq    %r15, %r9
    jge     .L_F_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.L_F_k:
    cmpq    %rbx, %r10
    jge     .L_F_store
    # C[i][k] = C[i*nm + k]
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    # D[k][j] = D[k*nl + j]
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_F_k
.L_F_store:
    # F[i][j] = F[i*nl + j]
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
    movq    -48(%rbp), %rax    # E
    movq    -72(%rbp), %rcx    # F
    movq    -96(%rbp), %rdx    # G
    movq    -8(%rbp), %r12     # ni
    movq    -16(%rbp), %r13    # nj (for k loop)
    movq    -32(%rbp), %r15    # nl

    xorq    %r8, %r8           # i = 0
.L_G_i:
    cmpq    %r12, %r8
    jge     .L_G_done
    xorq    %r9, %r9           # j = 0
.L_G_j:
    cmpq    %r15, %r9
    jge     .L_G_next_i
    xorps   %xmm0, %xmm0
    xorq    %r10, %r10         # k = 0
.L_G_k:
    cmpq    %r13, %r10
    jge     .L_G_store
    # E[i][k] = E[i*nj + k]
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r10, %r11
    movsd   (%rax,%r11,8), %xmm1
    # F[k][j] = F[k*nl + j]
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    movsd   (%rcx,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r10
    jmp     .L_G_k
.L_G_store:
    # G[i][j] = G[i*nl + j]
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

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
