    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %r8          # base of cell 0 (56 bytes per cell)
    xorpd   %xmm4, %xmm4            # 0.0
1:
    movsd   88(%r8), %xmm0          # p[i+1]
    subsd   -24(%r8), %xmm0         # - p[i-1]
    andpd   absmask(%rip), %xmm0    # d1
    movsd   144(%r8), %xmm1         # p[i+2]
    subsd   -80(%r8), %xmm1         # - p[i-2]
    andpd   absmask(%rip), %xmm1    # d2
    maxsd   c_tiny(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   c_085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   c_010(%rip), %xmm3
    minsd   c_one(%rip), %xmm3
    maxsd   %xmm4, %xmm3            # a
    movsd   c_one(%rip), %xmm5      # f = 1
    movsd   64(%r8), %xmm6          # u[i+1]
    comisd  8(%r8), %xmm6           # compare with u[i]
    jae     2f
    movsd   40(%r8), %xmm7          # gamma
    mulsd   32(%r8), %xmm7          # gamma*p
    divsd   %xmm7, %xmm0            # z
    movsd   c_075(%rip), %xmm7
    subsd   %xmm0, %xmm7
    divsd   c_05(%rip), %xmm7
    minsd   c_one(%rip), %xmm7
    maxsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm5
    minsd   c_one(%rip), %xmm5
2:
    movsd   %xmm5, (%rdx)
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
c_tiny: .double 1e-99
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_05:   .double 0.50
c_one:  .double 1.0

    .section .note.GNU-stack,"",@progbits
