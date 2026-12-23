    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    xorq    %r10, %r10              # i = 0
.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %r11, %r11              # j = 0
    leaq    -3(%rdi), %rax          # vector limit: j < n-3
.Lvec:
    cmpq    %rax, %r11
    jge     .Lvend
    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec
.Lvend:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
.Ltail:
    cmpq    %rdi, %r11
    jge     .Lfin
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    incq    %r11
    jmp     .Ltail
.Lfin:
    vmovsd  %xmm2, (%rcx,%r10,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %rsi
    addq    %rax, %rdx
    incq    %r10
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
