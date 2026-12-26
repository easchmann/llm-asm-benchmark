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

    # Save sizes and pointers
    movq    %rdi, %r13         # r13 = ni
    movq    %rsi, %r14         # r14 = nj
    movq    %rdx, %r15         # r15 = nk
    movq    %rcx, %rbx         # rbx = nl
    movq    %r8,  %r12         # r12 = nm

    # Pointers
    movq    %r9, %r9           # r9 = E
    movq    8(%rbp), %rdi      # rdi = A
    movq    16(%rbp), %rsi     # rsi = B
    movq    24(%rbp), %rdx     # rdx = F (output of second multiplication)
    movq    32(%rbp), %rcx     # rcx = C
    movq    40(%rbp), %r8      # r8 = D
    movq    48(%rbp), %r11     # r11 = G

    # First multiplication: E = A * B  (ni x nk) * (nk x nj) -> ni x nj
    # Use triple loop with simple scalar products for now (can optimize later)

    xorq    %rax, %rax
    movq    %r13, %rdi         # i loop
.Li1:
    xorq    %rsi, %rsi         # j loop
.Lj1:
    xorps   %xmm0, %xmm0
    movq    %r15, %rdx         # k loop
.Lk1:
    # E[i][j] += A[i*nk + k] * B[k*nj + j]
    movq    %rdi, %rax
    imulq   %r15, %rax         # i*nk
    addq    %rdx, %rax         # i*nk + k
    movsd   (%rdi,%rax,8), %xmm1   # A[...]
    movq    %rdx, %rax
    imulq   %r14, %rax         # k*nj
    addq    %rsi, %rax         # k*nj + j
    movsd   (%rsi,%rax,8), %xmm2   # B[...]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .Lk1
    # store E
    movq    %rdi, %rax
    imulq   %r14, %rax         # i*nj
    addq    %rsi, %rax         # i*nj + j
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .Lj1
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Li1

    # Second multiplication: F = C * D  (nj x nm) * (nm * nl) -> nj x nl
    movq    %r14, %rdi         # i over nj
.Li2:
    xorq    %rsi, %rsi         # j over nl
.Lj2:
    xorps   %xmm0, %xmm0
    movq    %r12, %rdx         # k over nm
.Lk2:
    # F[i][j] += C[i*nm + k] * D[k*nl + j]
    movq    %rdi, %rax
    imulq   %r12, %rax         # i*nm
    addq    %rdx, %rax
    movsd   (%rcx,%rax,8), %xmm1
    movq    %rdx, %rax
    imulq   %rbx, %rax         # k*nl
    addq    %rsi, %rax
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lk2
    # store F
    movq    %rdi, %rax
    imulq   %rbx, %rax         # i*nl
    addq    %rsi, %rax
    movsd   %xmm0, (%rdx,%rax,8)   # rdx = F
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      .Lj2
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .Li2

    # Third multiplication: G = E * F (ni x nj) * (nj * nl) -> ni x nl
    movq    %r13, %rdi         # i over ni
.Li3:
    xorq    %rsi, %rsi         # j over nl
.Lj3:
    xorps   %xmm0, %xmm0
    movq    %r14, %rdx         # k over nj
.Lk3:
    # G[i][j] += E[i*nj + k] * F[k*nl + j]
    movq    %rdi, %rax
    imulq   %r14, %rax         # i*nj
    addq    %rdx, %rax
    movsd   (%r9,%rax,8), %xmm1   # E[...]
    movq    %rdx, %rax
    imulq   %rbx, %rax         # k*nl
    addq    %rsi, %rax
    movsd   (%rdx,%rax,8), %xmm2  # F[...], note rdx holds F pointer here
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .Lk3
    # store G
    movq    %rdi, %rax
    imulq   %rbx, %rax
    addq    %rsi, %rax
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rsi
    cmpq    %rbx, %rsi
    jl      .Lj3
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Li3

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
