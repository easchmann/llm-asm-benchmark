    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %rsi
    xorl    %ecx, %ecx
.Lloop:
    movsd   8(%rsi), %xmm0
    movsd   64(%rsi), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lcompute
    movsd   .Lone(%rip), %xmm3
    jmp     .Lstore
.Lcompute:
    movsd   88(%rsi), %xmm2
    subsd   -24(%rsi), %xmm2
    andpd   .Labsmask(%rip), %xmm2
    movsd   144(%rsi), %xmm3
    subsd   -80(%rsi), %xmm3
    andpd   .Labsmask(%rip), %xmm3
    maxsd   .Ltiny(%rip), %xmm3
    movapd  %xmm2, %xmm4
    divsd   %xmm3, %xmm4
    movsd   40(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5
    divsd   %xmm5, %xmm2
    movsd   .C085(%rip), %xmm3
    subsd   %xmm4, %xmm3
    divsd   .C010(%rip), %xmm3
    maxsd   .Lzero(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    movsd   .C075(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .C050(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0
    maxsd   %xmm0, %xmm3
    minsd   .Lone(%rip), %xmm3
.Lstore:
    movsd   %xmm3, (%rdx,%rcx,8)
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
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
.Ltiny: .double 1e-99
.C085:  .double 0.85
.C010:  .double 0.10
.C075:  .double 0.75
.C050:  .double 0.50
    .section .note.GNU-stack,"",@progbits
