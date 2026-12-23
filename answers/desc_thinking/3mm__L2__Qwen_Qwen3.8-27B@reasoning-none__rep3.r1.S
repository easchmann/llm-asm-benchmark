    .text
    .globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save all args to stack locals
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = nm
    # [rbp-48] = E
    # [rbp-56] = A
    # [rbp-64] = B
    # [rbp-72] = F
    # [rbp-80] = C
    # [rbp-88] = D
    # [rbp-96] = G
    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8,  -40(%rbp)
    movq    %r9,  -48(%rbp)
    movq    16(%rbp), -56(%rbp)
    movq    24(%rbp), -64(%rbp)
    movq    32(%rbp), -72(%rbp)
    movq    40(%rbp), -80(%rbp)
    movq    48(%rbp), -88(%rbp)
    movq    56(%rbp), -96(%rbp)

    # ===== E = A * B =====
    # ni = -8(%rbp), nj = -16(%rbp), nk = -24(%rbp)
    # E = -48(%rbp), A = -56(%rbp), B = -64(%rbp)
    # Use: r8=i, r12=j, r13=k, r10=Arow, r11=Erow, xmm0=sum, xmm1/xmm2=temp

    movq    $0, %r8
.Lab_i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r8
    jge     .Lab_done
    # Arow = A + i*nk
    movq    -56(%rbp), %rax
    movq    -24(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r10
    # Erow = E + i*nj
    movq    -48(%rbp), %rax
    movq    -16(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r11

    movq    $0, %r12
.Lab_j:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Lab_i_next
    movq    $0, %r13
    xorps   %xmm0, %xmm0
.Lab_k:
    movq    -24(%rbp), %rax
    cmpq    %rax, %r13
    jge     .Lab_k_done
    # A[i][k] = Arow[k]
    movsd   (%r10, %r13, 8), %xmm1
    # B[k][j] = B[k*nj + j]
    movq    -64(%rbp), %rax
    movq    -16(%rbp), %rcx
    imulq   %r13, %rcx
    addq    %r12, %rcx
    leaq    (%rax, %rcx, 8), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r13
    jmp     .Lab_k
.Lab_k_done:
    movsd   %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Lab_j
.Lab_i_next:
    incq    %r8
    jmp     .Lab_i
.Lab_done:

    # ===== F = C * D =====
    # nj = -16(%rbp), nm = -40(%rbp), nl = -32(%rbp)
    # C = -80(%rbp), D = -88(%rbp), F = -72(%rbp)

    movq    $0, %r8
.Lfd_i:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r8
    jge     .Lfd_done
    # Crow = C + i*nm
    movq    -80(%rbp), %rax
    movq    -40(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r10
    # Frow = F + i*nl
    movq    -72(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r11

    movq    $0, %r12
.Lfd_j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Lfd_i_next
    movq    $0, %r13
    xorps   %xmm0, %xmm0
.Lfd_k:
    movq    -40(%rbp), %rax
    cmpq    %rax, %r13
    jge     .Lfd_k_done
    # C[i][k] = Crow[k]
    movsd   (%r10, %r13, 8), %xmm1
    # D[k][j] = D[k*nl + j]
    movq    -88(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %r13, %rcx
    addq    %r12, %rcx
    leaq    (%rax, %rcx, 8), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r13
    jmp     .Lfd_k
.Lfd_k_done:
    movsd   %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Lfd_j
.Lfd_i_next:
    incq    %r8
    jmp     .Lfd_i
.Lfd_done:

    # ===== G = E * F =====
    # ni = -8(%rbp), nj = -16(%rbp), nl = -32(%rbp)
    # E = -48(%rbp), F = -72(%rbp), G = -96(%rbp)

    movq    $0, %r8
.Lgf_i:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r8
    jge     .Lgf_done
    # Erow = E + i*nj
    movq    -48(%rbp), %rax
    movq    -16(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r10
    # Grow = G + i*nl
    movq    -96(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %r8, %rcx
    leaq    (%rax, %rcx, 8), %r11

    movq    $0, %r12
.Lgf_j:
    movq    -32(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Lgf_i_next
    movq    $0, %r13
    xorps   %xmm0, %xmm0
.Lgf_k:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r13
    jge     .Lgf_k_done
    # E[i][k] = Erow[k]
    movsd   (%r10, %r13, 8), %xmm1
    # F[k][j] = F[k*nl + j]
    movq    -72(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %r13, %rcx
    addq    %r12, %rcx
    leaq    (%rax, %rcx, 8), %rcx
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r13
    jmp     .Lgf_k
.Lgf_k_done:
    movsd   %xmm0, (%r11, %r12, 8)
    incq    %r12
    jmp     .Lgf_j
.Lgf_i_next:
    incq    %r8
    jmp     .Lgf_i
.Lgf_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
