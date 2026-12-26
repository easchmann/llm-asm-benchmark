        .text
        .globl  spark_weno
        .type   spark_weno, @function
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone
        vmovapd %xmm0, %xmm14           # smalldens
        vmovapd %xmm1, %xmm15           # smallpres
        xorq    %r9, %r9                # i = 0
.Lcell:
        xorq    %r10, %r10              # v = 0
.Lvar:
        vmovsd  (%rsi,%r10,8), %xmm0    # s0
        vmovsd  56(%rsi,%r10,8), %xmm1  # s1
        vmovsd  112(%rsi,%r10,8), %xmm2 # s2
        vmovsd  168(%rsi,%r10,8), %xmm3 # s3
        vmovsd  224(%rsi,%r10,8), %xmm4 # s4

        # ---- b1 ----
        vaddsd  %xmm1, %xmm1, %xmm5     # 2 s1
        vsubsd  %xmm5, %xmm0, %xmm6     # s0 - 2 s1
        vaddsd  %xmm2, %xmm6, %xmm6     # + s2
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc13_12(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm5, %xmm7     # 4 s1
        vsubsd  %xmm7, %xmm0, %xmm7     # s0 - 4 s1
        vmulsd  .Lc3(%rip), %xmm2, %xmm8   # 3 s2
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lc025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm5     # b1

        # ---- b2 ----
        vaddsd  %xmm2, %xmm2, %xmm6     # 2 s2
        vsubsd  %xmm6, %xmm1, %xmm6     # s1 - 2 s2
        vaddsd  %xmm3, %xmm6, %xmm6     # + s3
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Lc13_12(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7     # s1 - s3
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Lc025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6     # b2

        # ---- b3 ----
        vaddsd  %xmm3, %xmm3, %xmm7     # 2 s3
        vsubsd  %xmm7, %xmm2, %xmm9     # s2 - 2 s3
        vaddsd  %xmm4, %xmm9, %xmm9     # + s4
        vmulsd  %xmm9, %xmm9, %xmm9
        vmulsd  .Lc13_12(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm7, %xmm7     # 4 s3
        vsubsd  %xmm7, %xmm8, %xmm10    # 3 s2 - 4 s3
        vaddsd  %xmm4, %xmm10, %xmm10   # + s4
        vmulsd  %xmm10, %xmm10, %xmm10
        vmulsd  .Lc025(%rip), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm7    # b3

        # ---- tau, ck ----
        vsubsd  %xmm7, %xmm5, %xmm9
        vandpd  .Labsmask(%rip), %xmm9, %xmm9   # tau
        vaddsd  .Leps(%rip), %xmm5, %xmm5
        vdivsd  %xmm5, %xmm9, %xmm5
        vaddsd  .Lone(%rip), %xmm5, %xmm5       # c1
        vaddsd  .Leps(%rip), %xmm6, %xmm6
        vdivsd  %xmm6, %xmm9, %xmm6
        vaddsd  .Lone(%rip), %xmm6, %xmm6       # c2
        vaddsd  .Leps(%rip), %xmm7, %xmm7
        vdivsd  %xmm7, %xmm9, %xmm7
        vaddsd  .Lone(%rip), %xmm7, %xmm7       # c3

        # ---- right face weights ----
        vmulsd  .Lc01(%rip), %xmm5, %xmm8
        vmulsd  .Lc06(%rip), %xmm6, %xmm9
        vmulsd  .Lc03(%rip), %xmm7, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm8    # w1
        vdivsd  %xmm11, %xmm9, %xmm9    # w2
        vdivsd  %xmm11, %xmm10, %xmm10  # w3

        # p1 = 2 s0 - 7 s1 + 11 s2
        vaddsd  %xmm0, %xmm0, %xmm11
        vmulsd  .Lc7(%rip), %xmm1, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .Lc11(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11
        # p2 = -s1 + 5 s2 + 2 s3
        vmulsd  .Lc5(%rip), %xmm2, %xmm12
        vsubsd  %xmm1, %xmm12, %xmm12
        vaddsd  %xmm3, %xmm3, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vmulsd  %xmm9, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        # p3 = 2 s2 + 5 s3 - s4
        vmulsd  .Lc5(%rip), %xmm3, %xmm12
        vaddsd  %xmm2, %xmm2, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vsubsd  %xmm4, %xmm12, %xmm12
        vmulsd  %xmm10, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  .Lc1_6(%rip), %xmm11, %xmm11    # r

        # ---- left face weights ----
        vmulsd  .Lc03(%rip), %xmm5, %xmm8
        vmulsd  .Lc06(%rip), %xmm6, %xmm9
        vmulsd  .Lc01(%rip), %xmm7, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12
        vdivsd  %xmm12, %xmm8, %xmm8
        vdivsd  %xmm12, %xmm9, %xmm9
        vdivsd  %xmm12, %xmm10, %xmm10

        # q1 = -s0 + 5 s1 + 2 s2
        vmulsd  .Lc5(%rip), %xmm1, %xmm13
        vsubsd  %xmm0, %xmm13, %xmm13
        vaddsd  %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm13, %xmm13
        vmulsd  %xmm8, %xmm13, %xmm13
        # q2 = 2 s1 + 5 s2 - s3
        vaddsd  %xmm1, %xmm1, %xmm5
        vmulsd  .Lc5(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm9, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm13, %xmm13
        # q3 = 11 s2 - 7 s3 + 2 s4
        vmulsd  .Lc11(%rip), %xmm2, %xmm5
        vmulsd  .Lc7(%rip), %xmm3, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm13, %xmm13
        vmulsd  .Lc1_6(%rip), %xmm13, %xmm13    # l

        # ---- flattening ----
        vmovsd  (%rdx,%r9,8), %xmm5     # f
        vmovsd  .Lone(%rip), %xmm6
        vsubsd  %xmm5, %xmm6, %xmm6     # 1 - f
        vmulsd  %xmm2, %xmm6, %xmm7     # (1-f) s2
        vmulsd  %xmm5, %xmm11, %xmm11
        vaddsd  %xmm7, %xmm11, %xmm11   # r
        vmulsd  %xmm5, %xmm13, %xmm13
        vaddsd  %xmm7, %xmm13, %xmm13   # l

        # ---- monotonicity check ----
        vsubsd  %xmm2, %xmm11, %xmm8    # r - s2
        vsubsd  %xmm13, %xmm2, %xmm9    # s2 - l
        vmulsd  %xmm9, %xmm8, %xmm8
        vxorpd  %xmm10, %xmm10, %xmm10
        vcmplesd %xmm10, %xmm8, %xmm9   # mask = (prod <= 0)
        vblendvpd %xmm9, %xmm2, %xmm11, %xmm11
        vblendvpd %xmm9, %xmm2, %xmm13, %xmm13

        vmovsd  %xmm11, (%r8,%r10,8)    # qp
        vmovsd  %xmm13, (%rcx,%r10,8)   # qm

        incq    %r10
        cmpq    $7, %r10
        jl      .Lvar

        # ---- floors ----
        vmovsd  (%rcx), %xmm0
        vmaxsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        vmovsd  32(%rcx), %xmm0
        vmaxsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rcx)
        vmovsd  (%r8), %xmm0
        vmaxsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        vmovsd  32(%r8), %xmm0
        vmaxsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r8)

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Lcell

        vzeroupper
.Ldone:
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lc13_12:
        .double 1.0833333333333333
.Lc025:
        .double 0.25
.Lc3:
        .double 3.0
.Lc5:
        .double 5.0
.Lc7:
        .double 7.0
.Lc11:
        .double 11.0
.Lone:
        .double 1.0
.Leps:
        .double 1.0e-36
.Lc01:
        .double 0.1
.Lc03:
        .double 0.3
.Lc06:
        .double 0.6
.Lc1_6:
        .double 0.16666666666666666

        .section .note.GNU-stack,"",@progbits
