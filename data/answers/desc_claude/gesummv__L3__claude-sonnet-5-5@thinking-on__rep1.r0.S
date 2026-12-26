    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    test    %rdi, %rdi
    jle     .Ldone
    xor     %r10, %r10
.Li:
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    xor     %r11, %r11
.Lj:
    vmovsd  (%r8,%r11,8), %xmm6
    vmulsd  (%rsi,%r11,8), %xmm6, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm6, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    inc     %r11
    cmp     %rdi, %r11
    jl      .Lj
    vmovsd  %xmm2, (%rcx,%r10,8)
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    lea     (%rsi,%rdi,8), %rsi
    lea     (%rdx,%rdi,8), %rdx
    inc     %r10
    cmp     %rdi, %r10
    jl      .Li
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
