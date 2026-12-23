    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          # pointer to cell 0 in q
.Lcell:
    xorl    %r10d, %r10d
.Lvar:
    movsd   -112(%rax,%r10), %xmm2   # a
    movsd   -56(%rax,%r10), %xmm3    # b
    movsd   (%rax,%r10), %xmm4       # c
    movsd   56(%rax,%r10), %xmm5     # d
    movsd   112(%rax,%r10), %xmm6    # e
    movsd   (%rdx), %xmm15           # f

    # beta1 -> xmm7
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    movapd  %xmm4, %xmm9
    subsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm7
    mulsd   k1312(%rip), %xmm7
    mulsd   %xmm9, %xmm9
    mulsd   k14(%rip), %xmm9
    addsd   %xmm9, %xmm7
    # beta2 -> xmm8
    movapd  %xmm4, %xmm8
    addsd   %xmm8, %xmm8
    movapd  %xmm3, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm5, %xmm9
    movapd  %xmm3, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm9
    mulsd   k1312(%rip), %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   k14(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm9, %xmm8
    # beta3 -> xmm9
    movapd  %xmm5, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm4, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm6, %xmm10
    movapd  %xmm4, %xmm11
    subsd   %xmm5, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm10, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   k1312(%rip), %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   k14(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm9

    # tau
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   kabs(%rip), %xmm10
    # t1..t3
    movapd  %xmm7, %xmm14
    addsd   keps(%rip), %xmm14
    movapd  %xmm10, %xmm11
    divsd   %xmm14, %xmm11
    addsd   kone(%rip), %xmm11
    movapd  %xmm8, %xmm14
    addsd   keps(%rip), %xmm14
    movapd  %xmm10, %xmm12
    divsd   %xmm14, %xmm12
    addsd   kone(%rip), %xmm12
    movapd  %xmm9, %xmm14
    addsd   keps(%rip), %xmm14
    movapd  %xmm10, %xmm13
    divsd   %xmm14, %xmm13
    addsd   kone(%rip), %xmm13

    # P1 -> xmm7
    movapd  %xmm2, %xmm7
    mulsd   k13(%rip), %xmm7
    movapd  %xmm3, %xmm14
    mulsd   k76(%rip), %xmm14
    subsd   %xmm14, %xmm7
    movapd  %xmm4, %xmm14
    mulsd   k116(%rip), %xmm14
    addsd   %xmm14, %xmm7
    # P2 -> xmm8
    movapd  %xmm4, %xmm8
    mulsd   k56(%rip), %xmm8
    movapd  %xmm3, %xmm14
    mulsd   k16(%rip), %xmm14
    subsd   %xmm14, %xmm8
    movapd  %xmm5, %xmm14
    mulsd   k13(%rip), %xmm14
    addsd   %xmm14, %xmm8
    # P3 -> xmm9
    movapd  %xmm4, %xmm9
    mulsd   k13(%rip), %xmm9
    movapd  %xmm5, %xmm14
    mulsd   k56(%rip), %xmm14
    addsd   %xmm14, %xmm9
    movapd  %xmm6, %xmm14
    mulsd   k16(%rip), %xmm14
    subsd   %xmm14, %xmm9
    # weights plus
    movapd  %xmm11, %xmm10
    mulsd   k01(%rip), %xmm10
    movapd  %xmm10, %xmm14
    mulsd   %xmm7, %xmm14
    movapd  %xmm12, %xmm7
    mulsd   k06(%rip), %xmm7
    addsd   %xmm7, %xmm10
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm14
    movapd  %xmm13, %xmm7
    mulsd   k03(%rip), %xmm7
    addsd   %xmm7, %xmm10
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm14
    divsd   %xmm10, %xmm14
    mulsd   %xmm15, %xmm14
    movsd   kone(%rip), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm14            # u+

    # minus: M1
    movapd  %xmm2, %xmm7
    mulsd   k16(%rip), %xmm7
    movapd  %xmm3, %xmm10
    mulsd   k56(%rip), %xmm10
    subsd   %xmm7, %xmm10
    movapd  %xmm4, %xmm7
    mulsd   k13(%rip), %xmm7
    addsd   %xmm10, %xmm7
    movapd  %xmm11, %xmm8
    mulsd   k03(%rip), %xmm8
    movapd  %xmm8, %xmm9
    mulsd   %xmm7, %xmm8
    # M2
    movapd  %xmm3, %xmm7
    mulsd   k13(%rip), %xmm7
    movapd  %xmm4, %xmm10
    mulsd   k56(%rip), %xmm10
    addsd   %xmm10, %xmm7
    movapd  %xmm5, %xmm10
    mulsd   k16(%rip), %xmm10
    subsd   %xmm10, %xmm7
    movapd  %xmm12, %xmm10
    mulsd   k06(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm8
    # M3
    movapd  %xmm4, %xmm7
    mulsd   k116(%rip), %xmm7
    movapd  %xmm5, %xmm10
    mulsd   k76(%rip), %xmm10
    subsd   %xmm10, %xmm7
    movapd  %xmm6, %xmm10
    mulsd   k13(%rip), %xmm10
    addsd   %xmm10, %xmm7
    movapd  %xmm13, %xmm10
    mulsd   k01(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm10, %xmm7
    addsd   %xmm7, %xmm8
    divsd   %xmm9, %xmm8
    mulsd   %xmm15, %xmm8
    movsd   kone(%rip), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm8             # u-

    # monotonicity check
    movapd  %xmm14, %xmm7
    subsd   %xmm4, %xmm7
    movapd  %xmm4, %xmm10
    subsd   %xmm8, %xmm10
    mulsd   %xmm10, %xmm7
    xorpd   %xmm9, %xmm9
    ucomisd %xmm7, %xmm9
    jb      .Lkeep
    movapd  %xmm4, %xmm14
    movapd  %xmm4, %xmm8
.Lkeep:
    testq   %r10, %r10
    jne     .Lnotrho
    maxsd   %xmm0, %xmm14
    maxsd   %xmm0, %xmm8
.Lnotrho:
    cmpq    $32, %r10
    jne     .Lnotp
    maxsd   %xmm1, %xmm14
    maxsd   %xmm1, %xmm8
.Lnotp:
    movsd   %xmm14, (%r8,%r10)
    movsd   %xmm8, (%rcx,%r10)
    addq    $8, %r10
    cmpq    $56, %r10
    jb      .Lvar

    addq    $56, %rax
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
kabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
k1312:  .double 1.0833333333333333333333333333333
k14:    .double 0.25
keps:   .double 1e-36
kone:   .double 1.0
k13:    .double 0.33333333333333333333333333333333
k16:    .double 0.16666666666666666666666666666667
k56:    .double 0.83333333333333333333333333333333
k76:    .double 1.1666666666666666666666666666667
k116:   .double 1.8333333333333333333333333333333
k01:    .double 0.1
k03:    .double 0.3
k06:    .double 0.6
    .section .note.GNU-stack,"",@progbits
