    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

.Lcell:
    vmovsd  (%rdx), %xmm15          # f

    .macro VAR v
    vmovsd  (\v*8)(%rsi), %xmm2
    vmovsd  (56+\v*8)(%rsi), %xmm3
    vmovsd  (112+\v*8)(%rsi), %xmm4
    vmovsd  (168+\v*8)(%rsi), %xmm5
    vmovsd  (224+\v*8)(%rsi), %xmm6

    # b1
    vaddsd  %xmm2, %xmm4, %xmm10
    vaddsd  %xmm3, %xmm3, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  k13_12(%rip), %xmm10, %xmm10
    vmulsd  k4(%rip), %xmm3, %xmm11
    vmulsd  k3(%rip), %xmm4, %xmm12
    vsubsd  %xmm11, %xmm2, %xmm11
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  k025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm7
    # b2
    vaddsd  %xmm3, %xmm5, %xmm10
    vaddsd  %xmm4, %xmm4, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  k13_12(%rip), %xmm10, %xmm10
    vsubsd  %xmm5, %xmm3, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  k025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm8
    # b3
    vaddsd  %xmm4, %xmm6, %xmm10
    vaddsd  %xmm5, %xmm5, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  k13_12(%rip), %xmm10, %xmm10
    vmulsd  k3(%rip), %xmm4, %xmm11
    vmulsd  k4(%rip), %xmm5, %xmm12
    vsubsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  k025(%rip), %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm9
    # tau
    vsubsd  %xmm9, %xmm7, %xmm10
    vandpd  kabs(%rip), %xmm10, %xmm10
    # c1..c3 in xmm11..13
    vaddsd  keps(%rip), %xmm7, %xmm11
    vdivsd  %xmm11, %xmm10, %xmm11
    vaddsd  kone(%rip), %xmm11, %xmm11
    vaddsd  keps(%rip), %xmm8, %xmm12
    vdivsd  %xmm12, %xmm10, %xmm12
    vaddsd  kone(%rip), %xmm12, %xmm12
    vaddsd  keps(%rip), %xmm9, %xmm13
    vdivsd  %xmm13, %xmm10, %xmm13
    vaddsd  kone(%rip), %xmm13, %xmm13

    # right face weights
    vmulsd  k01(%rip), %xmm11, %xmm7
    vmulsd  k06(%rip), %xmm12, %xmm8
    vmulsd  k03(%rip), %xmm13, %xmm9
    # cand1
    vaddsd  %xmm2, %xmm2, %xmm10
    vmulsd  k7(%rip), %xmm3, %xmm14
    vsubsd  %xmm14, %xmm10, %xmm10
    vmulsd  k11(%rip), %xmm4, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    # cand2
    vmulsd  k5(%rip), %xmm4, %xmm14
    vsubsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm5, %xmm14, %xmm14
    vaddsd  %xmm5, %xmm14, %xmm14
    vmulsd  %xmm8, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10
    # cand3
    vmulsd  k5(%rip), %xmm5, %xmm14
    vaddsd  %xmm4, %xmm14, %xmm14
    vaddsd  %xmm4, %xmm14, %xmm14
    vsubsd  %xmm6, %xmm14, %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vmulsd  k6(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm10, %xmm10     # right

    # left face weights (in place)
    vmulsd  k03(%rip), %xmm11, %xmm11
    vmulsd  k06(%rip), %xmm12, %xmm12
    vmulsd  k01(%rip), %xmm13, %xmm13
    # cand1: -s0 + 5 s1 + 2 s2
    vmulsd  k5(%rip), %xmm3, %xmm7
    vsubsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm11, %xmm7, %xmm7
    # cand2: 2 s1 + 5 s2 - s3
    vmulsd  k5(%rip), %xmm4, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vsubsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    # cand3: 11 s2 - 7 s3 + 2 s4
    vmulsd  k11(%rip), %xmm4, %xmm8
    vmulsd  k7(%rip), %xmm5, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm12, %xmm11, %xmm8
    vaddsd  %xmm13, %xmm8, %xmm8
    vmulsd  k6(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm7, %xmm7       # left

    # flatten mix
    vmovsd  kone(%rip), %xmm8
    vsubsd  %xmm15, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm8, %xmm9
    vmulsd  %xmm15, %xmm10, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm10
    vmulsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    # monotonicity check
    vsubsd  %xmm4, %xmm10, %xmm11
    vsubsd  %xmm7, %xmm4, %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11
    vxorpd  %xmm13, %xmm13, %xmm13
    vcmpltsd %xmm11, %xmm13, %xmm13
    vblendvpd %xmm13, %xmm10, %xmm4, %xmm10
    vblendvpd %xmm13, %xmm7, %xmm4, %xmm7
    vmovsd  %xmm7, (\v*8)(%rcx)
    vmovsd  %xmm10, (\v*8)(%r8)
    .endm

    VAR 0
    VAR 1
    VAR 2
    VAR 3
    VAR 4
    VAR 5
    VAR 6

    # floors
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

    addq    $56, %rsi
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
kabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
k13_12: .double 1.08333333333333333333
k025:   .double 0.25
keps:   .double 1e-36
k01:    .double 0.1
k06:    .double 0.6
k03:    .double 0.3
k3:     .double 3.0
k4:     .double 4.0
k5:     .double 5.0
k6:     .double 6.0
k7:     .double 7.0
k11:    .double 11.0
kone:   .double 1.0
    .section .note.GNU-stack,"",@progbits
