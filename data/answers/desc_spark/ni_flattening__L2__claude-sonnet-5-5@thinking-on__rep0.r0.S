    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    test    %rdi, %rdi
    jle     .Ldone
    movapd  .Labsmask(%rip), %xmm15
    movsd   .Lone(%rip), %xmm14
    xorpd   %xmm13, %xmm13
.Lloop:
    movsd   120(%rsi), %xmm0        # u_i
    movsd   176(%rsi), %xmm1        # u_{i+1}
    movapd  %xmm14, %xmm7           # f = 1
    ucomisd %xmm0, %xmm1
    jae     .Lstore                 # not (u_{i+1} < u_i)
    movsd   200(%rsi), %xmm2        # p_{i+1}
    subsd   88(%rsi), %xmm2         # - p_{i-1}
    andpd   %xmm15, %xmm2           # dp
    movsd   256(%rsi), %xmm3        # p_{i+2}
    subsd   32(%rsi), %xmm3         # - p_{i-2}
    andpd   %xmm15, %xmm3
    maxsd   .Leta(%rip), %xmm3      # den
    movapd  %xmm2, %xmm4
    divsd   %xmm3, %xmm4            # b
    movsd   .L085(%rip), %xmm5
    subsd   %xmm4, %xmm5
    divsd   .L01(%rip), %xmm5       # (0.85-b)/0.1
    minsd   %xmm14, %xmm5
    maxsd   %xmm13, %xmm5           # a
    movsd   152(%rsi), %xmm6        # gamma
    mulsd   144(%rsi), %xmm6        # gamma*p
    divsd   %xmm6, %xmm2            # Z
    movsd   .L075(%rip), %xmm7
    subsd   %xmm2, %xmm7
    divsd   .L05(%rip), %xmm7       # (0.75-Z)/0.5
    minsd   %xmm14, %xmm7
    maxsd   %xmm5, %xmm7            # f
.Lstore:
    movsd   %xmm7, (%rdx)
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .balign 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .balign 8
.Lone:  .double 1.0
.Leta:  .double 1e-99
.L085:  .double 0.85
.L01:   .double 0.1
.L075:  .double 0.75
.L05:   .double 0.5
    .section .note.GNU-stack,"",@progbits
