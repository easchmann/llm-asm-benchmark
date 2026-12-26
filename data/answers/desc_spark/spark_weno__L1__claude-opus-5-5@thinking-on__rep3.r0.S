        .text
        .globl  spark_weno
        .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
        movsd   %xmm0, -8(%rsp)          # smalldens (red zone, leaf function)
        movsd   %xmm1, -16(%rsp)         # smallpres
        leaq    112(%rsi), %r9           # pointer to cell 0 in q
        xorq    %r10, %r10               # i = 0
.Lcell:
        movsd   (%rdx,%r10,8), %xmm15    # f
        movsd   .LONE(%rip), %xmm14
        subsd   %xmm15, %xmm14           # 1 - f
        xorq    %r11, %r11               # v offset (bytes)
.Lvar:
        movsd   -112(%r9,%r11), %xmm2    # s0
        movsd   -56(%r9,%r11), %xmm3     # s1
        movsd   (%r9,%r11), %xmm4        # s2
        movsd   56(%r9,%r11), %xmm5      # s3
        movsd   112(%r9,%r11), %xmm6     # s4

        # ---- b1 ----
        movapd  %xmm3, %xmm7
        addsd   %xmm3, %xmm7             # 2*s1
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8             # s0 - 2s1 + s2
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        movapd  %xmm3, %xmm9
        mulsd   .LC4(%rip), %xmm9        # 4*s1
        movapd  %xmm2, %xmm10
        subsd   %xmm9, %xmm10
        movapd  %xmm4, %xmm9
        mulsd   .LC3(%rip), %xmm9        # 3*s2
        addsd   %xmm9, %xmm10            # s0 - 4s1 + 3s2
        mulsd   %xmm10, %xmm10
        mulsd   .LC025(%rip), %xmm10
        addsd   %xmm10, %xmm8            # b1

        # ---- b2 ----
        movapd  %xmm4, %xmm7
        addsd   %xmm4, %xmm7             # 2*s2
        movapd  %xmm3, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm5, %xmm9             # s1 - 2s2 + s3
        mulsd   %xmm9, %xmm9
        mulsd   .LC1312(%rip), %xmm9
        movapd  %xmm3, %xmm10
        subsd   %xmm5, %xmm10            # s1 - s3
        mulsd   %xmm10, %xmm10
        mulsd   .LC025(%rip), %xmm10
        addsd   %xmm10, %xmm9            # b2

        # ---- b3 ----
        movapd  %xmm5, %xmm7
        addsd   %xmm5, %xmm7             # 2*s3
        movapd  %xmm4, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm6, %xmm10            # s2 - 2s3 + s4
        mulsd   %xmm10, %xmm10
        mulsd   .LC1312(%rip), %xmm10
        movapd  %xmm4, %xmm11
        mulsd   .LC3(%rip), %xmm11       # 3*s2
        movapd  %xmm5, %xmm12
        mulsd   .LC4(%rip), %xmm12       # 4*s3
        subsd   %xmm12, %xmm11
        addsd   %xmm6, %xmm11            # 3s2 - 4s3 + s4
        mulsd   %xmm11, %xmm11
        mulsd   .LC025(%rip), %xmm11
        addsd   %xmm11, %xmm10           # b3

        # ---- tau ----
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .LABS(%rip), %xmm11      # tau

        # ---- ck ----
        addsd   .LEPS(%rip), %xmm8
        movapd  %xmm11, %xmm12
        divsd   %xmm8, %xmm12
        addsd   .LONE(%rip), %xmm12      # c1
        addsd   .LEPS(%rip), %xmm9
        movapd  %xmm11, %xmm13
        divsd   %xmm9, %xmm13
        addsd   .LONE(%rip), %xmm13      # c2
        addsd   .LEPS(%rip), %xmm10
        divsd   %xmm10, %xmm11
        addsd   .LONE(%rip), %xmm11      # c3

        # ---- right face ----
        movsd   .LD01(%rip), %xmm7
        mulsd   %xmm12, %xmm7            # a1
        movsd   .LD06(%rip), %xmm8
        mulsd   %xmm13, %xmm8            # a2
        movsd   .LD03(%rip), %xmm9
        mulsd   %xmm11, %xmm9            # a3
        movapd  %xmm7, %xmm10
        addsd   %xmm8, %xmm10
        addsd   %xmm9, %xmm10
        divsd   %xmm10, %xmm7            # w1
        divsd   %xmm10, %xmm8            # w2
        divsd   %xmm10, %xmm9            # w3
        # p1 = (2s0 - 7s1 + 11s2)/6
        movapd  %xmm2, %xmm0
        addsd   %xmm2, %xmm0
        movapd  %xmm3, %xmm1
        mulsd   .LC7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm4, %xmm1
        mulsd   .LC11(%rip), %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm7
        # p2 = (-s1 + 5s2 + 2s3)/6
        movapd  %xmm4, %xmm0
        mulsd   .LC5(%rip), %xmm0
        subsd   %xmm3, %xmm0
        movapd  %xmm5, %xmm1
        addsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm8
        addsd   %xmm8, %xmm7
        # p3 = (2s2 + 5s3 - s4)/6
        movapd  %xmm4, %xmm0
        addsd   %xmm4, %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .LC5(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm6, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm9
        addsd   %xmm9, %xmm7             # r

        # ---- left face ----
        mulsd   .LD03(%rip), %xmm12      # a1
        mulsd   .LD06(%rip), %xmm13      # a2
        mulsd   .LD01(%rip), %xmm11      # a3
        movapd  %xmm12, %xmm10
        addsd   %xmm13, %xmm10
        addsd   %xmm11, %xmm10
        divsd   %xmm10, %xmm12           # w1
        divsd   %xmm10, %xmm13           # w2
        divsd   %xmm10, %xmm11           # w3
        # p1 = (-s0 + 5s1 + 2s2)/6
        movapd  %xmm3, %xmm0
        mulsd   .LC5(%rip), %xmm0
        subsd   %xmm2, %xmm0
        movapd  %xmm4, %xmm1
        addsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm12
        # p2 = (2s1 + 5s2 - s3)/6
        movapd  %xmm3, %xmm0
        addsd   %xmm3, %xmm0
        movapd  %xmm4, %xmm1
        mulsd   .LC5(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm5, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm13
        addsd   %xmm13, %xmm12
        # p3 = (11s2 - 7s3 + 2s4)/6
        movapd  %xmm4, %xmm0
        mulsd   .LC11(%rip), %xmm0
        movapd  %xmm5, %xmm1
        mulsd   .LC7(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movapd  %xmm6, %xmm1
        addsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm0
        divsd   .LC6(%rip), %xmm0
        mulsd   %xmm0, %xmm11
        addsd   %xmm11, %xmm12           # l

        # ---- flattening ----
        mulsd   %xmm15, %xmm7
        movapd  %xmm14, %xmm0
        mulsd   %xmm4, %xmm0             # (1-f)*s2
        addsd   %xmm0, %xmm7
        mulsd   %xmm15, %xmm12
        addsd   %xmm0, %xmm12

        # ---- monotonicity check ----
        movapd  %xmm7, %xmm0
        subsd   %xmm4, %xmm0             # r - s2
        movapd  %xmm4, %xmm1
        subsd   %xmm12, %xmm1            # s2 - l
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm0, %xmm1             # compare 0 with prod
        jb      .Lkeep                   # 0 < prod (or NaN): keep
        movapd  %xmm4, %xmm7
        movapd  %xmm4, %xmm12
.Lkeep:
        movsd   %xmm7, (%r8,%r11)        # qp
        movsd   %xmm12, (%rcx,%r11)      # qm

        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lvar

        # ---- clamp density and pressure ----
        movsd   -8(%rsp), %xmm0
        maxsd   (%r8), %xmm0
        movsd   %xmm0, (%r8)
        movsd   -8(%rsp), %xmm0
        maxsd   (%rcx), %xmm0
        movsd   %xmm0, (%rcx)
        movsd   -16(%rsp), %xmm0
        maxsd   32(%r8), %xmm0
        movsd   %xmm0, 32(%r8)
        movsd   -16(%rsp), %xmm0
        maxsd   32(%rcx), %xmm0
        movsd   %xmm0, 32(%rcx)

        addq    $56, %r9
        addq    $56, %r8
        addq    $56, %rcx
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lcell
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LABS:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .align  8
.LONE:  .double 1.0
.LC1312: .double 1.0833333333333333    # 13/12
.LC025: .double 0.25
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LEPS:  .double 1.0e-36
.LD01:  .double 0.1
.LD03:  .double 0.3
.LD06:  .double 0.6

        .section .note.GNU-stack,"",@progbits
