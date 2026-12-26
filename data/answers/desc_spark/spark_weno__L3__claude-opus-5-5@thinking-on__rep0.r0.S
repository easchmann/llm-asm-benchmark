# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

        .section .rodata
        .align 16
.LABS:  .quad 0x7fffffffffffffff, 0
.LC1312: .double 1.0833333333333333
.LC025: .double 0.25
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LEPS:  .double 1.0e-36
.LONE:  .double 1.0
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone
        leaq    112(%rsi), %rax          # pointer to cell 0
.Lcell:
        xorq    %r11, %r11               # variable byte offset
.Lvar:
        vmovsd  -112(%rax,%r11), %xmm2   # s0
        vmovsd  -56(%rax,%r11), %xmm3    # s1
        vmovsd  (%rax,%r11), %xmm4       # s2
        vmovsd  56(%rax,%r11), %xmm5     # s3
        vmovsd  112(%rax,%r11), %xmm6    # s4

        # b1 -> xmm7
        vaddsd  %xmm3, %xmm3, %xmm7
        vsubsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC1312(%rip), %xmm7, %xmm7
        vmulsd  .LC4(%rip), %xmm3, %xmm8
        vsubsd  %xmm8, %xmm2, %xmm8
        vmulsd  .LC3(%rip), %xmm4, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LC025(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7

        # b2 -> xmm8
        vaddsd  %xmm4, %xmm4, %xmm8
        vsubsd  %xmm8, %xmm3, %xmm8
        vaddsd  %xmm5, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LC1312(%rip), %xmm8, %xmm8
        vsubsd  %xmm5, %xmm3, %xmm10
        vmulsd  %xmm10, %xmm10, %xmm10
        vmulsd  .LC025(%rip), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8

        # b3 -> xmm9
        vaddsd  %xmm5, %xmm5, %xmm9
        vsubsd  %xmm9, %xmm4, %xmm9
        vaddsd  %xmm6, %xmm9, %xmm9
        vmulsd  %xmm9, %xmm9, %xmm9
        vmulsd  .LC1312(%rip), %xmm9, %xmm9
        vmulsd  .LC3(%rip), %xmm4, %xmm10
        vmulsd  .LC4(%rip), %xmm5, %xmm11
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm10, %xmm10, %xmm10
        vmulsd  .LC025(%rip), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9

        # tau -> xmm10
        vsubsd  %xmm9, %xmm7, %xmm10
        vandpd  .LABS(%rip), %xmm10, %xmm10

        # c1, c2, c3 -> xmm7, xmm8, xmm9
        vaddsd  .LEPS(%rip), %xmm7, %xmm7
        vdivsd  %xmm7, %xmm10, %xmm7
        vaddsd  .LONE(%rip), %xmm7, %xmm7
        vaddsd  .LEPS(%rip), %xmm8, %xmm8
        vdivsd  %xmm8, %xmm10, %xmm8
        vaddsd  .LONE(%rip), %xmm8, %xmm8
        vaddsd  .LEPS(%rip), %xmm9, %xmm9
        vdivsd  %xmm9, %xmm10, %xmm9
        vaddsd  .LONE(%rip), %xmm9, %xmm9

        # right candidates
        vaddsd  %xmm2, %xmm2, %xmm11
        vmulsd  .LC7(%rip), %xmm3, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC11(%rip), %xmm4, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vdivsd  .LC6(%rip), %xmm11, %xmm11      # r1

        vmulsd  .LC5(%rip), %xmm4, %xmm12
        vsubsd  %xmm3, %xmm12, %xmm12
        vaddsd  %xmm5, %xmm5, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  .LC6(%rip), %xmm12, %xmm12      # r2

        vaddsd  %xmm4, %xmm4, %xmm13
        vmulsd  .LC5(%rip), %xmm5, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm6, %xmm13, %xmm13
        vdivsd  .LC6(%rip), %xmm13, %xmm13      # r3

        vmulsd  .LC01(%rip), %xmm7, %xmm10      # w1
        vmulsd  .LC06(%rip), %xmm8, %xmm14      # w2
        vaddsd  %xmm14, %xmm10, %xmm15
        vmulsd  %xmm10, %xmm11, %xmm11
        vmulsd  %xmm14, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  .LC03(%rip), %xmm9, %xmm14      # w3
        vaddsd  %xmm14, %xmm15, %xmm15
        vmulsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11
        vdivsd  %xmm15, %xmm11, %xmm11          # right

        # left candidates
        vmulsd  .LC5(%rip), %xmm3, %xmm12
        vsubsd  %xmm2, %xmm12, %xmm12
        vaddsd  %xmm4, %xmm4, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vdivsd  .LC6(%rip), %xmm12, %xmm12      # l1

        vaddsd  %xmm3, %xmm3, %xmm13
        vmulsd  .LC5(%rip), %xmm4, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vsubsd  %xmm5, %xmm13, %xmm13
        vdivsd  .LC6(%rip), %xmm13, %xmm13      # l2

        vmulsd  .LC11(%rip), %xmm4, %xmm14
        vmulsd  .LC7(%rip), %xmm5, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vaddsd  %xmm6, %xmm6, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  .LC6(%rip), %xmm14, %xmm14      # l3

        vmulsd  .LC03(%rip), %xmm7, %xmm2       # w1
        vmulsd  .LC06(%rip), %xmm8, %xmm3       # w2
        vmulsd  .LC01(%rip), %xmm9, %xmm5       # w3
        vaddsd  %xmm3, %xmm2, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmulsd  %xmm2, %xmm12, %xmm12
        vmulsd  %xmm3, %xmm13, %xmm13
        vmulsd  %xmm5, %xmm14, %xmm14
        vaddsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm14, %xmm12, %xmm12
        vdivsd  %xmm6, %xmm12, %xmm12           # left

        # flattening
        vmovsd  (%rdx), %xmm2                   # f
        vmovsd  .LONE(%rip), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3             # 1-f
        vmulsd  %xmm4, %xmm3, %xmm3             # (1-f)*s2
        vmulsd  %xmm2, %xmm11, %xmm11
        vaddsd  %xmm3, %xmm11, %xmm11
        vmulsd  %xmm2, %xmm12, %xmm12
        vaddsd  %xmm3, %xmm12, %xmm12

        # monotonicity check
        vsubsd  %xmm4, %xmm11, %xmm5            # right - s2
        vsubsd  %xmm12, %xmm4, %xmm6            # s2 - left
        vmulsd  %xmm6, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vucomisd %xmm6, %xmm5
        ja      .Lok
        vmovapd %xmm4, %xmm11
        vmovapd %xmm4, %xmm12
.Lok:
        vmovsd  %xmm12, (%rcx,%r11)
        vmovsd  %xmm11, (%r8,%r11)

        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lvar

        # floors on density and pressure
        vmovsd  (%rcx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        vmovsd  (%r8), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8)
        vmovsd  32(%rcx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%rcx)
        vmovsd  32(%r8), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r8)

        addq    $56, %rax
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell
.Ldone:
        vzeroupper
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
