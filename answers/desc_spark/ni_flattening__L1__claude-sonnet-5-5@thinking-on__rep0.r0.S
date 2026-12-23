    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %r8
    movsd   .Lone(%rip), %xmm8
    movapd  .Labsmask(%rip), %xmm9
1:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm9, %xmm0            # d1
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm9, %xmm1
    maxsd   .Ltiny(%rip), %xmm1     # max(d2,1e-99)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   .L085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .L010(%rip), %xmm3
    minsd   %xmm8, %xmm3
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3            # a
    movsd   64(%r8), %xmm4
    comisd  8(%r8), %xmm4
    jae     2f
    movsd   40(%r8), %xmm5
    mulsd   32(%r8), %xmm5
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6            # z
    movsd   .L075(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .L050(%rip), %xmm7
    minsd   %xmm8, %xmm7
    maxsd   %xmm3, %xmm7
    minsd   %xmm8, %xmm7
    jmp     3f
2:
    movapd  %xmm8, %xmm7
3:
    movsd   %xmm7, (%rdx)
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:  .double 1.0
.Ltiny: .double 1e-99
.L085:  .double 0.85
.L010:  .double 0.10
.L075:  .double 0.75
.L050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
