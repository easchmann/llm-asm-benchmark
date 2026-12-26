    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    movsd   c_one(%rip), %xmm8
    movsd   c_085(%rip), %xmm9
    movsd   c_010(%rip), %xmm10
    movsd   c_075(%rip), %xmm11
    movsd   c_05(%rip), %xmm12
    movsd   c_tiny(%rip), %xmm13
    movsd   c_mask(%rip), %xmm7
    xorpd   %xmm14, %xmm14
    leaq    112(%rsi), %r8          # cell 0
1:
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm7, %xmm0            # d1
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm7, %xmm1            # d2
    maxsd   %xmm13, %xmm1           # max(d2,1e-99)? (dst=xmm1 first operand)
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b
    movsd   %xmm9, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm10, %xmm3
    minsd   %xmm8, %xmm3
    maxsd   %xmm14, %xmm3           # a
    movsd   %xmm8, %xmm6            # f = 1
    movsd   8(%r8), %xmm4           # u[i]
    ucomisd 64(%r8), %xmm4
    jbe     2f                      # not (u[i+1] < u[i])
    movsd   40(%r8), %xmm5
    mulsd   32(%r8), %xmm5          # gamma*p
    movsd   %xmm0, %xmm2
    divsd   %xmm5, %xmm2            # z
    movsd   %xmm11, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm12, %xmm5
    minsd   %xmm8, %xmm5
    maxsd   %xmm3, %xmm5            # max(a, t)
    movsd   %xmm5, %xmm6
    minsd   %xmm8, %xmm6
2:
    movsd   %xmm6, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rdi
    jnz     1b
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
c_one:  .double 1.0
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_05:   .double 0.5
c_tiny: .double 1e-99
c_mask: .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
