    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax
    movapd  .Labsmask(%rip), %xmm9
    movsd   .Lone(%rip), %xmm10
.Lloop:
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm9, %xmm0
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm9, %xmm1
    maxsd   .Leps(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    divsd   %xmm3, %xmm0            # z
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   .Lc010(%rip), %xmm4
    minsd   %xmm10, %xmm4
    maxsd   .Lzero(%rip), %xmm4     # a
    movsd   8(%rax), %xmm6
    comisd  64(%rax), %xmm6
    movapd  %xmm10, %xmm7           # f = 1
    jbe     .Lstore
    movsd   .Lc075(%rip), %xmm5
    subsd   %xmm0, %xmm5
    divsd   .Lc050(%rip), %xmm5
    minsd   %xmm10, %xmm5           # fz
    movapd  %xmm4, %xmm7
    maxsd   %xmm5, %xmm7            # a>fz ? a : fz
    minsd   %xmm10, %xmm7
.Lstore:
    movsd   %xmm7, (%rdx)
    addq    $56, %rax
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:  .double 1.0
.Lzero: .double 0.0
.Leps:  .double 1e-99
.Lc085: .double 0.85
.Lc010: .double 0.10
.Lc075: .double 0.75
.Lc050: .double 0.50
    .section .note.GNU-stack,"",@progbits
