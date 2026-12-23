    .text
    .globl spark_weno
    .type spark_weno, @function

# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
#   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
#   rcx = qm, r8 = qp
#
# Loop registers:
#   rbx = &Q(i-2,0), r9 = i, r10 = v, r12 = n,
#   r13 = &qp[7*i], r14 = &qm[7*i]
#   xmm13 = f, xmm12 = 1-f, xmm14 = smalldens, xmm15 = smallpres

spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vmovapd %xmm0, %xmm14               # smalldens
    vmovapd %xmm1, %xmm15               # smallpres

    movq    %rsi, %rbx                  # q  -> &Q(-2,0)
    movq    %rdi, %r12                  # n
    xorl    %r9d, %r9d                  # i = 0
    movq    %r8,  %r13                  # qp
    movq    %rcx, %r14                  # qm

.Lcell:
    vmovsd  (%rdx,%r9,8), %xmm13        # f = flat[i]
    vmovsd  .LC_one(%rip), %xmm12
    vsubsd  %xmm13, %xmm12, %xmm12      # 1 - f

    xorl    %r10d, %r10d                # v = 0

.Lvar:
    leaq    (%rbx,%r10,8), %r11

    vmovsd  0(%r11),   %xmm0            # s0 = Q(i-2,v)
    vmovsd  56(%r11),  %xmm1            # s1 = Q(i-1,v)
    vmovsd  112(%r11), %xmm2            # s2 = Q(i  ,v)
    vmovsd  168(%r11), %xmm3            # s3 = Q(i+1,v)
    vmovsd  224(%r11), %xmm4            # s4 = Q(i+2,v)

    # ------------------------- b1 -------------------------
    vaddsd  %xmm1, %xmm1, %xmm5             # 2*s1
    vsubsd  %xmm5, %xmm0, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6             # t = s0 - 2*s1 + s2
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm5, %xmm7             # 4*s1
    vsubsd  %xmm7, %xmm0, %xmm7
    vaddsd  %xmm2, %xmm2, %xmm8
    vaddsd  %xmm2, %xmm8, %xmm8             # 3*s2
    vaddsd  %xmm8, %xmm7, %xmm7             # u = s0 - 4*s1 + 3*s2
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm9             # b1

    # ------------------------- b2 -------------------------
    vaddsd  %xmm2, %xmm2, %xmm5             # 2*s2
    vsubsd  %xmm5, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6             # t = s1 - 2*s2 + s3
    vmulsd  %xmm6, %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7             # u = s1 - s3
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm10            # b2

    # ------------------------- b3 -------------------------
    vaddsd  %xmm3, %xmm3, %xmm5             # 2*s3
    vsubsd  %xmm5, %xmm2, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6             # t = s2 - 2*s3 + s4
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7             # 3*s2
    vaddsd  %xmm5, %xmm5, %xmm8             # 4*s3
    vsubsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7             # u = 3*s2 - 4*s3 + s4
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm11            # b3

    # ----------------- tau and modified betas -----------------
    vsubsd  %xmm11, %xmm9, %xmm5
    vandpd  .LC_absmask(%rip), %xmm5, %xmm5 # tau = |b1 - b3|

    vmovsd  .LC_tiny(%rip), %xmm7           # 1e-36
    vmovsd  .LC_one(%rip),  %xmm8           # 1.0

    vaddsd  %xmm7, %xmm9,  %xmm9
    vdivsd  %xmm9, %xmm5,  %xmm9
    vaddsd  %xmm8, %xmm9,  %xmm9            # b1 = 1 + tau/(b1+eps)

    vaddsd  %xmm7, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm5, %xmm10
    vaddsd  %xmm8, %xmm10, %xmm10           # b2

    vaddsd  %xmm7, %xmm11, %xmm11
    vdivsd  %xmm11, %xmm5, %xmm11
    vaddsd  %xmm8, %xmm11, %xmm11           # b3

    # ================= right face (up) =================
    # p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
    vmulsd  .LC_2_6(%rip),  %xmm0, %xmm5
    vmulsd  .LC_m7_6(%rip), %xmm1, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC_11_6(%rip), %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5             # p1
    # p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
    vmulsd  .LC_m1_6(%rip), %xmm1, %xmm6
    vmulsd  .LC_5_6(%rip),  %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .LC_2_6(%rip),  %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6             # p2
    # p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
    vmulsd  .LC_2_6(%rip),  %xmm2, %xmm7
    vmulsd  .LC_5_6(%rip),  %xmm3, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  .LC_m1_6(%rip), %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7             # p3

    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3   (s0,s1,s3,s4 now dead)
    vmulsd  .LC_0_1(%rip), %xmm9,  %xmm8     # a1
    vmulsd  .LC_0_6(%rip), %xmm10, %xmm1     # a2
    vmulsd  .LC_0_3(%rip), %xmm11, %xmm0     # a3
    vaddsd  %xmm1, %xmm8, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3              # a1+a2+a3
    vmovsd  .LC_one(%rip), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm3              # inv

    vmulsd  %xmm3, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8              # up (raw)

    # ================= left face (um) =================
    vmovsd  0(%r11),   %xmm0                 # s0
    vmovsd  56(%r11),  %xmm1                 # s1
    vmovsd  168(%r11), %xmm3                 # s3
    vmovsd  224(%r11), %xmm4                 # s4

    # r1 = -1/6*s0 + 5/6*s1 + 2/6*s2
    vmulsd  .LC_m1_6(%rip), %xmm0, %xmm5
    vmulsd  .LC_5_6(%rip),  %xmm1, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  .LC_2_6(%rip),  %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5              # r1
    # r2 = 2/6*s1 + 5/6*s2 - 1/6*s3
    vmulsd  .LC_2_6(%rip),  %xmm1, %xmm6
    vmulsd  .LC_5_6(%rip),  %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .LC_m1_6(%rip), %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6              # r2
    # r3 = 11/6*s2 - 7/6*s3 + 2/6*s4
    vmulsd  .LC_11_6(%rip), %xmm2, %xmm7
    vmulsd  .LC_m7_6(%rip), %xmm3, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    vmulsd  .LC_2_6(%rip),  %xmm4, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7              # r3

    # a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    vmulsd  .LC_0_3(%rip), %xmm9,  %xmm9
    vmulsd  .LC_0_6(%rip), %xmm10, %xmm10
    vmulsd  .LC_0_1(%rip), %xmm11, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm3
    vaddsd  %xmm11, %xmm3, %xmm3
    vmovsd  .LC_one(%rip), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm3              # inv

    vmulsd  %xmm3, %xmm9,  %xmm9
    vmulsd  %xmm3, %xmm10, %xmm10
    vmulsd  %xmm3, %xmm11, %xmm11
    vmulsd  %xmm5, %xmm9,  %xmm9
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9             # um (raw)

    # ---------------- flattening ----------------
    vmulsd  %xmm12, %xmm2, %xmm5             # (1-f)*s2
    vmulsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm5, %xmm8, %xmm8              # up
    vmulsd  %xmm13, %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9              # um

    # ------------- monotonicity check -------------
    vsubsd  %xmm2, %xmm8, %xmm6              # up - s2
    vsubsd  %xmm9, %xmm2, %xmm7              # s2 - um
    vmulsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vcmpnlesd %xmm7, %xmm6, %xmm6            # mask = (prod > 0)
    vblendvpd %xmm6, %xmm8, %xmm2, %xmm8
    vblendvpd %xmm6, %xmm9, %xmm2, %xmm9

    vmovsd  %xmm8, (%r13,%r10,8)             # qp[7*i+v]
    vmovsd  %xmm9, (%r14,%r10,8)             # qm[7*i+v]

    incq    %r10
    cmpq    $7, %r10
    jl      .Lvar

    # ------------- small-value clamps -------------
    vmovsd  0(%r13), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r13)
    vmovsd  32(%r13), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r13)

    vmovsd  0(%r14), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)
    vmovsd  32(%r14), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r14)

    addq    $56, %rbx
    addq    $56, %r13
    addq    $56, %r14
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lcell

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
.Lret:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .align 8
.LC_one:
    .quad   0x3ff0000000000000          # 1.0
.LC_quarter:
    .quad   0x3fd0000000000000          # 0.25
.LC_13_12:
    .quad   0x3ff1555555555555          # 13.0/12.0
.LC_tiny:
    .quad   0x39b4484bfeebc2a0          # 1e-36
.LC_2_6:
    .quad   0x3fd5555555555555          # 2.0/6.0
.LC_m7_6:
    .quad   0xbff2aaaaaaaaaaab          # -7.0/6.0
.LC_11_6:
    .quad   0x3ffd555555555555          # 11.0/6.0
.LC_m1_6:
    .quad   0xbfc5555555555555          # -1.0/6.0
.LC_5_6:
    .quad   0x3feaaaaaaaaaaaab          # 5.0/6.0
.LC_0_1:
    .quad   0x3fb999999999999a          # 0.1
.LC_0_3:
    .quad   0x3fd3333333333333          # 0.3
.LC_0_6:
    .quad   0x3fe3333333333333          # 0.6
