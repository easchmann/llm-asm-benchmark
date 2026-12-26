    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    vmovsd  %xmm0, -8(%rsp)
    vmovsd  %xmm1, -16(%rsp)
    vmovsd  one(%rip), %xmm0
    movq    %rsi, %rax              # cell i-2 base
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    vmovsd  (%rdx), %xmm2
    vsubsd  %xmm2, %xmm0, %xmm3     # 1-f
    xorl    %r10d, %r10d
.Lvar:
    vmovsd  (%rax,%r10), %xmm4
    vmovsd  56(%rax,%r10), %xmm5
    vmovsd  112(%rax,%r10), %xmm6
    vmovsd  168(%rax,%r10), %xmm7
    vmovsd  224(%rax,%r10), %xmm8
    # b1
    vmulsd  two(%rip), %xmm5, %xmm9
    vsubsd  %xmm9, %xmm4, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmulsd  four(%rip), %xmm5, %xmm10
    vsubsd  %xmm10, %xmm4, %xmm10
    vmulsd  three(%rip), %xmm6, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  k13(%rip), %xmm9, %xmm9
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  quarter(%rip), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    # b2
    vmulsd  two(%rip), %xmm6, %xmm10
    vsubsd  %xmm10, %xmm5, %xmm10
    vaddsd  %xmm7, %xmm10, %xmm10
    vsubsd  %xmm7, %xmm5, %xmm11
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  k13(%rip), %xmm10, %xmm10
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  quarter(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    # b3
    vmulsd  two(%rip), %xmm7, %xmm11
    vsubsd  %xmm11, %xmm6, %xmm11
    vaddsd  %xmm8, %xmm11, %xmm11
    vmulsd  three(%rip), %xmm6, %xmm12
    vmulsd  four(%rip), %xmm7, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm8, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  k13(%rip), %xmm11, %xmm11
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  quarter(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    # tau
    vsubsd  %xmm11, %xmm9, %xmm12
    vandpd  absmask(%rip), %xmm12, %xmm12
    vmovsd  eps(%rip), %xmm1
    vaddsd  %xmm1, %xmm9, %xmm9
    vdivsd  %xmm9, %xmm12, %xmm9
    vaddsd  %xmm0, %xmm9, %xmm9
    vaddsd  %xmm1, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm12, %xmm10
    vaddsd  %xmm0, %xmm10, %xmm10
    vaddsd  %xmm1, %xmm11, %xmm11
    vdivsd  %xmm11, %xmm12, %xmm11
    vaddsd  %xmm0, %xmm11, %xmm11
    # up weights
    vmulsd  c01(%rip), %xmm9, %xmm12
    vmulsd  c06(%rip), %xmm10, %xmm13
    vmulsd  c03(%rip), %xmm11, %xmm14
    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    vdivsd  %xmm15, %xmm0, %xmm15
    vmulsd  %xmm15, %xmm12, %xmm12
    vmulsd  %xmm15, %xmm13, %xmm13
    vmulsd  %xmm15, %xmm14, %xmm14
    # P1 = 2/6 s0 - 7/6 s1 + 11/6 s2
    vmulsd  c2_6(%rip), %xmm4, %xmm1
    vmulsd  m7_6(%rip), %xmm5, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  c11_6(%rip), %xmm6, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm12, %xmm12
    # P2 = -1/6 s1 + 5/6 s2 + 2/6 s3
    vmulsd  m1_6(%rip), %xmm5, %xmm1
    vmulsd  c5_6(%rip), %xmm6, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  c2_6(%rip), %xmm7, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm13, %xmm1
    vaddsd  %xmm1, %xmm12, %xmm12
    # P3 = 2/6 s2 + 5/6 s3 - 1/6 s4
    vmulsd  c2_6(%rip), %xmm6, %xmm1
    vmulsd  c5_6(%rip), %xmm7, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  m1_6(%rip), %xmm8, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm14, %xmm1
    vaddsd  %xmm1, %xmm12, %xmm12
    vmulsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm3, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm12, %xmm12
    # um weights
    vmulsd  c03(%rip), %xmm9, %xmm13
    vmulsd  c06(%rip), %xmm10, %xmm14
    vmulsd  c01(%rip), %xmm11, %xmm15
    vaddsd  %xmm14, %xmm13, %xmm1
    vaddsd  %xmm15, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm1
    vmulsd  %xmm1, %xmm13, %xmm13
    vmulsd  %xmm1, %xmm14, %xmm14
    vmulsd  %xmm1, %xmm15, %xmm15
    # P1 = -1/6 s0 + 5/6 s1 + 2/6 s2
    vmulsd  m1_6(%rip), %xmm4, %xmm9
    vmulsd  c5_6(%rip), %xmm5, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  c2_6(%rip), %xmm6, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm13, %xmm9
    # P2 = 2/6 s1 + 5/6 s2 - 1/6 s3
    vmulsd  c2_6(%rip), %xmm5, %xmm10
    vmulsd  c5_6(%rip), %xmm6, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  m1_6(%rip), %xmm7, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm14, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    # P3 = 11/6 s2 - 7/6 s3 + 2/6 s4
    vmulsd  c11_6(%rip), %xmm6, %xmm10
    vmulsd  m7_6(%rip), %xmm7, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  c2_6(%rip), %xmm8, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm15, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm9, %xmm9
    # limiter
    vsubsd  %xmm6, %xmm12, %xmm10
    vsubsd  %xmm9, %xmm6, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    vcmplesd %xmm11, %xmm10, %xmm10
    vblendvpd %xmm10, %xmm6, %xmm12, %xmm12
    vblendvpd %xmm10, %xmm6, %xmm9, %xmm9
    vmovsd  %xmm12, (%r8,%r10)
    vmovsd  %xmm9, (%rcx,%r10)
    addq    $8, %r10
    cmpq    $56, %r10
    jne     .Lvar
    # clamps
    vmovsd  (%r8), %xmm1
    vmaxsd  -8(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    vmovsd  32(%r8), %xmm1
    vmaxsd  -16(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 32(%r8)
    vmovsd  (%rcx), %xmm1
    vmaxsd  -8(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    vmovsd  32(%rcx), %xmm1
    vmaxsd  -16(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rcx)
    addq    $56, %rax
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
one:     .double 1.0
two:     .double 2.0
three:   .double 3.0
four:    .double 4.0
quarter: .double 0.25
k13:     .double 1.0833333333333333
eps:     .double 1e-36
c01:     .double 0.1
c03:     .double 0.3
c06:     .double 0.6
c2_6:    .double 0.33333333333333331
m7_6:    .double -1.1666666666666667
c11_6:   .double 1.8333333333333333
m1_6:    .double -0.16666666666666666
c5_6:    .double 0.83333333333333337
    .section .note.GNU-stack,"",@progbits
