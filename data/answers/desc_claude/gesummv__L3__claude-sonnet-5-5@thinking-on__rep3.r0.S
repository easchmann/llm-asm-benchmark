    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    xorq    %r10, %r10              # i = 0
    leaq    (,%rdi,8), %rax         # row stride in bytes
.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2     # sumA
    vxorpd  %xmm3, %xmm3, %xmm3     # sumB
    xorq    %r11, %r11              # j = 0
.Lcol:
    vmovsd  (%rsi,%r11,8), %xmm4
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lcol
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * sumB
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    addq    %rax, %rsi
    addq    %rax, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
