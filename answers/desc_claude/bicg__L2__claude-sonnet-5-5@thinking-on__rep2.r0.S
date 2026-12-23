    .text
    .globl bicg
    .type bicg, @function
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
bicg:
    movq    8(%rsp), %r10
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b

    xorl    %r11d, %r11d
2:
    vmovsd  (%r10,%r11,8), %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax
3:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  (%r9,%rax,8), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      3b

    vmovsd  %xmm2, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    cmpq    %rsi, %r11
    jl      2b
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
