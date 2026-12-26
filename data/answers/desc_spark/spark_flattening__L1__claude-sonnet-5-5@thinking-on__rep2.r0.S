    .text
    .globl spark_flattening
    .type spark_flattening, @function

# Computes f for the cell at byte offset \off from r8 and folds it into xmm7.
.macro FL off
    movsd   \off+88(%r8), %xmm0
    subsd   \off-24(%r8), %xmm0
    andpd   %xmm8, %xmm0            # d1
    movsd   \off+144(%r8), %xmm1
    subsd   \off-80(%r8), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1            # max(d2, 1e-99)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # beta
    movsd   \off+40(%r8), %xmm3
    mulsd   \off+32(%r8), %xmm3     # gamma*p
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z
    movapd  %xmm11, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm10, %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5            # f
    movapd  %xmm12, %xmm3
    subsd   %xmm4, %xmm3
    divsd   %xmm14, %xmm3
    minsd   %xmm10, %xmm3
    maxsd   %xmm3, %xmm5            # max(f, g)
    movsd   \off+64(%r8), %xmm0     # u[j+1]
    movsd   \off-48(%r8), %xmm1     # u[j-1]
    cmpltsd %xmm1, %xmm0            # mask: u[j+1] < u[j-1]
    andpd   %xmm0, %xmm5
    andnpd  %xmm10, %xmm0
    orpd    %xmm0, %xmm5
    minsd   %xmm5, %xmm7
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movupd  .Labsmask(%rip), %xmm8
    movsd   .Ltiny(%rip), %xmm9
    movsd   .Lone(%rip), %xmm10
    movsd   .Lc085(%rip), %xmm11
    movsd   .Lc075(%rip), %xmm12
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13          # 0.85 - 0.75
    movapd  %xmm12, %xmm14
    subsd   .Lc025(%rip), %xmm14    # 0.75 - 0.25
    leaq    168(%rsi), %r8
.Lloop:
    movapd  %xmm10, %xmm7
    FL -56
    FL 0
    FL 56
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %r8
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .balign 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
