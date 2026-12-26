    .text
    .globl spark_weno
    .type spark_weno, @function

# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    # keep smalldens in xmm14, smallpres in xmm15
    vmovsd  %xmm0, %xmm0, %xmm14
    vmovsd  %xmm1, %xmm1, %xmm15

    xorq    %r9, %r9                # i = 0
    # r10 = base pointer of cell i-2 element 0 == q + 0  (since Q(i-2,v) = q[7*i + v])
    movq    %rsi, %r10

.Lcell:
    vmovsd  (%rdx,%r9,8), %xmm13    # f = flat[i]
    vmovsd  .LC_one(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12  # 1 - f

    xorl    %eax, %eax              # v = 0
.Lvar:
    # load stencil
    vmovsd  (%r10,%rax,8), %xmm0            # s0 = q[7*i + v]
    vmovsd  56(%r10,%rax,8), %xmm1           # s1
    vmovsd  112(%r10,%rax,8), %xmm2          # s2
    vmovsd  168(%r10,%rax,8), %xmm3          # s3
    vmovsd  224(%r10,%rax,8), %xmm4          # s4

    # ---- b1 ----
    # t = s0 - 2*s1 + s2
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5              # t
    # u = s0 - 4*s1 + 3*s2
    vmovsd  .LC_four(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6              # u
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm8              # b1

    # ---- b2 ----
    # t = s1 - 2*s2 + s3
    vaddsd  %xmm2, %xmm2, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    # u = s1 - s3
    vsubsd  %xmm3, %xmm1, %xmm6
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm9              # b2

    # ---- b3 ----
    # t = s2 - 2*s3 + s4
    vaddsd  %xmm3, %xmm3, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    # u = 3*s2 - 4*s3 + s4
    vmovsd  .LC_three(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .LC_four(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm10             # b3

    # tau = |b1 - b3|
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  .LC_absmask(%rip), %xmm11, %xmm11   # tau

    vmovsd  .LC_eps(%rip), %xmm7
    vmovsd  .LC_one(%rip), %xmm6

    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8               # b1' = 1 + tau/(b1+eps)

    vaddsd  %xmm7, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9               # b2'

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10             # b3'

    # polynomial reconstructions
    # p_up1 = 2/6*s0 - 7/6*s1 + 11/6*s2
    vmovsd  .LC_2_6(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .LC_m7_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5               # P1 (up)
    vmovsd  %xmm5, -8(%rsp)

    # p_up2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    vmovsd  .LC_m1_6(%rip), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  .LC_5_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_2_6(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5               # P2 (up)
    vmovsd  %xmm5, -16(%rsp)

    # p_up3 = 2/6*s2 + 5/6*s3 - 1/6*s4
    vmovsd  .LC_2_6(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .LC_5_6(%rip), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .LC_m1_6(%rip), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5               # P3 (up)
    vmovsd  %xmm5, -24(%rsp)

    # --------- up ---------
    vmovsd  .LC_0_1(%rip), %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5               # a1 = 0.1*b1
    vmovsd  .LC_0_6(%rip), %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6               # a2 = 0.6*b2
    vmovsd  .LC_0_3(%rip), %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7              # a3 = 0.3*b3
    vaddsd  %xmm6, %xmm5, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    vmovsd  .LC_one(%rip), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm0               # inv

    vmulsd  %xmm0, %xmm5, %xmm5
    vmulsd  -8(%rsp), %xmm5, %xmm5
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  -16(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm7, %xmm7
    vmulsd  -24(%rsp), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5               # up raw

    vmulsd  %xmm13, %xmm5, %xmm5
    vmulsd  %xmm12, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5               # up  (xmm5)

    # reload s0,s1,s3,s4 (s0 clobbered -> reload all needed)
    vmovsd  (%r10,%rax,8), %xmm0
    vmovsd  56(%r10,%rax,8), %xmm1
    vmovsd  168(%r10,%rax,8), %xmm3
    vmovsd  224(%r10,%rax,8), %xmm4

    # polynomials for um
    # q1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    vmovsd  .LC_m1_6(%rip), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_2_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, -8(%rsp)

    # q2 = 2/6*s1 + 5/6*s2 - 1/6*s3
    vmovsd  .LC_2_6(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vmovsd  .LC_5_6(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_m1_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, -16(%rsp)

    # q3 = 11/6*s2 - 7/6*s3 + 2/6*s4
    vmovsd  .LC_11_6(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .LC_m7_6(%rip), %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .LC_2_6(%rip), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, -24(%rsp)

    # --------- um ---------
    vmovsd  .LC_0_3(%rip), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0               # a1 = 0.3*b1
    vmovsd  .LC_0_6(%rip), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1               # a2 = 0.6*b2
    vmovsd  .LC_0_1(%rip), %xmm3
    vmulsd  %xmm10, %xmm3, %xmm3              # a3 = 0.1*b3
    vaddsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  .LC_one(%rip), %xmm6
    vdivsd  %xmm4, %xmm6, %xmm4               # inv

    vmulsd  %xmm4, %xmm0, %xmm0
    vmulsd  -8(%rsp), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm1, %xmm1
    vmulsd  -16(%rsp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm3, %xmm3
    vmulsd  -24(%rsp), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0               # um raw

    vmulsd  %xmm13, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0               # um (xmm0)

    # monotonicity check: (up - s2)*(s2 - um) <= 0 -> both = s2
    vsubsd  %xmm2, %xmm5, %xmm6
    vsubsd  %xmm0, %xmm2, %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmpnltsd %xmm6, %xmm7, %xmm7             # mask = (0 >= prod) ? all1 : 0
    # up = mask ? s2 : up ; um = mask ? s2 : um
    vblendvpd %xmm7, %xmm2, %xmm5, %xmm5
    vblendvpd %xmm7, %xmm2, %xmm0, %xmm0

    vmovsd  %xmm5, (%r8,%rax,8)               # qp[7*i+v]
    vmovsd  %xmm0, (%rcx,%rax,8)              # qm[7*i+v]

    incq    %rax
    cmpq    $7, %rax
    jne     .Lvar

    # clamps
    vmovsd  (%r8), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    vmovsd  32(%r8), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r8)
    vmovsd  (%rcx), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  32(%rcx), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rcx)

    addq    $56, %r10
    addq    $56, %r8
    addq    $56, %rcx
    incq    %r9
    cmpq    %rdi, %r9
    jne     .Lcell

.Ldone:
    vzeroupper
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:      .double 1.0
.LC_three:    .double 3.0
.LC_four:     .double 4.0
.LC_quarter:  .double 0.25
.LC_13_12:    .double 1.0833333333333333
.LC_eps:      .double 1e-36
.LC_2_6:      .double 0.33333333333333331
.LC_m1_6:     .double -0.16666666666666666
.LC_5_6:      .double 0.83333333333333337
.LC_11_6:     .double 1.8333333333333333
.LC_m7_6:     .double -1.1666666666666667
.LC_0_1:      .double 0.1
.LC_0_3:      .double 0.3
.LC_0_6:      .double 0.6
