    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    xorl    %r10d, %r10d
    movq    %rdi, %rax
    shlq    $3, %rax                # row stride in bytes
    movq    %rdi, %rcx
    andq    $-4, %rcx               # vector loop limit
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r11d, %r11d
    jmp     .Lvcheck
.Lvloop:
    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r11
.Lvcheck:
    cmpq    %rcx, %r11
    jb      .Lvloop
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    jmp     .Ltcheck
.Ltloop:
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r11
.Ltcheck:
    cmpq    %rdi, %r11
    jb      .Ltloop
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    addq    %rax, %rsi
    addq    %rax, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
