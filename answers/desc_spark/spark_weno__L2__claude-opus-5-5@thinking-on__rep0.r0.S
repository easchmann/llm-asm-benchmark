# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

    .text
    .globl  spark_weno
    .type   spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  %xmm0, %xmm0, %xmm14          # smalldens
    vmovsd  %xmm1, %xmm1, %xmm15          # smallpres

    leaq    112(%rsi), %r9                # &q of cell 0, var 0
    xorq    %r10, %r10                    # i = 0

.Louter:
    xorq    %r11, %r11                    # v = 0
.Linner:
    leaq    (%r9,%r11,8), %rax
    vmovsd  -112(%rax), %xmm1             # a = q_{i-2}
    vmovsd  -56(%rax), %xmm2              # b = q_{i-1}
    vmovsd  (%rax), %xmm3                 # c = q_i
    vmovsd  56(%rax), %xmm4               # d = q_{i+1}
    vmovsd  112(%rax), %xmm5              # e = q_{i+2}

    # ---- beta1 ----
    vaddsd  %xmm2, %xmm2, %xmm9           # 2b
    vsubsd  %xmm9, %xmm1, %xmm6           # a - 2b
    vaddsd  %xmm3, %xmm6, %xmm6           # a - 2b + c
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  c13_12(%rip), %xmm6, %xmm6
    vmulsd  c4(%rip), %xmm2, %xmm9        # 4b
    vsubsd  %xmm9, %xmm1, %xmm7           # a - 4b
    vmulsd  c3(%rip), %xmm3, %xmm10       # 3c
    vaddsd  %xmm10, %xmm7, %xmm7          # a - 4b + 3c
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  c1_4(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6           # beta1

    # ---- beta2 ----
    vaddsd  %xmm3, %xmm3, %xmm9           # 2c
    vsubsd  %xmm9, %xmm2, %xmm7           # b - 2c
    vaddsd  %xmm4, %xmm7, %xmm7           # b - 2c + d
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  c13_12(%rip), %xmm7, %xmm7
    vsubsd  %xmm4, %xmm2, %xmm8           # b - d
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  c1_4(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7           # beta2

    # ---- beta3 ----
    vaddsd  %xmm4, %xmm4, %xmm9           # 2d
    vsubsd  %xmm9, %xmm3, %xmm8           # c - 2d
    vaddsd  %xmm5, %xmm8, %xmm8           # c - 2d + e
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  c13_12(%rip), %xmm8, %xmm8
    vmulsd  c4(%rip), %xmm4, %xmm9        # 4d
    vsubsd  %xmm9, %xmm10, %xmm11         # 3c - 4d
    vaddsd  %xmm5, %xmm11, %xmm11         # 3c - 4d + e
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  c1_4(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm8, %xmm8          # beta3

    # ---- tau5 and r_k = 1 + tau5/(beta_k+eps) ----
    vsubsd  %xmm8, %xmm6, %xmm9
    vandpd  absmask(%rip), %xmm9, %xmm9   # tau5
    vaddsd  eps(%rip), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm9, %xmm6
    vaddsd  one(%rip), %xmm6, %xmm6       # r1
    vaddsd  eps(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm9, %xmm7
    vaddsd  one(%rip), %xmm7, %xmm7       # r2
    vaddsd  eps(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm9, %xmm8
    vaddsd  one(%rip), %xmm8, %xmm8       # r3

    # ================= plus (right face) =================
    vmulsd  g01(%rip), %xmm6, %xmm9
    vmulsd  g06(%rip), %xmm7, %xmm10
    vmulsd  g03(%rip), %xmm8, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm9, %xmm9           # w1
    vdivsd  %xmm0, %xmm10, %xmm10         # w2
    vdivsd  %xmm0, %xmm11, %xmm11         # w3

    # P1 = a/3 - 7/6 b + 11/6 c
    vmulsd  third(%rip), %xmm1, %xmm0
    vmulsd  c7_6(%rip), %xmm2, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  c11_6(%rip), %xmm3, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm9, %xmm13
    # P2 = -b/6 + 5/6 c + d/3
    vmulsd  c5_6(%rip), %xmm3, %xmm0
    vmulsd  sixth(%rip), %xmm2, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  third(%rip), %xmm4, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13
    # P3 = c/3 + 5/6 d - e/6
    vmulsd  third(%rip), %xmm3, %xmm0
    vmulsd  c5_6(%rip), %xmm4, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  sixth(%rip), %xmm5, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm11, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13
    # u+ = f*sum + (1-f)*c
    vmovsd  (%rdx,%r10,8), %xmm0
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  one(%rip), %xmm12
    vsubsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13
    vmovsd  %xmm13, (%r8,%r11,8)          # tentative u+

    # ================= minus (left face) =================
    vmulsd  g03(%rip), %xmm6, %xmm9
    vmulsd  g06(%rip), %xmm7, %xmm10
    vmulsd  g01(%rip), %xmm8, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm9, %xmm9
    vdivsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm0, %xmm11, %xmm11

    # M1 = -a/6 + 5/6 b + c/3
    vmulsd  c5_6(%rip), %xmm2, %xmm0
    vmulsd  sixth(%rip), %xmm1, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  third(%rip), %xmm3, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm9, %xmm13
    # M2 = b/3 + 5/6 c - d/6
    vmulsd  third(%rip), %xmm2, %xmm0
    vmulsd  c5_6(%rip), %xmm3, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  sixth(%rip), %xmm4, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13
    # M3 = 11/6 c - 7/6 d + e/3
    vmulsd  c11_6(%rip), %xmm3, %xmm0
    vmulsd  c7_6(%rip), %xmm4, %xmm12
    vsubsd  %xmm12, %xmm0, %xmm0
    vmulsd  third(%rip), %xmm5, %xmm12
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm0, %xmm11, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13
    # u- = f*sum + (1-f)*c
    vmovsd  (%rdx,%r10,8), %xmm0
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  one(%rip), %xmm12
    vsubsd  %xmm0, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm13, %xmm13        # u-

    # ---- monotonicity check ----
    vmovsd  (%r8,%r11,8), %xmm9           # u+
    vsubsd  %xmm3, %xmm9, %xmm10          # u+ - c
    vsubsd  %xmm13, %xmm3, %xmm11         # c - u-
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    vcmplesd %xmm11, %xmm10, %xmm10       # mask = prod <= 0
    vblendvpd %xmm10, %xmm3, %xmm9, %xmm9
    vblendvpd %xmm10, %xmm3, %xmm13, %xmm13
    vmovsd  %xmm9, (%r8,%r11,8)
    vmovsd  %xmm13, (%rcx,%r11,8)

    incq    %r11
    cmpq    $7, %r11
    jb      .Linner

    # ---- floors on density and pressure ----
    vmovsd  (%rcx), %xmm0
    vmaxsd  %xmm0, %xmm14, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  (%r8), %xmm0
    vmaxsd  %xmm0, %xmm14, %xmm0
    vmovsd  %xmm0, (%r8)
    vmovsd  32(%rcx), %xmm0
    vmaxsd  %xmm0, %xmm15, %xmm0
    vmovsd  %xmm0, 32(%rcx)
    vmovsd  32(%r8), %xmm0
    vmaxsd  %xmm0, %xmm15, %xmm0
    vmovsd  %xmm0, 32(%r8)

    addq    $56, %r9
    addq    $56, %rcx
    addq    $56, %r8
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter

.Ldone:
    vzeroupper
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .align  16
absmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .align  8
one:    .double 1.0
c3:     .double 3.0
c4:     .double 4.0
c1_4:   .double 0.25
c13_12: .double 1.0833333333333333
eps:    .double 1.0e-36
g01:    .double 0.1
g03:    .double 0.3
g06:    .double 0.6
third:  .double 0.3333333333333333
sixth:  .double 0.16666666666666666
c5_6:   .double 0.8333333333333334
c7_6:   .double 1.1666666666666667
c11_6:  .double 1.8333333333333333

    .section .note.GNU-stack,"",@progbits
