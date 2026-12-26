    .text
    .globl gemver
    .type gemver, @function
gemver:
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
    testq   %rdi, %rdi
    jle     .Ldone

    # Phase 1: A += u1*v1 + u2*v2
    movq    %rsi, %r11
    xorl    %r10d, %r10d
.Lp1i:
    movsd   (%rdx,%r10,8), %xmm2
    movsd   (%r8,%r10,8), %xmm3
    xorl    %eax, %eax
.Lp1j:
    movsd   (%rcx,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%rax,8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%r11,%rax,8), %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp1j
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lp1i

    # Phase 2: x += beta*A^T*y ; x += z
    movq    16(%rsp), %r8        # x
    movq    24(%rsp), %r9        # y
    movq    %rsi, %r11
    xorl    %r10d, %r10d
.Lp2i:
    movsd   (%r9,%r10,8), %xmm2
    xorl    %eax, %eax
.Lp2j:
    movsd   (%r11,%rax,8), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r8,%rax,8), %xmm4
    movsd   %xmm4, (%r8,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp2j
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lp2i

    movq    32(%rsp), %rcx       # z
    xorl    %eax, %eax
.Lpz:
    movsd   (%r8,%rax,8), %xmm4
    addsd   (%rcx,%rax,8), %xmm4
    movsd   %xmm4, (%r8,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lpz

    # Phase 3: w += alpha*A*x
    movq    8(%rsp), %r9         # w
    movq    %rsi, %r11
    xorl    %r10d, %r10d
.Lp3i:
    movsd   (%r9,%r10,8), %xmm4
    xorl    %eax, %eax
.Lp3j:
    movsd   (%r11,%rax,8), %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   (%r8,%rax,8), %xmm5
    addsd   %xmm5, %xmm4
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp3j
    movsd   %xmm4, (%r9,%r10,8)
    leaq    (%r11,%rdi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lp3i

.Ldone:
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
