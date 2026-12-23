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
    subq    $56, %rsp          # Space for local variables

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    
    # Save sizes and pointers
    movq    %rdi, -48(%rbp)    # ni
    movq    %rsi, -40(%rbp)    # nj
    movq    %rdx, -32(%rbp)    # nk
    movq    %rcx, -24(%rbp)    # nl
    movq    %r8,  -16(%rbp)    # nm
    movq    %r9,  -8(%rbp)     # E

    movq    16(%rbp), %rdi     # A
    movq    24(%rbp), %rsi     # B
    movq    32(%rbp), %rdx     # F
    movq    40(%rbp), %rcx     # C
    movq    48(%rbp), %r8      # D
    movq    56(%rbp), %r11     # G

    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    movq    $0, %r12            # i = 0
    movq    -8(%rbp), %r15      # r15 = E (base pointer for E)
.L_i1:
    cmpq    -48(%rbp), %r12
    jge     .L_i1_done
    movq    $0, %r13            # j = 0
.L_j1:
    cmpq    -40(%rbp), %r13
    jge     .L_j1_done
    xorps   %xmm0, %xmm0
    movq    $0, %r14            # k = 0
.L_k1:
    cmpq    -32(%rbp), %r14
    jge     .L_k1_done
    # E[i][j] += A[i*nk + k] * B[k*nj + j]
    movq    %r12, %rax
    imulq   -32(%rbp), %rax     # i*nk
    addq    %r14, %rax          # + k
    movsd   (%rdi,%rax,8), %xmm1  # A[i*nk+k]
    
    movq    %r14, %rax
    imulq   -40(%rbp), %rax     # k*nj
    addq    %r13, %rax          # + j
    movsd   (%rsi,%rax,8), %xmm2  # B[k*nj+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L_k1
.L_k1_done:
    # Store E[i][j]
    movq    %r12, %rax
    imulq   -40(%rbp), %rax     # i*nj
    addq    %r13, %rax          # + j
    movsd   %xmm0, (%r15,%rax,8)
    incq    %r13
    jmp     .L_j1
.L_j1_done:
    incq    %r12
    jmp     .L_i1
.L_i1_done:

    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    movq    $0, %r12            # i = 0 (over nj)
.L_i2:
    cmpq    -40(%rbp), %r12
    jge     .L_i2_done
    movq    $0, %r13            # j = 0 (over nl)
.L_j2:
    cmpq    -24(%rbp), %r13
    jge     .L_j2_done
    xorps   %xmm0, %xmm0
    movq    $0, %r14            # k = 0 (over nm)
.L_k2:
    cmpq    -16(%rbp), %r14
    jge     .L_k2_done
    # F[i][j] += C[i*nm + k] * D[k*nl + j]
    movq    %r12, %rax
    imulq   -16(%rbp), %rax     # i*nm
    addq    %r14, %rax          # + k
    movsd   (%rcx,%rax,8), %xmm1  # C[i*nm+k]
    
    movq    %r14, %rax
    imulq   -24(%rbp), %rax     # k*nl
    addq    %r13, %rax          # + j
    movsd   (%r8,%rax,8), %xmm2  # D[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L_k2
.L_k2_done:
    # Store F[i][j]
    movq    %r12, %rax
    imulq   -24(%rbp), %rax     # i*nl
    addq    %r13, %rax          # + j
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %r13
    jmp     .L_j2
.L_j2_done:
    incq    %r12
    jmp     .L_i2
.L_i2_done:

    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    movq    $0, %r12            # i = 0 (over ni)
    movq    -8(%rbp), %r15      # r15 = E (base pointer for E)
.L_i3:
    cmpq    -48(%rbp), %r12
    jge     .L_i3_done
    movq    $0, %r13            # j = 0 (over nl)
.L_j3:
    cmpq    -24(%rbp), %r13
    jge     .L_j3_done
    xorps   %xmm0, %xmm0
    movq    $0, %r14            # k = 0 (over nj)
.L_k3:
    cmpq    -40(%rbp), %r14
    jge     .L_k3_done
    # G[i][j] += E[i*nj + k] * F[k*nl + j]
    movq    %r12, %rax
    imulq   -40(%rbp), %rax     # i*nj
    addq    %r14, %rax          # + k
    movsd   (%r15,%rax,8), %xmm1  # E[i*nj+k]
    
    movq    %r14, %rax
    imulq   -24(%rbp), %rax     # k*nl
    addq    %r13, %rax          # + j
    movsd   (%rdx,%rax,8), %xmm2  # F[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L_k3
.L_k3_done:
    # Store G[i][j]
    movq    %r12, %rax
    imulq   -24(%rbp), %rax     # i*nl
    addq    %r13, %rax          # + j
    movsd   %xmm0, (%r11,%rax,8)
    incq    %r13
    jmp     .L_j3
.L_j3_done:
    incq    %r12
    jmp     .L_i3
.L_i3_done:

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
