    .text
    .globl spark_flattening
    .type spark_flattening, @function

.macro VAL off
    movsd   \off+88(%rax), %xmm0
    subsd   \off-24(%rax), %xmm0
    andpd   %xmm8, %xmm0              # d
    movsd   \off+144(%rax), %xmm1
    subsd   \off-80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2              # beta
    movsd   \off+40(%rax), %xmm3
    mulsd   \off+32(%rax), %xmm3
    divsd   %xmm3, %xmm0              # z
    movapd  %xmm10, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm12, %xmm4
    maxsd   %xmm14, %xmm4
    minsd   %xmm15, %xmm4             # a
    movapd  %xmm11, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm13, %xmm5
    minsd   %xmm15, %xmm5             # b
    maxsd   %xmm5, %xmm4
    movsd   \off+64(%rax), %xmm6
    cmpltsd \off-48(%rax), %xmm6
    andpd   %xmm6, %xmm4
    andnpd  %xmm15, %xmm6
    orpd    %xmm6, %xmm4
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     3f
    movapd  absmask(%rip), %xmm8
    movsd   tiny(%rip), %xmm9
    movsd   c085(%rip), %xmm10
    movsd   c075(%rip), %xmm11
    movsd   c025(%rip), %xmm13
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12            # 0.85-0.75
    movapd  %xmm11, %xmm5
    subsd   %xmm13, %xmm5
    movapd  %xmm5, %xmm13             # 0.75-0.25
    xorpd   %xmm14, %xmm14
    movsd   one(%rip), %xmm15
    leaq    168(%rsi), %rax
1:
    VAL -56
    movapd  %xmm4, %xmm7
    VAL 0
    minsd   %xmm4, %xmm7
    VAL 56
    minsd   %xmm4, %xmm7
    movsd   %xmm7, (%rdx)
    addq    $8, %rdx
    addq    $56, %rax
    decq    %rdi
    jnz     1b
3:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
tiny:
    .double 1e-99
c085:
    .double 0.85
c075:
    .double 0.75
c025:
    .double 0.25
one:
    .double 1.0
    .section .note.GNU-stack,"",@progbits
