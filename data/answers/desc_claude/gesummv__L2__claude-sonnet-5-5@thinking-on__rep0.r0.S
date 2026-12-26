    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    mov     %rdi, %rax
    and     $-4, %rax
    xor     %r10d, %r10d
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %r11d, %r11d
.Lvec:
    cmp     %rax, %r11
    jae     .Lvend
    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    add     $4, %r11
    jmp     .Lvec
.Lvend:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
.Ltail:
    cmp     %rdi, %r11
    jae     .Ldone
    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    inc     %r11
    jmp     .Ltail
.Ldone:
    vmovsd  %xmm2, (%rcx,%r10,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx
    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
