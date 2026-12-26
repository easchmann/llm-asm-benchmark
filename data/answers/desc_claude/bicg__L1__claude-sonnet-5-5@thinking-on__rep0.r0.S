    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10          # r
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero

    movq    %rdi, %r11
    andq    $-4, %r11              # m rounded down to multiple of 4
.Lrow:
    vbroadcastsd (%r10), %ymm1     # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.Lvec:
    cmpq    %r11, %rax
    jae     .Lvdone
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  (%r9,%rax,8), %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Lvdone:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Ltail:
    cmpq    %rdi, %rax
    jae     .Ltdone
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  (%r9,%rax,8), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ltail
.Ltdone:
    vmovsd  %xmm2, (%r8)
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
