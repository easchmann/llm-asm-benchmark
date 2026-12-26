    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    xorl    %r9d, %r9d
.Lvar:
    vmovsd  0(%rsi,%r9), %xmm2
    vmovsd  56(%rsi,%r9), %xmm3
    vmovsd  112(%rsi,%r9), %xmm4
    vmovsd  168(%rsi,%r9), %xmm5
    vmovsd  224(%rsi,%r9), %xmm6
    # b1 -> xmm8
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  C1312(%rip), %xmm8, %xmm8
    vaddsd  %xmm7, %xmm7, %xmm9
    vsubsd  %xmm9, %xmm2, %xmm9
    vaddsd  %xmm4, %xmm4, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  C025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    # b2 -> xmm9
    vaddsd  %xmm4, %xmm4, %xmm7
    vsubsd  %xmm7, %xmm3, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  C1312(%rip), %xmm9, %xmm9
    vsubsd  %xmm5, %xmm3, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  C025(%rip), %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    # b3 -> xmm10
    vaddsd  %xmm5, %xmm5, %xmm7
    vsubsd  %xmm7, %xmm4, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  C1312(%rip), %xmm10, %xmm10
    vaddsd  %xmm7, %xmm7, %xmm11
    vaddsd  %xmm4, %xmm4, %xmm12
    vaddsd  %xmm4, %xmm12, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12
    vaddsd  %xmm6, %xmm12, %xmm12
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C025(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10
    # tau
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  ABSM(%rip), %xmm11, %xmm11
    vaddsd  EPS(%rip), %xmm8, %xmm8
    vdivsd  %xmm8, %xmm11, %xmm8
    vaddsd  ONE(%rip), %xmm8, %xmm8
    vaddsd  EPS(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm11, %xmm9
    vaddsd  ONE(%rip), %xmm9, %xmm9
    vaddsd  EPS(%rip), %xmm10, %xmm10
    vdivsd  %xmm10, %xmm11, %xmm10
    vaddsd  ONE(%rip), %xmm10, %xmm10
    # right face
    vmulsd  D01(%rip), %xmm8, %xmm11
    vmulsd  D06(%rip), %xmm9, %xmm12
    vmulsd  D03(%rip), %xmm10, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm14
    vaddsd  %xmm13, %xmm14, %xmm14
    vaddsd  %xmm2, %xmm2, %xmm7
    vmulsd  C7(%rip), %xmm3, %xmm15
    vsubsd  %xmm15, %xmm7, %xmm7
    vmulsd  C11(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm11, %xmm11
    vmulsd  C5(%rip), %xmm4, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm5, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm4, %xmm4, %xmm7
    vmulsd  C5(%rip), %xmm5, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm13, %xmm13
    vaddsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm13, %xmm11, %xmm11
    vdivsd  %xmm14, %xmm11, %xmm11
    vdivsd  SIX(%rip), %xmm11, %xmm11
    # left face
    vmulsd  D03(%rip), %xmm8, %xmm12
    vmulsd  D06(%rip), %xmm9, %xmm13
    vmulsd  D01(%rip), %xmm10, %xmm14
    vaddsd  %xmm13, %xmm12, %xmm8
    vaddsd  %xmm14, %xmm8, %xmm8
    vmulsd  C5(%rip), %xmm3, %xmm7
    vsubsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm4, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm12, %xmm12
    vaddsd  %xmm3, %xmm3, %xmm7
    vmulsd  C5(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vsubsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm13, %xmm13
    vmulsd  C11(%rip), %xmm4, %xmm7
    vmulsd  C7(%rip), %xmm5, %xmm15
    vsubsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm6, %xmm15
    vaddsd  %xmm15, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm14, %xmm14
    vaddsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm14, %xmm12, %xmm12
    vdivsd  %xmm8, %xmm12, %xmm12
    vdivsd  SIX(%rip), %xmm12, %xmm12
    # blend with flat
    vmovsd  (%rdx), %xmm13
    vmovsd  ONE(%rip), %xmm14
    vsubsd  %xmm13, %xmm14, %xmm14
    vmulsd  %xmm14, %xmm4, %xmm7
    vmulsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm7, %xmm12, %xmm12
    # monotonicity check for r (xmm11)
    vsubsd  %xmm4, %xmm11, %xmm9
    vsubsd  %xmm12, %xmm4, %xmm10
    vmulsd  %xmm10, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vcmplesd %xmm10, %xmm9, %xmm9
    vblendvpd %xmm9, %xmm4, %xmm11, %xmm11
    vblendvpd %xmm9, %xmm4, %xmm12, %xmm12
    vmovsd  %xmm11, (%r8,%r9)
    vmovsd  %xmm12, (%rcx,%r9)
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
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
C1312:  .double 1.0833333333333333
C025:   .double 0.25
C7:     .double 7.0
C11:    .double 11.0
C5:     .double 5.0
EPS:    .double 1e-36
ONE:    .double 1.0
D01:    .double 0.1
D06:    .double 0.6
D03:    .double 0.3
SIX:    .double 6.0
    .section .note.GNU-stack,"",@progbits
