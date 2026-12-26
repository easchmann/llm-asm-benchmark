    .text
    .globl  spark_weno
    .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
spark_weno:
    vmovapd %xmm0, %xmm14              # smalldens
    vmovapd %xmm1, %xmm15              # smallpres
    imulq   $56, %rdi, %r9             # end byte offset = 7*8*n
    xorq    %r10, %r10                 # byte offset of element j
    movq    %rdx, %r11                 # flat pointer
    movl    $7, %eax                   # variable counter

.Lloop:
    vmovsd  0(%rsi,%r10), %xmm2        # a = q_{i-2}
    vmovsd  56(%rsi,%r10), %xmm3       # b = q_{i-1}
    vmovsd  112(%rsi,%r10), %xmm4      # c = q_i
    vmovsd  168(%rsi,%r10), %xmm5      # d = q_{i+1}
    vmovsd  224(%rsi,%r10), %xmm6      # e = q_{i+2}

    # beta1 -> xmm7
    vaddsd  %xmm3, %xmm3, %xmm10
    vsubsd  %xmm10, %xmm2, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  C1312(%rip), %xmm10, %xmm7
    vmulsd  C4(%rip), %xmm3, %xmm11
    vsubsd  %xmm11, %xmm2, %xmm11
    vmulsd  C3(%rip), %xmm4, %xmm12    # 3c (kept)
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm7, %xmm7

    # beta2 -> xmm8
    vaddsd  %xmm4, %xmm4, %xmm10
    vsubsd  %xmm10, %xmm3, %xmm10
    vaddsd  %xmm5, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  C1312(%rip), %xmm10, %xmm8
    vsubsd  %xmm5, %xmm3, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm8, %xmm8

    # beta3 -> xmm9
    vaddsd  %xmm5, %xmm5, %xmm10
    vsubsd  %xmm10, %xmm4, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  C1312(%rip), %xmm10, %xmm9
    vmulsd  C4(%rip), %xmm5, %xmm11
    vsubsd  %xmm11, %xmm12, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9

    # tau5 = |beta1 - beta3|
    vsubsd  %xmm9, %xmm7, %xmm10
    vandpd  ABSMASK(%rip), %xmm10, %xmm10

    # r_k = 1 + tau/(beta_k+eps)
    vaddsd  CEPS(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm10, %xmm7
    vaddsd  CONE(%rip), %xmm7, %xmm7
    vaddsd  CEPS(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm10, %xmm8
    vaddsd  CONE(%rip), %xmm8, %xmm8
    vaddsd  CEPS(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm10, %xmm9
    vaddsd  CONE(%rip), %xmm9, %xmm9

    # ---- plus (right face) ----
    vmulsd  C01(%rip), %xmm7, %xmm0    # w1
    vmulsd  C06(%rip), %xmm8, %xmm1    # w2
    vaddsd  %xmm1, %xmm0, %xmm10
    vmulsd  C03(%rip), %xmm9, %xmm11   # w3
    vaddsd  %xmm11, %xmm10, %xmm10     # sum
    # P3 = c/3 + 5d/6 - e/6
    vmulsd  C13(%rip), %xmm4, %xmm12
    vmulsd  C56(%rip), %xmm5, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  C16(%rip), %xmm6, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11
    # P2 = -b/6 + 5c/6 + d/3
    vmulsd  C56(%rip), %xmm4, %xmm12
    vmulsd  C16(%rip), %xmm3, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  C13(%rip), %xmm5, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm11, %xmm11
    # P1 = a/3 - 7b/6 + 11c/6
    vmulsd  C13(%rip), %xmm2, %xmm12
    vmulsd  C76(%rip), %xmm3, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  C116(%rip), %xmm4, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    vdivsd  %xmm10, %xmm11, %xmm11     # weno+

    # ---- minus (left face) ----
    vmulsd  C03(%rip), %xmm7, %xmm0    # w1
    vmulsd  C06(%rip), %xmm8, %xmm1    # w2
    vaddsd  %xmm1, %xmm0, %xmm10
    vmulsd  C01(%rip), %xmm9, %xmm7    # w3
    vaddsd  %xmm7, %xmm10, %xmm10
    # M1 = -a/6 + 5b/6 + c/3
    vmulsd  C56(%rip), %xmm3, %xmm12
    vmulsd  C16(%rip), %xmm2, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  C13(%rip), %xmm4, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm0, %xmm0
    # M2 = b/3 + 5c/6 - d/6
    vmulsd  C13(%rip), %xmm3, %xmm12
    vmulsd  C56(%rip), %xmm4, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  C16(%rip), %xmm5, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # M3 = 11c/6 - 7d/6 + e/3
    vmulsd  C116(%rip), %xmm4, %xmm12
    vmulsd  C76(%rip), %xmm5, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vmulsd  C13(%rip), %xmm6, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    vdivsd  %xmm10, %xmm0, %xmm0       # weno-

    # flattening
    vmovsd  (%r11), %xmm8              # f
    vmovsd  CONE(%rip), %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9        # 1-f
    vmulsd  %xmm4, %xmm9, %xmm9        # (1-f)*c
    vmulsd  %xmm8, %xmm11, %xmm11
    vaddsd  %xmm9, %xmm11, %xmm11      # u+
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0        # u-

    # monotonicity check
    vsubsd  %xmm4, %xmm11, %xmm10      # u+ - c
    vsubsd  %xmm0, %xmm4, %xmm12       # c - u-
    vmulsd  %xmm12, %xmm10, %xmm10
    vxorpd  %xmm13, %xmm13, %xmm13
    vucomisd %xmm13, %xmm10
    ja      .Lstore
    vmovapd %xmm4, %xmm11
    vmovapd %xmm4, %xmm0
.Lstore:
    vmovsd  %xmm11, (%r8,%r10)
    vmovsd  %xmm0, (%rcx,%r10)

    addq    $8, %r10
    decl    %eax
    jnz     .Lnext
    addq    $8, %r11
    movl    $7, %eax
.Lnext:
    cmpq    %r9, %r10
    jb      .Lloop

    # clamp density and pressure
    xorq    %r10, %r10
.Lclamp:
    vmaxsd  (%rcx,%r10), %xmm14, %xmm2
    vmovsd  %xmm2, (%rcx,%r10)
    vmaxsd  32(%rcx,%r10), %xmm15, %xmm3
    vmovsd  %xmm3, 32(%rcx,%r10)
    vmaxsd  (%r8,%r10), %xmm14, %xmm4
    vmovsd  %xmm4, (%r8,%r10)
    vmaxsd  32(%r8,%r10), %xmm15, %xmm5
    vmovsd  %xmm5, 32(%r8,%r10)
    addq    $56, %r10
    cmpq    %r9, %r10
    jb      .Lclamp

    vzeroupper
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
ABSMASK: .quad 0x7fffffffffffffff, 0
C1312:  .double 1.0833333333333333
C025:   .double 0.25
C3:     .double 3.0
C4:     .double 4.0
CEPS:   .double 1.0e-36
CONE:   .double 1.0
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6
C13:    .double 0.33333333333333331
C16:    .double 0.16666666666666666
C56:    .double 0.83333333333333337
C76:    .double 1.1666666666666667
C116:   .double 1.8333333333333333

    .section .note.GNU-stack,"",@progbits
