    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1312: .double 1.0833333333333333
.Lc025:  .double 0.25
.Lc2:    .double 2.0
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc5:    .double 5.0
.Lc6:    .double 6.0
.Lc7:    .double 7.0
.Lc11:   .double 11.0
.Lone:   .double 1.0
.Leps:   .double 1e-36
.Ld01:   .double 0.1
.Ld06:   .double 0.6
.Ld03:   .double 0.3

    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    movapd  %xmm0, %xmm14          # smalldens
    movapd  %xmm1, %xmm15          # smallpres
    leaq    112(%rsi), %rax        # pointer to s2 of cell 0, var 0
    movq    %r8, %r10              # qp
    movq    %rcx, %r11             # qm
    xorq    %r9, %r9               # i
.Louter:
    cmpq    %rdi, %r9
    jge     .Ldone
    movq    $7, %r8
.Linner:
    movsd   -112(%rax), %xmm2      # s0
    movsd   -56(%rax), %xmm3       # s1
    movsd   (%rax), %xmm4          # s2
    movsd   56(%rax), %xmm5        # s3
    movsd   112(%rax), %xmm6       # s4

    # b1 -> xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    movapd  %xmm2, %xmm7
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1312(%rip), %xmm7
    movsd   .Lc4(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    movsd   .Lc3(%rip), %xmm9
    mulsd   %xmm4, %xmm9
    movapd  %xmm2, %xmm10
    subsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc025(%rip), %xmm10
    addsd   %xmm10, %xmm7

    # b2 -> xmm8
    movapd  %xmm4, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm3, %xmm8
    subsd   %xmm9, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc1312(%rip), %xmm8
    movapd  %xmm3, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc025(%rip), %xmm10
    addsd   %xmm10, %xmm8

    # b3 -> xmm9
    movapd  %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    movapd  %xmm4, %xmm9
    subsd   %xmm10, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lc1312(%rip), %xmm9
    movsd   .Lc3(%rip), %xmm10
    mulsd   %xmm4, %xmm10
    movsd   .Lc4(%rip), %xmm11
    mulsd   %xmm5, %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc025(%rip), %xmm10
    addsd   %xmm10, %xmm9

    # tau -> xmm10
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   .Labsmask(%rip), %xmm10

    # c1 -> xmm11, c2 -> xmm12, c3 -> xmm13
    addsd   .Leps(%rip), %xmm7
    movapd  %xmm10, %xmm11
    divsd   %xmm7, %xmm11
    addsd   .Lone(%rip), %xmm11
    addsd   .Leps(%rip), %xmm8
    movapd  %xmm10, %xmm12
    divsd   %xmm8, %xmm12
    addsd   .Lone(%rip), %xmm12
    addsd   .Leps(%rip), %xmm9
    movapd  %xmm10, %xmm13
    divsd   %xmm9, %xmm13
    addsd   .Lone(%rip), %xmm13

    # right face weights
    movsd   .Ld01(%rip), %xmm7
    mulsd   %xmm11, %xmm7
    movsd   .Ld06(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    movsd   .Ld03(%rip), %xmm9
    mulsd   %xmm13, %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    divsd   %xmm10, %xmm7
    divsd   %xmm10, %xmm8
    divsd   %xmm10, %xmm9

    # r -> xmm0
    movsd   .Lc2(%rip), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   .Lc7(%rip), %xmm1
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    movsd   .Lc11(%rip), %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc6(%rip), %xmm0
    mulsd   %xmm7, %xmm0

    movsd   .Lc5(%rip), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm3, %xmm1
    movapd  %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm1
    divsd   .Lc6(%rip), %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0

    movapd  %xmm4, %xmm1
    addsd   %xmm1, %xmm1
    movsd   .Lc5(%rip), %xmm10
    mulsd   %xmm5, %xmm10
    addsd   %xmm10, %xmm1
    subsd   %xmm6, %xmm1
    divsd   .Lc6(%rip), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    # left face weights
    movsd   .Ld03(%rip), %xmm7
    mulsd   %xmm11, %xmm7
    movsd   .Ld06(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    movsd   .Ld01(%rip), %xmm9
    mulsd   %xmm13, %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    divsd   %xmm10, %xmm7
    divsd   %xmm10, %xmm8
    divsd   %xmm10, %xmm9

    # l -> xmm11
    movsd   .Lc5(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    subsd   %xmm2, %xmm11
    movapd  %xmm4, %xmm12
    addsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    divsd   .Lc6(%rip), %xmm11
    mulsd   %xmm7, %xmm11

    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm12
    movsd   .Lc5(%rip), %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm5, %xmm12
    divsd   .Lc6(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm11

    movsd   .Lc11(%rip), %xmm12
    mulsd   %xmm4, %xmm12
    movsd   .Lc7(%rip), %xmm13
    mulsd   %xmm5, %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm6, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    divsd   .Lc6(%rip), %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm11

    # flattening
    movsd   (%rdx,%r9,8), %xmm1    # f
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7           # (1-f)*s2
    mulsd   %xmm1, %xmm0
    addsd   %xmm7, %xmm0
    mulsd   %xmm1, %xmm11
    addsd   %xmm7, %xmm11

    # monotonicity check
    movapd  %xmm0, %xmm8
    subsd   %xmm4, %xmm8
    movapd  %xmm4, %xmm9
    subsd   %xmm11, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    ucomisd %xmm10, %xmm8
    jp      .Lstore
    ja      .Lstore
    movapd  %xmm4, %xmm0
    movapd  %xmm4, %xmm11
.Lstore:
    movsd   %xmm0, (%r10)
    movsd   %xmm11, (%r11)

    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     .Linner

    # clamp density and pressure
    movsd   -56(%r10), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, -56(%r10)
    movsd   -24(%r10), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, -24(%r10)
    movsd   -56(%r11), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, -56(%r11)
    movsd   -24(%r11), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, -24(%r11)

    incq    %r9
    jmp     .Louter
.Ldone:
    ret
    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits
