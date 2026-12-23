    .text
    .globl spark_weno
    .type spark_weno,@function

.macro POLY c0, c1, c2, sa, sb, sc
    vmulsd \c0(%rip), \sa, %xmm5
    vmulsd \c1(%rip), \sb, %xmm14
    vaddsd %xmm14, %xmm5, %xmm5
    vmulsd \c2(%rip), \sc, %xmm14
    vaddsd %xmm14, %xmm5, %xmm5
.endm

.macro SQ dst
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd K1312(%rip), %xmm5, %xmm5
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd KQ(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm5, \dst
.endm

spark_weno:
    vmovsd %xmm0, -8(%rsp)
    vmovsd %xmm1, -16(%rsp)
    # rdi=n rsi=q rdx=flat rcx=qm r8=qp
1:  # outer loop over cells
    vmovsd (%rdx), %xmm13
    xorl %eax, %eax
2:  # inner loop over variables
    vmovsd (%rsi,%rax), %xmm0
    vmovsd 56(%rsi,%rax), %xmm1
    vmovsd 112(%rsi,%rax), %xmm2
    vmovsd 168(%rsi,%rax), %xmm3
    vmovsd 224(%rsi,%rax), %xmm4

    # b1
    vmulsd K2(%rip), %xmm1, %xmm5
    vsubsd %xmm5, %xmm0, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5
    vmulsd K4(%rip), %xmm1, %xmm9
    vsubsd %xmm9, %xmm0, %xmm9
    vmulsd K3(%rip), %xmm2, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    SQ %xmm6
    # b2
    vmulsd K2(%rip), %xmm2, %xmm5
    vsubsd %xmm5, %xmm1, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vsubsd %xmm3, %xmm1, %xmm9
    SQ %xmm7
    # b3
    vmulsd K2(%rip), %xmm3, %xmm5
    vsubsd %xmm5, %xmm2, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmulsd K3(%rip), %xmm2, %xmm9
    vmulsd K4(%rip), %xmm3, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9
    SQ %xmm8

    vsubsd %xmm8, %xmm6, %xmm9
    vandpd KABS(%rip), %xmm9, %xmm9
    vaddsd KEPS(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd K1(%rip), %xmm10, %xmm6
    vaddsd KEPS(%rip), %xmm7, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd K1(%rip), %xmm10, %xmm7
    vaddsd KEPS(%rip), %xmm8, %xmm10
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd K1(%rip), %xmm10, %xmm8

    # up weights
    vmulsd K01(%rip), %xmm6, %xmm10
    vmulsd K06(%rip), %xmm7, %xmm11
    vmulsd K03(%rip), %xmm8, %xmm12
    vaddsd %xmm11, %xmm10, %xmm9
    vaddsd %xmm12, %xmm9, %xmm9
    vmovsd K1(%rip), %xmm5
    vdivsd %xmm9, %xmm5, %xmm9
    vmulsd %xmm9, %xmm10, %xmm10
    vmulsd %xmm9, %xmm11, %xmm11
    vmulsd %xmm9, %xmm12, %xmm12
    POLY KT2, KM76, K116, %xmm0, %xmm1, %xmm2
    vmulsd %xmm5, %xmm10, %xmm15
    POLY KM16, K56, KT2, %xmm1, %xmm2, %xmm3
    vmulsd %xmm5, %xmm11, %xmm5
    vaddsd %xmm5, %xmm15, %xmm15
    POLY KT2, K56, KM16, %xmm2, %xmm3, %xmm4
    vmulsd %xmm5, %xmm12, %xmm5
    vaddsd %xmm5, %xmm15, %xmm15
    # blend with flat
    vmovsd K1(%rip), %xmm14
    vsubsd %xmm13, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd %xmm14, %xmm15, %xmm15
    vmovsd %xmm15, -24(%rsp)

    # um weights
    vmulsd K03(%rip), %xmm6, %xmm10
    vmulsd K06(%rip), %xmm7, %xmm11
    vmulsd K01(%rip), %xmm8, %xmm12
    vaddsd %xmm11, %xmm10, %xmm9
    vaddsd %xmm12, %xmm9, %xmm9
    vmovsd K1(%rip), %xmm5
    vdivsd %xmm9, %xmm5, %xmm9
    vmulsd %xmm9, %xmm10, %xmm10
    vmulsd %xmm9, %xmm11, %xmm11
    vmulsd %xmm9, %xmm12, %xmm12
    POLY KM16, K56, KT2, %xmm0, %xmm1, %xmm2
    vmulsd %xmm5, %xmm10, %xmm15
    POLY KT2, K56, KM16, %xmm1, %xmm2, %xmm3
    vmulsd %xmm5, %xmm11, %xmm5
    vaddsd %xmm5, %xmm15, %xmm15
    POLY K116, KM76, KT2, %xmm2, %xmm3, %xmm4
    vmulsd %xmm5, %xmm12, %xmm5
    vaddsd %xmm5, %xmm15, %xmm15
    vmovsd K1(%rip), %xmm14
    vsubsd %xmm13, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd %xmm14, %xmm15, %xmm15

    vmovsd -24(%rsp), %xmm6       # up
    vsubsd %xmm2, %xmm6, %xmm5
    vsubsd %xmm15, %xmm2, %xmm7
    vmulsd %xmm7, %xmm5, %xmm5
    vxorpd %xmm14, %xmm14, %xmm14
    vucomisd %xmm5, %xmm14
    jae 3f
    vmovsd %xmm6, (%r8,%rax)
    vmovsd %xmm15, (%rcx,%rax)
    jmp 4f
3:
    vmovsd %xmm2, (%r8,%rax)
    vmovsd %xmm2, (%rcx,%rax)
4:
    addq $8, %rax
    cmpq $56, %rax
    jne 2b

    # clamps
    vmovsd (%r8), %xmm0
    vmaxsd -8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    vmovsd 32(%r8), %xmm0
    vmaxsd -16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r8)
    vmovsd (%rcx), %xmm0
    vmaxsd -8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    vmovsd 32(%rcx), %xmm0
    vmaxsd -16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 32(%rcx)

    addq $56, %rsi
    addq $56, %rcx
    addq $56, %r8
    addq $8, %rdx
    decq %rdi
    jnz 1b
    ret

    .section .rodata
    .align 16
KABS: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
K1:    .double 1.0
K2:    .double 2.0
K3:    .double 3.0
K4:    .double 4.0
KQ:    .double 0.25
K1312: .double 1.0833333333333333
KEPS:  .double 1e-36
K01:   .double 0.1
K06:   .double 0.6
K03:   .double 0.3
KT2:   .double 0.33333333333333331
KM76:  .double -1.1666666666666667
K116:  .double 1.8333333333333333
KM16:  .double -0.16666666666666666
K56:   .double 0.83333333333333337

    .section .note.GNU-stack,"",@progbits
