    .text
    .globl spark_weno
    .type spark_weno, @function
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
spark_weno:
    vmovapd %xmm0, %xmm14          # smalldens
    vmovapd %xmm1, %xmm15          # smallpres
    xorl    %eax, %eax             # i
    xorl    %r10d, %r10d           # byte offset j
.Lcell:
    movq    %r10, %r9              # start of cell
    movl    $7, %r11d
.Lvar:
    vmovsd  (%rsi,%r10), %xmm0     # s0
    vmovsd  56(%rsi,%r10), %xmm1   # s1
    vmovsd  112(%rsi,%r10), %xmm2  # s2
    vmovsd  168(%rsi,%r10), %xmm3  # s3
    vmovsd  224(%rsi,%r10), %xmm4  # s4

    # b1 -> xmm5
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  C1312(%rip), %xmm5, %xmm5
    vmulsd  C4(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmulsd  C3(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  C025(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    # b2 -> xmm6
    vaddsd  %xmm2, %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  C1312(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  C025(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    # b3 -> xmm7
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  C1312(%rip), %xmm7, %xmm7
    vmulsd  C3(%rip), %xmm2, %xmm8
    vmulsd  C4(%rip), %xmm3, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  C025(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7

    # tau -> xmm8
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  ABSMASK(%rip), %xmm8, %xmm8

    # ck = 1 + tau/(bk+eps)
    vaddsd  CEPS(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm8, %xmm5
    vaddsd  C1(%rip), %xmm5, %xmm5
    vaddsd  CEPS(%rip), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm8, %xmm6
    vaddsd  C1(%rip), %xmm6, %xmm6
    vaddsd  CEPS(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm8, %xmm7
    vaddsd  C1(%rip), %xmm7, %xmm7

    # right face weights
    vmulsd  C01(%rip), %xmm5, %xmm9
    vmulsd  C06(%rip), %xmm6, %xmm10
    vmulsd  C03(%rip), %xmm7, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12

    # P1 = (2s0 - 7s1 + 11s2)/6
    vmulsd  C2(%rip), %xmm0, %xmm13
    vmulsd  C7(%rip), %xmm1, %xmm8
    vsubsd  %xmm8, %xmm13, %xmm13
    vmulsd  C11(%rip), %xmm2, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13
    vdivsd  C6(%rip), %xmm13, %xmm13
    vdivsd  %xmm12, %xmm9, %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9

    # P2 = (-s1 + 5s2 + 2s3)/6
    vmulsd  C5(%rip), %xmm2, %xmm13
    vsubsd  %xmm1, %xmm13, %xmm13
    vmulsd  C2(%rip), %xmm3, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13
    vdivsd  C6(%rip), %xmm13, %xmm13
    vdivsd  %xmm12, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    # P3 = (2s2 + 5s3 - s4)/6
    vmulsd  C2(%rip), %xmm2, %xmm13
    vmulsd  C5(%rip), %xmm3, %xmm8
    vaddsd  %xmm8, %xmm13, %xmm13
    vsubsd  %xmm4, %xmm13, %xmm13
    vdivsd  C6(%rip), %xmm13, %xmm13
    vdivsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9   # r

    # left face weights
    vmulsd  C03(%rip), %xmm5, %xmm10
    vmulsd  C06(%rip), %xmm6, %xmm11
    vmulsd  C01(%rip), %xmm7, %xmm12
    vaddsd  %xmm11, %xmm10, %xmm13
    vaddsd  %xmm12, %xmm13, %xmm13

    # L1 = (-s0 + 5s1 + 2s2)/6
    vmulsd  C5(%rip), %xmm1, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmulsd  C2(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  C6(%rip), %xmm5, %xmm5
    vdivsd  %xmm13, %xmm10, %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10

    # L2 = (2s1 + 5s2 - s3)/6
    vmulsd  C2(%rip), %xmm1, %xmm5
    vmulsd  C5(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  C6(%rip), %xmm5, %xmm5
    vdivsd  %xmm13, %xmm11, %xmm11
    vmulsd  %xmm5, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    # L3 = (11s2 - 7s3 + 2s4)/6
    vmulsd  C11(%rip), %xmm2, %xmm5
    vmulsd  C7(%rip), %xmm3, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  C2(%rip), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vdivsd  C6(%rip), %xmm5, %xmm5
    vdivsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm5, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10 # l

    # flattening
    vmovsd  (%rdx,%rax,8), %xmm11  # f
    vmovsd  C1(%rip), %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12 # 1-f
    vmulsd  %xmm2, %xmm12, %xmm13  # (1-f)*s2
    vmulsd  %xmm11, %xmm9, %xmm9
    vaddsd  %xmm13, %xmm9, %xmm9
    vmulsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm13, %xmm10, %xmm10

    # monotonicity check
    vsubsd  %xmm2, %xmm9, %xmm5    # r - s2
    vsubsd  %xmm10, %xmm2, %xmm6   # s2 - l
    vmulsd  %xmm6, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vcmplesd %xmm6, %xmm5, %xmm5   # mask = prod <= 0
    vblendvpd %xmm5, %xmm2, %xmm9, %xmm9
    vblendvpd %xmm5, %xmm2, %xmm10, %xmm10

    vmovsd  %xmm9, (%r8,%r10)
    vmovsd  %xmm10, (%rcx,%r10)

    addq    $8, %r10
    decl    %r11d
    jnz     .Lvar

    # clamp density and pressure
    vmaxsd  (%rcx,%r9), %xmm14, %xmm5
    vmovsd  %xmm5, (%rcx,%r9)
    vmaxsd  (%r8,%r9), %xmm14, %xmm5
    vmovsd  %xmm5, (%r8,%r9)
    vmaxsd  32(%rcx,%r9), %xmm15, %xmm5
    vmovsd  %xmm5, 32(%rcx,%r9)
    vmaxsd  32(%r8,%r9), %xmm15, %xmm5
    vmovsd  %xmm5, 32(%r8,%r9)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcell

    vzeroupper
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
C1312:  .double 1.0833333333333333
C025:   .double 0.25
C1:     .double 1.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3
CEPS:   .double 1e-36

    .section .note.GNU-stack,"",@progbits
