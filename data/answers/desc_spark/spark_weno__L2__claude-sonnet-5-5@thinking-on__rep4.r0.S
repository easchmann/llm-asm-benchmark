    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rsi, %r9
.Lcell:
    movsd   (%rdx), %xmm15
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm15, %xmm7
    movsd   %xmm7, -16(%rsp)
    xorl    %eax, %eax
.Lvar:
    movsd   (%r9,%rax), %xmm2
    movsd   56(%r9,%rax), %xmm3
    movsd   112(%r9,%rax), %xmm4
    movsd   168(%r9,%rax), %xmm5
    movsd   224(%r9,%rax), %xmm6
    # beta1
    movapd  %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .K1312(%rip), %xmm7
    movapd  %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    addsd   %xmm4, %xmm9
    addsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .K025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm7, %xmm11
    # beta2
    movapd  %xmm3, %xmm7
    subsd   %xmm4, %xmm7
    subsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .K1312(%rip), %xmm7
    movapd  %xmm3, %xmm8
    subsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .K025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm7, %xmm12
    # beta3
    movapd  %xmm4, %xmm7
    subsd   %xmm5, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .K1312(%rip), %xmm7
    movapd  %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8
    movapd  %xmm5, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm6, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .K025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm7, %xmm13
    # tau
    movapd  %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    movsd   .Labsmask(%rip), %xmm7
    andpd   %xmm7, %xmm14
    # r_k = 1 + tau/(beta_k+eps)
    addsd   .Leps(%rip), %xmm11
    addsd   .Leps(%rip), %xmm12
    addsd   .Leps(%rip), %xmm13
    movapd  %xmm14, %xmm7
    divsd   %xmm11, %xmm7
    addsd   .Lone(%rip), %xmm7
    movapd  %xmm7, %xmm11
    movapd  %xmm14, %xmm7
    divsd   %xmm12, %xmm7
    addsd   .Lone(%rip), %xmm7
    movapd  %xmm7, %xmm12
    movapd  %xmm14, %xmm7
    divsd   %xmm13, %xmm7
    addsd   .Lone(%rip), %xmm7
    movapd  %xmm7, %xmm13
    # plus: P1
    movapd  %xmm2, %xmm7
    mulsd   .K13(%rip), %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .K76(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    mulsd   .K116(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm11, %xmm9
    mulsd   .G01(%rip), %xmm9
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    movapd  %xmm7, %xmm10
    # P2
    movapd  %xmm4, %xmm7
    mulsd   .K56(%rip), %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .K16(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .K13(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm12, %xmm9
    mulsd   .G06(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm10
    # P3
    movapd  %xmm4, %xmm7
    mulsd   .K13(%rip), %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .K56(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm6, %xmm8
    mulsd   .K16(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm13, %xmm9
    mulsd   .G03(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm10
    divsd   %xmm14, %xmm10
    movapd  %xmm4, %xmm7
    mulsd   -16(%rsp), %xmm7
    mulsd   %xmm15, %xmm10
    addsd   %xmm7, %xmm10
    movsd   %xmm10, -24(%rsp)
    # minus: M1
    movapd  %xmm3, %xmm7
    mulsd   .K56(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   .K16(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    mulsd   .K13(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm11, %xmm9
    mulsd   .G03(%rip), %xmm9
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    movapd  %xmm7, %xmm10
    # M2
    movapd  %xmm3, %xmm7
    mulsd   .K13(%rip), %xmm7
    movapd  %xmm4, %xmm8
    mulsd   .K56(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .K16(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm12, %xmm9
    mulsd   .G06(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm10
    # M3
    movapd  %xmm4, %xmm7
    mulsd   .K116(%rip), %xmm7
    movapd  %xmm5, %xmm8
    mulsd   .K76(%rip), %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm6, %xmm8
    mulsd   .K13(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm13, %xmm9
    mulsd   .G01(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm10
    divsd   %xmm14, %xmm10
    movapd  %xmm4, %xmm7
    mulsd   -16(%rsp), %xmm7
    mulsd   %xmm15, %xmm10
    addsd   %xmm7, %xmm10
    # monotonicity check
    movsd   -24(%rsp), %xmm9
    movapd  %xmm9, %xmm7
    subsd   %xmm4, %xmm7
    movapd  %xmm4, %xmm8
    subsd   %xmm10, %xmm8
    mulsd   %xmm8, %xmm7
    pxor    %xmm8, %xmm8
    ucomisd %xmm8, %xmm7
    ja      .Lkeep
    movapd  %xmm4, %xmm9
    movapd  %xmm4, %xmm10
.Lkeep:
    movsd   %xmm10, (%rcx,%rax)
    movsd   %xmm9, (%r8,%rax)
    addq    $8, %rax
    cmpq    $56, %rax
    jb      .Lvar
    # clamps
    movsd   (%rcx), %xmm7
    maxsd   %xmm0, %xmm7
    movsd   %xmm7, (%rcx)
    movsd   32(%rcx), %xmm7
    maxsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%rcx)
    movsd   (%r8), %xmm7
    maxsd   %xmm0, %xmm7
    movsd   %xmm7, (%r8)
    movsd   32(%r8), %xmm7
    maxsd   %xmm1, %xmm7
    movsd   %xmm7, 32(%r8)
    addq    $56, %r9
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
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:   .double 1.0
.Leps:   .double 1e-36
.K1312:  .double 1.0833333333333333
.K025:   .double 0.25
.K13:    .double 0.3333333333333333
.K16:    .double 0.16666666666666666
.K56:    .double 0.8333333333333334
.K76:    .double 1.1666666666666667
.K116:   .double 1.8333333333333333
.G01:    .double 0.1
.G03:    .double 0.3
.G06:    .double 0.6
    .section .note.GNU-stack,"",@progbits
