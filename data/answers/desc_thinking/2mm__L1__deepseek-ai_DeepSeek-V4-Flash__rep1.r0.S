    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r8        # ni
    movq    %rsi, %r9        # nj
    movq    %rdx, %r10       # nk
    movq    %rcx, %r11       # nl
    movsd   %xmm0, %xmm8     # alpha
    movsd   %xmm1, %xmm9     # beta
    movq    %r8, %rax
    imulq   %r9, %rax        # ni * nj

    # tmp = ni * nj doubles (already given in %rdx? No, rdx used; but we have pointer in %rdx)
    # Fix: tmp pointer is at 8(%rbp) after prologue. Let's fetch them.
    # The actual indices: 
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # 8(%rbp)=tmp, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=C, 40(%rbp)=D

    movq    16(%rbp), %r12   # A
    movq    24(%rbp), %r13   # B
    movq    32(%rbp), %r14   # C
    movq    40(%rbp), %r15   # D
    movq    8(%rbp), %rbx    # tmp

    # ---- First loop: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    xorq    %rsi, %rsi       # i = 0
.Li_loop:
    xorq    %rdi, %rdi       # j = 0
.Lj_loop:
    # Compute sum_k A[i][k]*B[k][j]
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx       # k = 0
.Lk_loop:
    movq    %rsi, %rax
    imulq   %r10, %rax       # i*nk
    addq    %rcx, %rax
    movsd   (%r12,%rax,8), %xmm1    # A[i][k]
    movq    %rcx, %rax
    imulq   %r9, %rax        # k*nj
    addq    %rdi, %rax
    mulsd   (%r13,%rax,8), %xmm1    # * B[k][j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Lk_loop

    # multiply by alpha
    mulsd   %xmm8, %xmm0
    # store to tmp[i][j]
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rdi, %rax
    movsd   %xmm0, (%rbx,%rax,8)

    incq    %rdi
    cmpq    %r9, %rdi
    jl      .Lj_loop
    incq    %rsi
    cmpq    %r8, %rsi
    jl      .Li_loop

    # ---- Second loop: D[i][j] = beta * D[i][j] + sum_k tmp[i][k]*C[k][j]
    xorq    %rsi, %rsi       # i = 0
.Li2_loop:
    xorq    %rdi, %rdi       # j = 0
.Lj2_loop:
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx       # k = 0
.Lk2_loop:
    movq    %rsi, %rax
    imulq   %r9, %rax
    addq    %rcx, %rax
    movsd   (%rbx,%rax,8), %xmm1    # tmp[i][k]
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %rdi, %rax
    mulsd   (%r14,%rax,8), %xmm1    # * C[k][j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Lk2_loop

    # beta * D[i][j]
    movq    %rsi, %rax
    imulq   %r11, %rax
    addq    %rdi, %rax
    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    # store to D[i][j]
    movsd   %xmm0, (%r15,%rax,8)

    incq    %rdi
    cmpq    %r11, %rdi
    jl      .Lj2_loop
    incq    %rsi
    cmpq    %r8, %rsi
    jl      .Li2_loop

    # restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
