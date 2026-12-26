    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %rax
    testq   %rdi, %rdi
    jle     .Ldone
    movapd  .Labsmask(%rip), %xmm7
.Lloop:
    movsd   64(%rax), %xmm1          # vx[i+1]
    movsd   8(%rax), %xmm2           # vx[i]
    movsd   .Lone(%rip), %xmm0
    ucomisd %xmm1, %xmm2
    jbe     .Lstore                  # not (vx[i] > vx[i+1]) -> 1
    movsd   88(%rax), %xmm3          # P[i+1]
    subsd   -24(%rax), %xmm3         # - P[i-1]
    andpd   %xmm7, %xmm3             # d
    movsd   144(%rax), %xmm4         # P[i+2]
    subsd   -80(%rax), %xmm4         # - P[i-2]
    andpd   %xmm7, %xmm4
    maxsd   .Leps(%rip), %xmm4
    movapd  %xmm3, %xmm5
    divsd   %xmm4, %xmm5             # b
    movsd   40(%rax), %xmm6          # gamma
    mulsd   32(%rax), %xmm6          # gamma*P
    divsd   %xmm6, %xmm3             # z
    movsd   .C085(%rip), %xmm0
    subsd   %xmm5, %xmm0
    divsd   .C010(%rip), %xmm0
    maxsd   .Lzero(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0
    movsd   .C075(%rip), %xmm1
    subsd   %xmm3, %xmm1
    divsd   .C050(%rip), %xmm1
    minsd   .Lone(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    minsd   .Lone(%rip), %xmm0
.Lstore:
    movsd   %xmm0, (%rdx)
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
.C085:  .double 0.85
.C010:  .double 0.10
.C075:  .double 0.75
.C050:  .double 0.50

    .section .note.GNU-stack,"",@progbits
