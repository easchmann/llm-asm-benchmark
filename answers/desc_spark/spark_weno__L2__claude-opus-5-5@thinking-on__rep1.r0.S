# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

        .section .rodata
        .align 16
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc13_12:   .double 1.0833333333333333
.Lc1_4:     .double 0.25
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.Leps:      .double 1.0e-36
.Lone:      .double 1.0
.Lg01:      .double 0.1
.Lg06:      .double 0.6
.Lg03:      .double 0.3
.Lc1_3:     .double 0.3333333333333333
.Lc7_6:     .double 1.1666666666666667
.Lc11_6:    .double 1.8333333333333333
.Lc5_6:     .double 0.8333333333333334
.Lc1_6:     .double 0.16666666666666666

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        movapd  %xmm0, %xmm14           # smalldens
        movapd  %xmm1, %xmm15           # smallpres
        leaq    112(%rsi), %r9          # pointer to cell 0
        testq   %rdi, %rdi
        jle     .Ldone

.Lcell:
        xorl    %eax, %eax              # v = 0
.Lvar:
        movsd   -112(%r9,%rax,8), %xmm2 # a = q_{i-2}
        movsd   -56(%r9,%rax,8), %xmm3  # b = q_{i-1}
        movsd   (%r9,%rax,8), %xmm4     # c = q_i
        movsd   56(%r9,%rax,8), %xmm5   # d = q_{i+1}
        movsd   112(%r9,%rax,8), %xmm6  # e = q_{i+2}

        # beta1 -> xmm7
        movapd  %xmm2, %xmm7
        subsd   %xmm3, %xmm7
        subsd   %xmm3, %xmm7
        addsd   %xmm4, %xmm7            # a - 2b + c
        mulsd   %xmm7, %xmm7
        mulsd   .Lc13_12(%rip), %xmm7
        movapd  %xmm3, %xmm9
        mulsd   .Lc4(%rip), %xmm9
        movapd  %xmm2, %xmm8
        subsd   %xmm9, %xmm8
        movapd  %xmm4, %xmm9
        mulsd   .Lc3(%rip), %xmm9
        addsd   %xmm9, %xmm8            # a - 4b + 3c
        mulsd   %xmm8, %xmm8
        mulsd   .Lc1_4(%rip), %xmm8
        addsd   %xmm8, %xmm7

        # beta2 -> xmm8
        movapd  %xmm3, %xmm8
        subsd   %xmm4, %xmm8
        subsd   %xmm4, %xmm8
        addsd   %xmm5, %xmm8            # b - 2c + d
        mulsd   %xmm8, %xmm8
        mulsd   .Lc13_12(%rip), %xmm8
        movapd  %xmm3, %xmm9
        subsd   %xmm5, %xmm9            # b - d
        mulsd   %xmm9, %xmm9
        mulsd   .Lc1_4(%rip), %xmm9
        addsd   %xmm9, %xmm8

        # beta3 -> xmm9
        movapd  %xmm4, %xmm9
        subsd   %xmm5, %xmm9
        subsd   %xmm5, %xmm9
        addsd   %xmm6, %xmm9            # c - 2d + e
        mulsd   %xmm9, %xmm9
        mulsd   .Lc13_12(%rip), %xmm9
        movapd  %xmm4, %xmm10
        mulsd   .Lc3(%rip), %xmm10
        movapd  %xmm5, %xmm11
        mulsd   .Lc4(%rip), %xmm11
        subsd   %xmm11, %xmm10
        addsd   %xmm6, %xmm10           # 3c - 4d + e
        mulsd   %xmm10, %xmm10
        mulsd   .Lc1_4(%rip), %xmm10
        addsd   %xmm10, %xmm9

        # tau5 -> xmm10
        movapd  %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        andpd   .Labsmask(%rip), %xmm10

        # r_k = 1 + tau/(beta_k + eps)
        addsd   .Leps(%rip), %xmm7
        movapd  %xmm10, %xmm11
        divsd   %xmm7, %xmm11
        addsd   .Lone(%rip), %xmm11     # r1
        addsd   .Leps(%rip), %xmm8
        movapd  %xmm10, %xmm12
        divsd   %xmm8, %xmm12
        addsd   .Lone(%rip), %xmm12     # r2
        addsd   .Leps(%rip), %xmm9
        movapd  %xmm10, %xmm13
        divsd   %xmm9, %xmm13
        addsd   .Lone(%rip), %xmm13     # r3

        # ---- plus face ----
        movapd  %xmm11, %xmm7
        mulsd   .Lg01(%rip), %xmm7
        movapd  %xmm12, %xmm8
        mulsd   .Lg06(%rip), %xmm8
        movapd  %xmm13, %xmm9
        mulsd   .Lg03(%rip), %xmm9
        movapd  %xmm7, %xmm10
        addsd   %xmm8, %xmm10
        addsd   %xmm9, %xmm10
        divsd   %xmm10, %xmm7
        divsd   %xmm10, %xmm8
        divsd   %xmm10, %xmm9
        # P1
        movapd  %xmm2, %xmm0
        mulsd   .Lc1_3(%rip), %xmm0
        movapd  %xmm3, %xmm1
        mulsd   .Lc7_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm4, %xmm1
        mulsd   .Lc11_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm7
        # P2
        movapd  %xmm4, %xmm0
        mulsd   .Lc5_6(%rip), %xmm0
        movapd  %xmm3, %xmm1
        mulsd   .Lc1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .Lc1_3(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm8
        addsd   %xmm8, %xmm7
        # P3
        movapd  %xmm4, %xmm0
        mulsd   .Lc1_3(%rip), %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .Lc5_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm6, %xmm1
        mulsd   .Lc1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm9
        addsd   %xmm9, %xmm7            # xmm7 = weno+

        # ---- minus face ----
        movapd  %xmm11, %xmm8
        mulsd   .Lg03(%rip), %xmm8
        movapd  %xmm12, %xmm9
        mulsd   .Lg06(%rip), %xmm9
        movapd  %xmm13, %xmm10
        mulsd   .Lg01(%rip), %xmm10
        movapd  %xmm8, %xmm0
        addsd   %xmm9, %xmm0
        addsd   %xmm10, %xmm0
        divsd   %xmm0, %xmm8
        divsd   %xmm0, %xmm9
        divsd   %xmm0, %xmm10
        # M1 = -(1/6)a + (5/6)b + (1/3)c
        movapd  %xmm3, %xmm0
        mulsd   .Lc5_6(%rip), %xmm0
        movapd  %xmm2, %xmm1
        mulsd   .Lc1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm4, %xmm1
        mulsd   .Lc1_3(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm8
        # M2 = (1/3)b + (5/6)c - (1/6)d
        movapd  %xmm3, %xmm0
        mulsd   .Lc1_3(%rip), %xmm0
        movapd  %xmm4, %xmm1
        mulsd   .Lc5_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .Lc1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm9
        addsd   %xmm9, %xmm8
        # M3 = (11/6)c - (7/6)d + (1/3)e
        movapd  %xmm4, %xmm0
        mulsd   .Lc11_6(%rip), %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .Lc7_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm6, %xmm1
        mulsd   .Lc1_3(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm10
        addsd   %xmm10, %xmm8           # xmm8 = weno-

        # flattening
        movsd   (%rdx), %xmm11          # f
        movsd   .Lone(%rip), %xmm12
        subsd   %xmm11, %xmm12          # 1 - f
        movapd  %xmm4, %xmm13
        mulsd   %xmm12, %xmm13          # (1-f)*c
        mulsd   %xmm11, %xmm7
        addsd   %xmm13, %xmm7           # u+
        mulsd   %xmm11, %xmm8
        addsd   %xmm13, %xmm8           # u-

        # extremum check
        movapd  %xmm7, %xmm0
        subsd   %xmm4, %xmm0            # u+ - c
        movapd  %xmm4, %xmm1
        subsd   %xmm8, %xmm1            # c - u-
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm0, %xmm1            # 0 >= prod ?
        jb      .Lnoreset
        movapd  %xmm4, %xmm7
        movapd  %xmm4, %xmm8
.Lnoreset:
        cmpq    $0, %rax
        jne     .Lnotdens
        maxsd   %xmm14, %xmm7
        maxsd   %xmm14, %xmm8
        jmp     .Lstore
.Lnotdens:
        cmpq    $4, %rax
        jne     .Lstore
        maxsd   %xmm15, %xmm7
        maxsd   %xmm15, %xmm8
.Lstore:
        movsd   %xmm7, (%r8,%rax,8)     # qp
        movsd   %xmm8, (%rcx,%rax,8)    # qm

        incq    %rax
        cmpq    $7, %rax
        jne     .Lvar

        addq    $56, %r9
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell

.Ldone:
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
