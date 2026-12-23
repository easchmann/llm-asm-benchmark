    .text
    .globl bicg
    .type bicg, @function
bicg:
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    movq    8(%rsp), %r10
    pushq   %rbx
    movq    %rdi, %rbx
    andq    $-4, %rbx              # vector limit

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lzs:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzs

    xorl    %r11d, %r11d           # i
.Louter:
    vbroadcastsd (%r10,%r11,8), %ymm1
    vxorpd  %xmm2, %xmm2, %xmm2    # q accumulator
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jge     .Ltail
.Lvec:
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm3, %ymm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
.Ltl:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltl
.Ldone:
    vmovsd  %xmm2, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Louter

    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
