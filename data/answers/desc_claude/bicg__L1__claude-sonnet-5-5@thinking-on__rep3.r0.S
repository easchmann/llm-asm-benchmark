    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    movq    16(%rsp), %r10          # r (7th argument)
    # zero s
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lz:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lz

    movq    %rdi, %rbx
    andq    $-4, %rbx               # vector limit
    xorl    %r11d, %r11d            # i
.Louter:
    cmpq    %rsi, %r11
    jae     .Ldone
    vbroadcastsd (%r10,%r11,8), %ymm3
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lvec:
    cmpq    %rbx, %rax
    jae     .Lvend
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%r9,%rax,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Lvend:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ltail:
    cmpq    %rdi, %rax
    jae     .Ltend
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ltail
.Ltend:
    vmovsd  %xmm0, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    jmp     .Louter
.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
