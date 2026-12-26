    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    leaq    (,%rdi,8), %r11
    xorl    %eax, %eax
.Louter:
    cmpq    %rdi, %rax
    jge     .Ldone
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorl    %r10d, %r10d
.Linner:
    movsd   (%rsi,%r10,8), %xmm4
    mulsd   (%r8,%r10,8), %xmm4
    addsd   %xmm4, %xmm2
    movsd   (%rdx,%r10,8), %xmm5
    mulsd   (%r8,%r10,8), %xmm5
    addsd   %xmm5, %xmm3
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Linner
    movsd   %xmm2, (%rcx,%rax,8)
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%rax,8)
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %rax
    jmp     .Louter
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
