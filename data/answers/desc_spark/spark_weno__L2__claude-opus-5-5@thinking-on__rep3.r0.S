    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    movapd  %xmm0, %xmm14          # smalldens
    movapd  %xmm1, %xmm15          # smallpres
    leaq    112(%rsi), %rsi        # pointer to cell 0
    xorq    %r9, %r9               # i = 0
.Louter:
    movsd   (%rdx,%r9,8), %xmm13   # f
    movsd   .LONE(%rip), %xmm12
    subsd   %xmm13, %xmm12         # 1 - f
    xorq    %r10, %r10             # v = 0
.Linner:
    movsd   -112(%rsi,%r10,8), %xmm2   # a = q_{i-2}
    movsd   -56(%rsi,%r10,8), %xmm3    # b = q_{i-1}
    movsd   (%rsi,%r10,8), %xmm4       # c = q_i
    movsd   56(%rsi,%r10,8), %xmm5     # d = q_{i+1}
    movsd   112(%rsi,%r10,8), %xmm6    # e = q_{i+2}

    # beta1
    movapd  %xmm3, %xmm0
    addsd   %xmm0, %xmm0           # 2b
    movapd  %xmm2, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm4, %xmm7           # t1 = a-2b+c
    movapd  %xmm2, %xmm1
    addsd   %xmm0, %xmm0           # 4b
    subsd   %xmm0, %xmm1
    movapd  %xmm4, %xmm10
    mulsd   .LTHREE(%rip), %xmm10
    addsd   %xmm10, %xmm1          # t2 = a-4b+3c
    mulsd   %xmm7, %xmm7
    mulsd   .LC1312(%rip), %xmm7
    mulsd   %xmm1, %xmm1
    mulsd   .LQUART(%rip), %xmm1
    addsd   %xmm1, %xmm7           # beta1

    # beta2
    movapd  %xmm4, %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm3, %xmm8
    subsd   %xmm0, %xmm8
    addsd   %xmm5, %xmm8           # b-2c+d
    movapd  %xmm3, %xmm1
    subsd   %xmm5, %xmm1           # b-d
    mulsd   %xmm8, %xmm8
    mulsd   .LC1312(%rip), %xmm8
    mulsd   %xmm1, %xmm1
    mulsd   .LQUART(%rip), %xmm1
    addsd   %xmm1, %xmm8           # beta2

    # beta3
    movapd  %xmm5, %xmm0
    addsd   %xmm0, %xmm0           # 2d
    movapd  %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    addsd   %xmm6, %xmm9           # c-2d+e
    movapd  %xmm4, %xmm1
    mulsd   .LTHREE(%rip), %xmm1
    addsd   %xmm0, %xmm0           # 4d
    subsd   %xmm0, %xmm1
    addsd   %xmm6, %xmm1           # 3c-4d+e
    mulsd   %xmm9, %xmm9
    mulsd   .LC1312(%rip), %xmm9
    mulsd   %xmm1, %xmm1
    mulsd   .LQUART(%rip), %xmm1
    addsd   %xmm1, %xmm9           # beta3

    # tau5
    movapd  %xmm7, %xmm11
    subsd   %xmm9, %xmm11
    andpd   .LABS(%rip), %xmm11

    # r_k = 1 + tau/(beta_k+eps)
    addsd   .LEPS(%rip), %xmm7
    movapd  %xmm11, %xmm0
    divsd   %xmm7, %xmm0
    addsd   .LONE(%rip), %xmm0
    movapd  %xmm0, %xmm7           # r1
    addsd   .LEPS(%rip), %xmm8
    movapd  %xmm11, %xmm0
    divsd   %xmm8, %xmm0
    addsd   .LONE(%rip), %xmm0
    movapd  %xmm0, %xmm8           # r2
    addsd   .LEPS(%rip), %xmm9
    movapd  %xmm11, %xmm0
    divsd   %xmm9, %xmm0
    addsd   .LONE(%rip), %xmm0
    movapd  %xmm0, %xmm9           # r3

    # ---- plus side ----
    # P1 = a/3 - 7b/6 + 11c/6
    movapd  %xmm2, %xmm0
    mulsd   .LTHIRD(%rip), %xmm0
    movapd  %xmm3, %xmm1
    mulsd   .LSEVEN6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   .LELEVEN6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm7, %xmm1
    mulsd   .LG01(%rip), %xmm1
    movapd  %xmm1, %xmm11          # S+
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm10          # N+
    # P2 = -b/6 + 5c/6 + d/3
    movapd  %xmm4, %xmm0
    mulsd   .LFIVE6(%rip), %xmm0
    movapd  %xmm3, %xmm1
    mulsd   .LSIXTH(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LTHIRD(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   .LG06(%rip), %xmm1
    addsd   %xmm1, %xmm11
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm10
    # P3 = c/3 + 5d/6 - e/6
    movapd  %xmm4, %xmm0
    mulsd   .LTHIRD(%rip), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LFIVE6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .LSIXTH(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .LG03(%rip), %xmm1
    addsd   %xmm1, %xmm11
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm10
    divsd   %xmm11, %xmm10
    mulsd   %xmm13, %xmm10
    movapd  %xmm4, %xmm0
    mulsd   %xmm12, %xmm0
    addsd   %xmm0, %xmm10          # u+

    # ---- minus side ----
    # M1 = -a/6 + 5b/6 + c/3
    movapd  %xmm3, %xmm0
    mulsd   .LFIVE6(%rip), %xmm0
    movapd  %xmm2, %xmm1
    mulsd   .LSIXTH(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   .LTHIRD(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm7, %xmm1
    mulsd   .LG03(%rip), %xmm1
    movapd  %xmm1, %xmm11          # S-
    mulsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2           # N-
    # M2 = b/3 + 5c/6 - d/6
    movapd  %xmm3, %xmm0
    mulsd   .LTHIRD(%rip), %xmm0
    movapd  %xmm4, %xmm1
    mulsd   .LFIVE6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LSIXTH(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   .LG06(%rip), %xmm1
    addsd   %xmm1, %xmm11
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    # M3 = 11c/6 - 7d/6 + e/3
    movapd  %xmm4, %xmm0
    mulsd   .LELEVEN6(%rip), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   .LSEVEN6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm6, %xmm1
    mulsd   .LTHIRD(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm9, %xmm1
    mulsd   .LG01(%rip), %xmm1
    addsd   %xmm1, %xmm11
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    divsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2
    movapd  %xmm4, %xmm0
    mulsd   %xmm12, %xmm0
    addsd   %xmm0, %xmm2           # u-

    # monotonicity check
    movapd  %xmm10, %xmm0
    subsd   %xmm4, %xmm0           # u+ - c
    movapd  %xmm4, %xmm1
    subsd   %xmm2, %xmm1           # c - u-
    mulsd   %xmm1, %xmm0
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm0
    ja      .Lstore
    movapd  %xmm4, %xmm10
    movapd  %xmm4, %xmm2
.Lstore:
    movsd   %xmm10, (%r8,%r10,8)
    movsd   %xmm2, (%rcx,%r10,8)

    incq    %r10
    cmpq    $7, %r10
    jl      .Linner

    # clamps
    movsd   (%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   (%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)

    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Louter
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LONE:     .double 1.0
.LTHREE:   .double 3.0
.LQUART:   .double 0.25
.LC1312:   .double 1.0833333333333333
.LEPS:     .double 1e-36
.LTHIRD:   .double 0.33333333333333333
.LSIXTH:   .double 0.16666666666666667
.LFIVE6:   .double 0.83333333333333333
.LSEVEN6:  .double 1.1666666666666667
.LELEVEN6: .double 1.8333333333333333
.LG01:     .double 0.1
.LG03:     .double 0.3
.LG06:     .double 0.6

    .section .note.GNU-stack,"",@progbits
