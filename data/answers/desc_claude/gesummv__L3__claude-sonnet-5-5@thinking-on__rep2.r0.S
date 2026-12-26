    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    movq    %rdi, %r11
    shlq    $3, %r11
    xorl    %eax, %eax
.Lrow:
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3
    xorl    %r10d, %r10d
.Lcol:
    movsd   (%r8,%r10,8), %xmm4
    movsd   (%rsi,%r10,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   (%rdx,%r10,8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lcol
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%rax,8)
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
