    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %r8
    xorl    %ecx, %ecx
    movsd   .Lone(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    movsd   .Labs(%rip), %xmm7
    movsd   .Ltiny(%rip), %xmm8
.Lloop:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm7, %xmm0            # d1
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm7, %xmm1
    maxsd   %xmm8, %xmm1            # max(d2,1e-99)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   .L085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .L010(%rip), %xmm3
    maxsd   %xmm6, %xmm3
    minsd   %xmm5, %xmm3            # a
    movapd  %xmm5, %xmm2            # f = 1
    movsd   64(%r8), %xmm4
    comisd  8(%r8), %xmm4
    jae     .Lstore
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4          # gamma*p
    divsd   %xmm4, %xmm0            # z
    movsd   .L075(%rip), %xmm4
    subsd   %xmm0, %xmm4
    divsd   .L050(%rip), %xmm4
    minsd   %xmm5, %xmm4
    maxsd   %xmm3, %xmm4            # max(a, ...)
    movapd  %xmm4, %xmm2
    minsd   %xmm5, %xmm2
.Lstore:
    movsd   %xmm2, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.Lone:  .double 1.0
.Labs:  .quad 0x7fffffffffffffff
.Ltiny: .double 1e-99
.L085:  .double 0.85
.L010:  .double 0.10
.L075:  .double 0.75
.L050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
