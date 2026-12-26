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

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

    # Save sizes
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %r15         # r15 = nl
    movq    %r8,  %rbx         # rbx = nm

    # Load pointers
    movq    %r9, %r9           # r9 = E (already in r9)
    movq    8(%rbp), %rdi      # rdi = A
    movq    16(%rbp), %rsi     # rsi = B
    movq    24(%rbp), %rdx     # rdx = F
    movq    32(%rbp), %rcx     # rcx = C
    movq    40(%rbp), %r8      # r8 = D
    movq    48(%rbp), %r11     # r11 = G

    # Temporary storage for loop counters (i, j, k) on stack
    subq    $32, %rsp          # allocate space

    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    movq    $0, -8(%rbp)       # i = 0
.L_i1:
    movq    -8(%rbp), %rax
    cmpq    %r12, %rax
    jge     .L_i1_done
    movq    $0, -16(%rbp)      # j = 0
.L_j1:
    movq    -16(%rbp), %rax
    cmpq    %r13, %rax
    jge     .L_j1_done
    xorps   %xmm0, %xmm0
    movq    $0, -24(%rbp)      # k = 0
.L_k1:
    movq    -24(%rbp), %rax
    cmpq    %r14, %rax
    jge     .L_k1_done
    # E[i][j] += A[i*nk + k] * B[k*nj + j]
    movq    -8(%rbp), %rax     # i
    imulq   %r14, %rax         # i*nk
    addq    -24(%rbp), %rax    # + k
    movsd   (%rdi,%rax,8), %xmm1  # A[i*nk+k]
    
    movq    -24(%rbp), %rax    # k
    imulq   %r13, %rax         # k*nj
    addq    -16(%rbp), %rax    # + j
    movsd   (%rsi,%rax,8), %xmm2  # B[k*nj+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -24(%rbp)
    jmp     .L_k1
.L_k1_done:
    # Store E[i][j]
    movq    -8(%rbp), %rax     # i
    imulq   %r13, %rax         # i*nj
    addq    -16(%rbp), %rax    # + j
    movsd   %xmm0, (%r9,%rax,8)
    incq    -16(%rbp)
    jmp     .L_j1
.L_j1_done:
    incq    -8(%rbp)
    jmp     .L_i1
.L_i1_done:

    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    movq    $0, -8(%rbp)       # i = 0 (over nj)
.L_i2:
    movq    -8(%rbp), %rax
    cmpq    %r13, %rax
    jge     .L_i2_done
    movq    $0, -16(%rbp)      # j = 0 (over nl)
.L_j2:
    movq    -16(%rbp), %rax
    cmpq    %r15, %rax
    jge     .L_j2_done
    xorps   %xmm0, %xmm0
    movq    $0, -24(%rbp)      # k = 0 (over nm)
.L_k2:
    movq    -24(%rbp), %rax
    cmpq    %rbx, %rax
    jge     .L_k2_done
    # F[i][j] += C[i*nm + k] * D[k*nl + j]
    movq    -8(%rbp), %rax     # i
    imulq   %rbx, %rax         # i*nm
    addq    -24(%rbp), %rax    # + k
    movsd   (%rcx,%rax,8), %xmm1  # C[i*nm+k]
    
    movq    -24(%rbp), %rax    # k
    imulq   %r15, %rax         # k*nl
    addq    -16(%rbp), %rax    # + j
    movsd   (%r8,%rax,8), %xmm2  # D[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -24(%rbp)
    jmp     .L_k2
.L_k2_done:
    # Store F[i][j]
    movq    -8(%rbp), %rax     # i
    imulq   %r15, %rax         # i*nl
    addq    -16(%rbp), %rax    # + j
    movsd   %xmm0, (%rdx,%rax,8)
    incq    -16(%rbp)
    jmp     .L_j2
.L_j2_done:
    incq    -8(%rbp)
    jmp     .L_i2
.L_i2_done:

    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    movq    $0, -8(%rbp)       # i = 0 (over ni)
.L_i3:
    movq    -8(%rbp), %rax
    cmpq    %r12, %rax
    jge     .L_i3_done
    movq    $0, -16(%rbp)      # j = 0 (over nl)
.L_j3:
    movq    -16(%rbp), %rax
    cmpq    %r15, %rax
    jge     .L_j3_done
    xorps   %xmm0, %xmm0
    movq    $0, -24(%rbp)      # k = 0 (over nj)
.L_k3:
    movq    -24(%rbp), %rax
    cmpq    %r13, %rax
    jge     .L_k3_done
    # G[i][j] += E[i*nj + k] * F[k*nl + j]
    movq    -8(%rbp), %rax     # i
    imulq   %r13, %rax         # i*nj
    addq    -24(%rbp), %rax    # + k
    movsd   (%r9,%rax,8), %xmm1  # E[i*nj+k]
    
    movq    -24(%rbp), %rax    # k
    imulq   %r15, %rax         # k*nl
    addq    -16(%rbp), %rax    # + j
    movsd   (%rdx,%rax,8), %xmm2  # F[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -24(%rbp)
    jmp     .L_k3
.L_k3_done:
    # Store G[i][j]
    movq    -8(%rbp), %rax     # i
    imulq   %r15, %rax         # i*nl
    addq    -16(%rbp), %rax    # + j
    movsd   %xmm0, (%r11,%rax,8)
    incq    -16(%rbp)
    jmp     .L_j3
.L_j3_done:
    incq    -8(%rbp)
    jmp     .L_i3
.L_i3_done:

    addq    $32, %rsp          # deallocate stack space
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
