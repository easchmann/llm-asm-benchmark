    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %rax          # pointer to cell 0
    xorl    %ecx, %ecx
    movsd   .Lone(%rip), %xmm7
    movapd  .Lmask(%rip), %xmm8
    xorpd   %xmm9, %xmm9
1:
    movsd   8(%rax), %xmm0           # u[i]
    movsd   64(%rax), %xmm1          # u[i+1]
    movapd  %xmm7, %xmm6             # default result = 1
    ucomisd %xmm0, %xmm1
    jae     2f
    movsd   88(%rax), %xmm2          # P[i+1]
    subsd   -24(%rax), %xmm2         # P[i-1]
    andpd   %xmm8, %xmm2             # d
    movsd   144(%rax), %xmm3         # P[i+2]
    subsd   -80(%rax), %xmm3         # P[i-2]
    andpd   %xmm8, %xmm3
    maxsd   .Ltiny(%rip), %xmm3
    movapd  %xmm2, %xmm4
    divsd   %xmm3, %xmm4             # b
    movsd   40(%rax), %xmm5          # gamma
    mulsd   32(%rax), %xmm5          # gamma*P[i]
    divsd   %xmm5, %xmm2             # z
    movsd   .Lc085(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .Lc010(%rip), %xmm6
    maxsd   %xmm9, %xmm6
    minsd   %xmm7, %xmm6             # f1
    movsd   .Lc075(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .Lc050(%rip), %xmm3
    minsd   %xmm7, %xmm3             # f2
    maxsd   %xmm3, %xmm6
    minsd   %xmm7, %xmm6
2:
    movsd   %xmm6, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50
    .section .note.GNU-stack,"",@progbits
