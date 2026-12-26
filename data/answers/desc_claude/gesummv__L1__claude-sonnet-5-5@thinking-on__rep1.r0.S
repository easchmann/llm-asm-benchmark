    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    xorl    %eax, %eax
    movq    %rdi, %r11
    andq    $-4, %r11
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r10d, %r10d
.Lvec:
    cmpq    %r11, %r10
    jae     .Lhsum
    vmovupd (%r8,%r10,8), %ymm4
    vmulpd  (%rsi,%r10,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r10
    jmp     .Lvec
.Lhsum:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
.Ltail:
    cmpq    %rdi, %r10
    jae     .Ldone
    vmovsd  (%r8,%r10,8), %xmm4
    vmulsd  (%rsi,%r10,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r10,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r10
    jmp     .Ltail
.Ldone:
    vmovsd  %xmm2, (%rcx,%rax,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    leaq    (,%rdi,8), %r10
    addq    %r10, %rsi
    addq    %r10, %rdx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
