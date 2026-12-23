    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    addq    $112, %rsi
    movsd   .Lc1e99(%rip), %xmm11
    movsd   .Lone(%rip), %xmm12
    movsd   .Lc085(%rip), %xmm13
    movsd   .Lc010(%rip), %xmm14
    movsd   .Lc075(%rip), %xmm15
    movapd  .Labsmask(%rip), %xmm8
.Lloop:
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm8, %xmm0
    andpd   %xmm8, %xmm1
    movapd  %xmm11, %xmm2
    maxsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3          # b
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5          # z
    movapd  %xmm13, %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm14, %xmm6
    minsd   %xmm12, %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6          # a
    movapd  %xmm12, %xmm9         # f = 1
    movsd   64(%rsi), %xmm7       # velx(i+1)
    movsd   8(%rsi), %xmm10       # velx(i)
    ucomisd %xmm7, %xmm10
    jbe     .Lskip
    movapd  %xmm15, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   .Ltwo(%rip), %xmm10   # /0.5
    minsd   %xmm12, %xmm10        # fz
    movapd  %xmm6, %xmm9
    maxsd   %xmm10, %xmm9
.Lskip:
    minsd   %xmm12, %xmm9
    movsd   %xmm9, (%rdx)
    addq    $56, %rsi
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
.Lc1e99: .double 1e-99
.Lone:   .double 1.0
.Lc085:  .double 0.85
.Lc010:  .double 0.10
.Lc075:  .double 0.75
.Ltwo:   .double 2.0
    .section .note.GNU-stack,"",@progbits
