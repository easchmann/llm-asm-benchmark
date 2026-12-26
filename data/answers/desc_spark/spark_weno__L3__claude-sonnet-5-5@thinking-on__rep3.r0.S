    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    movapd  %xmm0, %xmm14          # smalldens
    movapd  %xmm1, %xmm15          # smallpres
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    xorl    %r9d, %r9d
.Lvar:
    movsd   (%rsi,%r9), %xmm2
    movsd   56(%rsi,%r9), %xmm3
    movsd   112(%rsi,%r9), %xmm4
    movsd   168(%rsi,%r9), %xmm5
    movsd   224(%rsi,%r9), %xmm6
    # b1 -> xmm8
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm2, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm4, %xmm8
    addsd   %xmm7, %xmm7
    movapd  %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   C3(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm8, %xmm8
    mulsd   C1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   C025(%rip), %xmm9
    addsd   %xmm9, %xmm8
    # b2 -> xmm9
    movapd  %xmm4, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm5, %xmm9
    movapd  %xmm3, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm9
    mulsd   C1312(%rip), %xmm9
    mulsd   %xmm10, %xmm10
    mulsd   C025(%rip), %xmm10
    addsd   %xmm10, %xmm9
    # b3 -> xmm10
    movapd  %xmm5, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm4, %xmm10
    subsd   %xmm7, %xmm10
    addsd   %xmm6, %xmm10
    addsd   %xmm7, %xmm7
    movapd  %xmm4, %xmm11
    mulsd   C3(%rip), %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm6, %xmm11
    mulsd   %xmm10, %xmm10
    mulsd   C1312(%rip), %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   C025(%rip), %xmm11
    addsd   %xmm11, %xmm10
    # tau
    movapd  %xmm8, %xmm7
    subsd   %xmm10, %xmm7
    andpd   ABSMASK(%rip), %xmm7
    # c1, c2, c3
    addsd   EPS(%rip), %xmm8
    movapd  %xmm7, %xmm11
    divsd   %xmm8, %xmm11
    addsd   ONE(%rip), %xmm11
    addsd   EPS(%rip), %xmm9
    movapd  %xmm7, %xmm12
    divsd   %xmm9, %xmm12
    addsd   ONE(%rip), %xmm12
    addsd   EPS(%rip), %xmm10
    movapd  %xmm7, %xmm13
    divsd   %xmm10, %xmm13
    addsd   ONE(%rip), %xmm13
    # right weights
    movapd  %xmm11, %xmm8
    mulsd   C01(%rip), %xmm8
    movapd  %xmm12, %xmm9
    mulsd   C06(%rip), %xmm9
    movapd  %xmm13, %xmm10
    mulsd   C03(%rip), %xmm10
    # r1
    movapd  %xmm2, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm3, %xmm1
    mulsd   C7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   C11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm8, %xmm0
    # r2
    movapd  %xmm4, %xmm1
    mulsd   C5(%rip), %xmm1
    subsd   %xmm3, %xmm1
    movapd  %xmm5, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    # r3
    movapd  %xmm5, %xmm1
    mulsd   C5(%rip), %xmm1
    movapd  %xmm4, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm1
    subsd   %xmm6, %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm1
    addsd   %xmm9, %xmm1
    addsd   %xmm10, %xmm1
    mulsd   C6(%rip), %xmm1
    divsd   %xmm1, %xmm0           # right face
    # left weights
    movapd  %xmm11, %xmm8
    mulsd   C03(%rip), %xmm8
    movapd  %xmm12, %xmm9
    mulsd   C06(%rip), %xmm9
    movapd  %xmm13, %xmm10
    mulsd   C01(%rip), %xmm10
    # l1
    movapd  %xmm3, %xmm11
    mulsd   C5(%rip), %xmm11
    subsd   %xmm2, %xmm11
    movapd  %xmm4, %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm11
    mulsd   %xmm8, %xmm11
    # l2
    movapd  %xmm4, %xmm1
    mulsd   C5(%rip), %xmm1
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm1
    subsd   %xmm5, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm11
    # l3
    movapd  %xmm4, %xmm1
    mulsd   C11(%rip), %xmm1
    movapd  %xmm5, %xmm12
    mulsd   C7(%rip), %xmm12
    subsd   %xmm12, %xmm1
    movapd  %xmm6, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm11
    movapd  %xmm8, %xmm1
    addsd   %xmm9, %xmm1
    addsd   %xmm10, %xmm1
    mulsd   C6(%rip), %xmm1
    divsd   %xmm1, %xmm11          # left face
    # flat mix
    movsd   (%rdx), %xmm13
    movsd   ONE(%rip), %xmm12
    subsd   %xmm13, %xmm12
    mulsd   %xmm4, %xmm12
    mulsd   %xmm13, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm13, %xmm11
    addsd   %xmm12, %xmm11
    # monotonicity check
    movapd  %xmm0, %xmm1
    subsd   %xmm4, %xmm1
    movapd  %xmm4, %xmm7
    subsd   %xmm11, %xmm7
    mulsd   %xmm7, %xmm1
    xorpd   %xmm7, %xmm7
    comisd  %xmm1, %xmm7
    jb      .Lkeep
    movapd  %xmm4, %xmm0
    movapd  %xmm4, %xmm11
.Lkeep:
    movsd   %xmm11, (%rcx,%r9)
    movsd   %xmm0, (%r8,%r9)
    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvar
    # floors
    movsd   (%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   (%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)
    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 4
ABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .p2align 3
C1312:  .double 1.0833333333333333333
C025:   .double 0.25
EPS:    .double 1e-36
ONE:    .double 1.0
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3
C3:     .double 3.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
    .section .note.GNU-stack,"",@progbits
