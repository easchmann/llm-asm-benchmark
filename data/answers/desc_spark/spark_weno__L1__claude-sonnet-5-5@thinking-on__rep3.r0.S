    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    # rdi=n rsi=q rdx=flat xmm0=smalldens xmm1=smallpres rcx=qm r8=qp
.Lcell:
    xorl %r9d, %r9d
.Lvar:
    vmovsd   (%rsi,%r9), %xmm2
    vmovsd   56(%rsi,%r9), %xmm3
    vmovsd   112(%rsi,%r9), %xmm4
    vmovsd   168(%rsi,%r9), %xmm5
    vmovsd   224(%rsi,%r9), %xmm6

    # b1
    vaddsd   %xmm3, %xmm3, %xmm10
    vsubsd   %xmm10, %xmm2, %xmm10
    vaddsd   %xmm4, %xmm10, %xmm10
    vmulsd   %xmm10, %xmm10, %xmm10
    vmulsd   C13(%rip), %xmm10, %xmm10
    vmulsd   C4(%rip), %xmm3, %xmm11
    vsubsd   %xmm11, %xmm2, %xmm11
    vmulsd   C3(%rip), %xmm4, %xmm12
    vaddsd   %xmm12, %xmm11, %xmm11
    vmulsd   %xmm11, %xmm11, %xmm11
    vmulsd   C025(%rip), %xmm11, %xmm11
    vaddsd   %xmm11, %xmm10, %xmm7
    # b2
    vaddsd   %xmm4, %xmm4, %xmm10
    vsubsd   %xmm10, %xmm3, %xmm10
    vaddsd   %xmm5, %xmm10, %xmm10
    vmulsd   %xmm10, %xmm10, %xmm10
    vmulsd   C13(%rip), %xmm10, %xmm10
    vsubsd   %xmm5, %xmm3, %xmm11
    vmulsd   %xmm11, %xmm11, %xmm11
    vmulsd   C025(%rip), %xmm11, %xmm11
    vaddsd   %xmm11, %xmm10, %xmm8
    # b3
    vaddsd   %xmm5, %xmm5, %xmm10
    vsubsd   %xmm10, %xmm4, %xmm10
    vaddsd   %xmm6, %xmm10, %xmm10
    vmulsd   %xmm10, %xmm10, %xmm10
    vmulsd   C13(%rip), %xmm10, %xmm10
    vmulsd   C3(%rip), %xmm4, %xmm11
    vmulsd   C4(%rip), %xmm5, %xmm12
    vsubsd   %xmm12, %xmm11, %xmm11
    vaddsd   %xmm6, %xmm11, %xmm11
    vmulsd   %xmm11, %xmm11, %xmm11
    vmulsd   C025(%rip), %xmm11, %xmm11
    vaddsd   %xmm11, %xmm10, %xmm9

    # tau
    vsubsd   %xmm9, %xmm7, %xmm10
    vandpd   ABSM(%rip), %xmm10, %xmm10
    vaddsd   EPS(%rip), %xmm7, %xmm11
    vdivsd   %xmm11, %xmm10, %xmm11
    vaddsd   C1(%rip), %xmm11, %xmm11
    vaddsd   EPS(%rip), %xmm8, %xmm12
    vdivsd   %xmm12, %xmm10, %xmm12
    vaddsd   C1(%rip), %xmm12, %xmm12
    vaddsd   EPS(%rip), %xmm9, %xmm13
    vdivsd   %xmm13, %xmm10, %xmm13
    vaddsd   C1(%rip), %xmm13, %xmm13

    # right face
    vmulsd   D01(%rip), %xmm11, %xmm7
    vmulsd   D06(%rip), %xmm12, %xmm8
    vmulsd   D03(%rip), %xmm13, %xmm9
    vaddsd   %xmm8, %xmm7, %xmm10
    vaddsd   %xmm9, %xmm10, %xmm10
    vaddsd   %xmm2, %xmm2, %xmm14
    vmulsd   C7(%rip), %xmm3, %xmm15
    vsubsd   %xmm15, %xmm14, %xmm14
    vmulsd   C11(%rip), %xmm4, %xmm15
    vaddsd   %xmm15, %xmm14, %xmm14
    vmulsd   %xmm7, %xmm14, %xmm14
    vmulsd   C5(%rip), %xmm4, %xmm15
    vsubsd   %xmm3, %xmm15, %xmm15
    vaddsd   %xmm5, %xmm15, %xmm15
    vaddsd   %xmm5, %xmm15, %xmm15
    vmulsd   %xmm8, %xmm15, %xmm15
    vaddsd   %xmm15, %xmm14, %xmm14
    vmulsd   C5(%rip), %xmm5, %xmm15
    vsubsd   %xmm6, %xmm15, %xmm15
    vaddsd   %xmm4, %xmm15, %xmm15
    vaddsd   %xmm4, %xmm15, %xmm15
    vmulsd   %xmm9, %xmm15, %xmm15
    vaddsd   %xmm15, %xmm14, %xmm14
    vmulsd   C6(%rip), %xmm10, %xmm10
    vdivsd   %xmm10, %xmm14, %xmm14

    # left face
    vmulsd   D03(%rip), %xmm11, %xmm7
    vmulsd   D06(%rip), %xmm12, %xmm8
    vmulsd   D01(%rip), %xmm13, %xmm9
    vaddsd   %xmm8, %xmm7, %xmm10
    vaddsd   %xmm9, %xmm10, %xmm10
    vmulsd   C5(%rip), %xmm3, %xmm11
    vsubsd   %xmm2, %xmm11, %xmm11
    vaddsd   %xmm4, %xmm11, %xmm11
    vaddsd   %xmm4, %xmm11, %xmm11
    vmulsd   %xmm7, %xmm11, %xmm11
    vmulsd   C5(%rip), %xmm4, %xmm12
    vsubsd   %xmm5, %xmm12, %xmm12
    vaddsd   %xmm3, %xmm12, %xmm12
    vaddsd   %xmm3, %xmm12, %xmm12
    vmulsd   %xmm8, %xmm12, %xmm12
    vaddsd   %xmm12, %xmm11, %xmm11
    vmulsd   C11(%rip), %xmm4, %xmm12
    vmulsd   C7(%rip), %xmm5, %xmm13
    vsubsd   %xmm13, %xmm12, %xmm12
    vaddsd   %xmm6, %xmm12, %xmm12
    vaddsd   %xmm6, %xmm12, %xmm12
    vmulsd   %xmm9, %xmm12, %xmm12
    vaddsd   %xmm12, %xmm11, %xmm11
    vmulsd   C6(%rip), %xmm10, %xmm10
    vdivsd   %xmm10, %xmm11, %xmm11

    # flattening blend
    vmovsd   (%rdx), %xmm12
    vmovsd   C1(%rip), %xmm13
    vsubsd   %xmm12, %xmm13, %xmm13
    vmulsd   %xmm4, %xmm13, %xmm7
    vmulsd   %xmm12, %xmm14, %xmm14
    vaddsd   %xmm7, %xmm14, %xmm14
    vmulsd   %xmm12, %xmm11, %xmm11
    vaddsd   %xmm7, %xmm11, %xmm11

    # monotonicity check
    vsubsd   %xmm4, %xmm14, %xmm8
    vsubsd   %xmm11, %xmm4, %xmm9
    vmulsd   %xmm9, %xmm8, %xmm8
    vxorpd   %xmm10, %xmm10, %xmm10
    vcmplesd %xmm10, %xmm8, %xmm8
    vblendvpd %xmm8, %xmm4, %xmm14, %xmm14
    vblendvpd %xmm8, %xmm4, %xmm11, %xmm11

    vmovsd   %xmm14, (%r8,%r9)
    vmovsd   %xmm11, (%rcx,%r9)
    addq     $8, %r9
    cmpq     $56, %r9
    jne      .Lvar

    # floors
    vmaxsd   (%r8), %xmm0, %xmm2
    vmovsd   %xmm2, (%r8)
    vmaxsd   (%rcx), %xmm0, %xmm2
    vmovsd   %xmm2, (%rcx)
    vmaxsd   32(%r8), %xmm1, %xmm2
    vmovsd   %xmm2, 32(%r8)
    vmaxsd   32(%rcx), %xmm1, %xmm2
    vmovsd   %xmm2, 32(%rcx)

    addq     $56, %rsi
    addq     $56, %rcx
    addq     $56, %r8
    addq     $8, %rdx
    decq     %rdi
    jne      .Lcell
    ret
    .size spark_weno,.-spark_weno

    .section .rodata
    .balign 16
ABSM: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C13:  .double 1.08333333333333333333
C025: .double 0.25
C1:   .double 1.0
C3:   .double 3.0
C4:   .double 4.0
C5:   .double 5.0
C6:   .double 6.0
C7:   .double 7.0
C11:  .double 11.0
EPS:  .double 1e-36
D01:  .double 0.1
D03:  .double 0.3
D06:  .double 0.6
    .section .note.GNU-stack,"",@progbits
