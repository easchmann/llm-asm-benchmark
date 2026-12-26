    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    xorl    %r9d, %r9d
.Lvar:
    vmovsd  (%rsi,%r9), %xmm2
    vmovsd  56(%rsi,%r9), %xmm3
    vmovsd  112(%rsi,%r9), %xmm4
    vmovsd  168(%rsi,%r9), %xmm5
    vmovsd  224(%rsi,%r9), %xmm6
    # b1 -> xmm10
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  k1312(%rip), %xmm8, %xmm8
    vmulsd  kfour(%rip), %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm9
    vmulsd  kthree(%rip), %xmm4, %xmm11
    vaddsd  %xmm11, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  kquarter(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm10
    # b2 -> xmm11
    vaddsd  %xmm4, %xmm4, %xmm7
    vsubsd  %xmm7, %xmm3, %xmm8
    vaddsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  k1312(%rip), %xmm8, %xmm8
    vsubsd  %xmm5, %xmm3, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  kquarter(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm11
    # b3 -> xmm12
    vaddsd  %xmm5, %xmm5, %xmm7
    vsubsd  %xmm7, %xmm4, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  k1312(%rip), %xmm8, %xmm8
    vmulsd  kthree(%rip), %xmm4, %xmm9
    vmulsd  kfour(%rip), %xmm5, %xmm7
    vsubsd  %xmm7, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  kquarter(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm12
    # tau
    vsubsd  %xmm12, %xmm10, %xmm13
    vandpd  kabs(%rip), %xmm13, %xmm13
    vaddsd  keps(%rip), %xmm10, %xmm10
    vdivsd  %xmm10, %xmm13, %xmm10
    vaddsd  kone(%rip), %xmm10, %xmm10
    vaddsd  keps(%rip), %xmm11, %xmm11
    vdivsd  %xmm11, %xmm13, %xmm11
    vaddsd  kone(%rip), %xmm11, %xmm11
    vaddsd  keps(%rip), %xmm12, %xmm12
    vdivsd  %xmm12, %xmm13, %xmm12
    vaddsd  kone(%rip), %xmm12, %xmm12
    # right weights
    vmulsd  k01(%rip), %xmm10, %xmm7
    vmulsd  k06(%rip), %xmm11, %xmm8
    vmulsd  k03(%rip), %xmm12, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm13
    vaddsd  %xmm9, %xmm13, %xmm13
    # n1
    vaddsd  %xmm2, %xmm2, %xmm14
    vmulsd  kseven(%rip), %xmm3, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmulsd  keleven(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm7, %xmm14, %xmm14
    # n2
    vmulsd  kfive(%rip), %xmm4, %xmm15
    vsubsd  %xmm3, %xmm15, %xmm15
    vaddsd  %xmm5, %xmm15, %xmm15
    vaddsd  %xmm5, %xmm15, %xmm15
    vmulsd  %xmm8, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    # n3
    vmulsd  kfive(%rip), %xmm5, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15
    vsubsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm13, %xmm14, %xmm14
    vmulsd  ksixth(%rip), %xmm14, %xmm14
    # left weights
    vmulsd  k03(%rip), %xmm10, %xmm7
    vmulsd  k06(%rip), %xmm11, %xmm8
    vmulsd  k01(%rip), %xmm12, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm13
    vaddsd  %xmm9, %xmm13, %xmm13
    # m1
    vmulsd  kfive(%rip), %xmm3, %xmm11
    vsubsd  %xmm2, %xmm11, %xmm11
    vaddsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm4, %xmm11, %xmm11
    vmulsd  %xmm7, %xmm11, %xmm11
    # m2
    vmulsd  kfive(%rip), %xmm4, %xmm15
    vaddsd  %xmm3, %xmm15, %xmm15
    vaddsd  %xmm3, %xmm15, %xmm15
    vsubsd  %xmm5, %xmm15, %xmm15
    vmulsd  %xmm8, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    # m3
    vmulsd  keleven(%rip), %xmm4, %xmm15
    vmulsd  kseven(%rip), %xmm5, %xmm10
    vsubsd  %xmm10, %xmm15, %xmm15
    vaddsd  %xmm6, %xmm15, %xmm15
    vaddsd  %xmm6, %xmm15, %xmm15
    vmulsd  %xmm9, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vdivsd  %xmm13, %xmm11, %xmm11
    vmulsd  ksixth(%rip), %xmm11, %xmm11
    # mix with flat
    vmovsd  (%rdx), %xmm12
    vmovsd  kone(%rip), %xmm13
    vsubsd  %xmm12, %xmm13, %xmm13
    vmulsd  %xmm12, %xmm14, %xmm14
    vmulsd  %xmm13, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm14, %xmm14
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11
    # monotonicity check
    vsubsd  %xmm4, %xmm14, %xmm7
    vsubsd  %xmm11, %xmm4, %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vxorpd  %xmm15, %xmm15, %xmm15
    vcmpltsd %xmm7, %xmm15, %xmm9
    vblendvpd %xmm9, %xmm14, %xmm4, %xmm14
    vblendvpd %xmm9, %xmm11, %xmm4, %xmm11
    vmovsd  %xmm11, (%rcx,%r9)
    vmovsd  %xmm14, (%r8,%r9)
    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvar
    # floors
    vmovsd  (%rcx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    vmovsd  32(%rcx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rcx)
    vmovsd  (%r8), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    vmovsd  32(%r8), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%r8)
    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell
.Ldone:
    vzeroupper
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
kabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
k1312:  .double 1.0833333333333333
kquarter: .double 0.25
kthree: .double 3.0
kfour:  .double 4.0
kfive:  .double 5.0
kseven: .double 7.0
keleven: .double 11.0
keps:   .double 1e-36
kone:   .double 1.0
k01:    .double 0.1
k03:    .double 0.3
k06:    .double 0.6
ksixth: .double 0.16666666666666666
    .section .note.GNU-stack,"",@progbits
