    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    # rdi=n rsi=q rdx=flat xmm0=smalldens xmm1=smallpres rcx=qm r8=qp
1:  # cell loop
    xorl %r9d, %r9d
2:  # variable loop, r9 = 8*v
    vmovsd (%rsi,%r9), %xmm2
    vmovsd 56(%rsi,%r9), %xmm3
    vmovsd 112(%rsi,%r9), %xmm4
    vmovsd 168(%rsi,%r9), %xmm5
    vmovsd 224(%rsi,%r9), %xmm6
    # b1
    vaddsd %xmm3,%xmm3,%xmm7
    vsubsd %xmm7,%xmm2,%xmm8
    vaddsd %xmm4,%xmm8,%xmm8
    vmulsd %xmm8,%xmm8,%xmm8
    vmulsd K13(%rip),%xmm8,%xmm8
    vaddsd %xmm7,%xmm7,%xmm9
    vsubsd %xmm9,%xmm2,%xmm9
    vmulsd K3(%rip),%xmm4,%xmm10
    vaddsd %xmm10,%xmm9,%xmm9
    vmulsd %xmm9,%xmm9,%xmm9
    vmulsd K025(%rip),%xmm9,%xmm9
    vaddsd %xmm9,%xmm8,%xmm11
    # b2
    vaddsd %xmm4,%xmm4,%xmm7
    vsubsd %xmm7,%xmm3,%xmm8
    vaddsd %xmm5,%xmm8,%xmm8
    vmulsd %xmm8,%xmm8,%xmm8
    vmulsd K13(%rip),%xmm8,%xmm8
    vsubsd %xmm5,%xmm3,%xmm9
    vmulsd %xmm9,%xmm9,%xmm9
    vmulsd K025(%rip),%xmm9,%xmm9
    vaddsd %xmm9,%xmm8,%xmm12
    # b3
    vaddsd %xmm5,%xmm5,%xmm7
    vsubsd %xmm7,%xmm4,%xmm8
    vaddsd %xmm6,%xmm8,%xmm8
    vmulsd %xmm8,%xmm8,%xmm8
    vmulsd K13(%rip),%xmm8,%xmm8
    vmulsd K3(%rip),%xmm4,%xmm10
    vaddsd %xmm7,%xmm7,%xmm9
    vsubsd %xmm9,%xmm10,%xmm9
    vaddsd %xmm6,%xmm9,%xmm9
    vmulsd %xmm9,%xmm9,%xmm9
    vmulsd K025(%rip),%xmm9,%xmm9
    vaddsd %xmm9,%xmm8,%xmm13
    # tau
    vsubsd %xmm13,%xmm11,%xmm7
    vandpd ABSM(%rip),%xmm7,%xmm7
    vmovsd EPS(%rip),%xmm14
    vaddsd %xmm14,%xmm11,%xmm11
    vaddsd %xmm14,%xmm12,%xmm12
    vaddsd %xmm14,%xmm13,%xmm13
    vdivsd %xmm11,%xmm7,%xmm8
    vaddsd ONE(%rip),%xmm8,%xmm8
    vdivsd %xmm12,%xmm7,%xmm9
    vaddsd ONE(%rip),%xmm9,%xmm9
    vdivsd %xmm13,%xmm7,%xmm10
    vaddsd ONE(%rip),%xmm10,%xmm10
    vmovsd %xmm8,-16(%rsp)
    vmovsd %xmm9,-24(%rsp)
    vmovsd %xmm10,-32(%rsp)
    # right weights
    vmulsd K01(%rip),%xmm8,%xmm11
    vmulsd K06(%rip),%xmm9,%xmm12
    vmulsd K03(%rip),%xmm10,%xmm13
    vaddsd %xmm12,%xmm11,%xmm14
    vaddsd %xmm13,%xmm14,%xmm14
    # p1
    vmulsd K2(%rip),%xmm2,%xmm15
    vmulsd K7(%rip),%xmm3,%xmm7
    vsubsd %xmm7,%xmm15,%xmm15
    vmulsd K11(%rip),%xmm4,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    vdivsd K6(%rip),%xmm15,%xmm15
    vdivsd %xmm14,%xmm11,%xmm8
    vmulsd %xmm8,%xmm15,%xmm15
    # p2
    vmulsd K5(%rip),%xmm4,%xmm7
    vsubsd %xmm3,%xmm7,%xmm7
    vmulsd K2(%rip),%xmm5,%xmm8
    vaddsd %xmm8,%xmm7,%xmm7
    vdivsd K6(%rip),%xmm7,%xmm7
    vdivsd %xmm14,%xmm12,%xmm8
    vmulsd %xmm8,%xmm7,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    # p3
    vmulsd K2(%rip),%xmm4,%xmm7
    vmulsd K5(%rip),%xmm5,%xmm8
    vaddsd %xmm8,%xmm7,%xmm7
    vsubsd %xmm6,%xmm7,%xmm7
    vdivsd K6(%rip),%xmm7,%xmm7
    vdivsd %xmm14,%xmm13,%xmm8
    vmulsd %xmm8,%xmm7,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    vmovsd %xmm15,-8(%rsp)
    # left weights
    vmovsd -16(%rsp),%xmm8
    vmovsd -24(%rsp),%xmm9
    vmovsd -32(%rsp),%xmm10
    vmulsd K03(%rip),%xmm8,%xmm11
    vmulsd K06(%rip),%xmm9,%xmm12
    vmulsd K01(%rip),%xmm10,%xmm13
    vaddsd %xmm12,%xmm11,%xmm14
    vaddsd %xmm13,%xmm14,%xmm14
    # l1 = (-s0+5s1+2s2)/6
    vmulsd K5(%rip),%xmm3,%xmm15
    vsubsd %xmm2,%xmm15,%xmm15
    vmulsd K2(%rip),%xmm4,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    vdivsd K6(%rip),%xmm15,%xmm15
    vdivsd %xmm14,%xmm11,%xmm8
    vmulsd %xmm8,%xmm15,%xmm15
    # l2 = (2s1+5s2-s3)/6
    vmulsd K2(%rip),%xmm3,%xmm7
    vmulsd K5(%rip),%xmm4,%xmm8
    vaddsd %xmm8,%xmm7,%xmm7
    vsubsd %xmm5,%xmm7,%xmm7
    vdivsd K6(%rip),%xmm7,%xmm7
    vdivsd %xmm14,%xmm12,%xmm8
    vmulsd %xmm8,%xmm7,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    # l3 = (11s2-7s3+2s4)/6
    vmulsd K11(%rip),%xmm4,%xmm7
    vmulsd K7(%rip),%xmm5,%xmm8
    vsubsd %xmm8,%xmm7,%xmm7
    vmulsd K2(%rip),%xmm6,%xmm8
    vaddsd %xmm8,%xmm7,%xmm7
    vdivsd K6(%rip),%xmm7,%xmm7
    vdivsd %xmm14,%xmm13,%xmm8
    vmulsd %xmm8,%xmm7,%xmm7
    vaddsd %xmm7,%xmm15,%xmm15
    # blend with flat
    vmovsd -8(%rsp),%xmm14
    vmovsd (%rdx),%xmm13
    vmovsd ONE(%rip),%xmm12
    vsubsd %xmm13,%xmm12,%xmm12
    vmulsd %xmm13,%xmm14,%xmm14
    vmulsd %xmm12,%xmm4,%xmm7
    vaddsd %xmm7,%xmm14,%xmm14
    vmulsd %xmm13,%xmm15,%xmm15
    vaddsd %xmm7,%xmm15,%xmm15
    # monotonicity
    vsubsd %xmm4,%xmm14,%xmm7
    vsubsd %xmm15,%xmm4,%xmm8
    vmulsd %xmm8,%xmm7,%xmm7
    vxorpd %xmm9,%xmm9,%xmm9
    vcmplesd %xmm9,%xmm7,%xmm7
    vblendvpd %xmm7,%xmm4,%xmm14,%xmm14
    vblendvpd %xmm7,%xmm4,%xmm15,%xmm15
    vmovsd %xmm14,(%r8,%r9)
    vmovsd %xmm15,(%rcx,%r9)
    addq $8,%r9
    cmpq $56,%r9
    jne 2b
    # clamp density (0) and pressure (4)
    vmovsd (%r8),%xmm2
    vmaxsd %xmm0,%xmm2,%xmm2
    vmovsd %xmm2,(%r8)
    vmovsd (%rcx),%xmm2
    vmaxsd %xmm0,%xmm2,%xmm2
    vmovsd %xmm2,(%rcx)
    vmovsd 32(%r8),%xmm2
    vmaxsd %xmm1,%xmm2,%xmm2
    vmovsd %xmm2,32(%r8)
    vmovsd 32(%rcx),%xmm2
    vmaxsd %xmm1,%xmm2,%xmm2
    vmovsd %xmm2,32(%rcx)
    addq $56,%rsi
    addq $56,%rcx
    addq $56,%r8
    addq $8,%rdx
    decq %rdi
    jnz 1b
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .balign 16
ABSM: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
K2:   .double 2.0
K3:   .double 3.0
K5:   .double 5.0
K6:   .double 6.0
K7:   .double 7.0
K11:  .double 11.0
K13:  .double 1.0833333333333333  # replaced below by exact division value
K025: .double 0.25
EPS:  .double 1e-36
ONE:  .double 1.0
K01:  .double 0.1
K06:  .double 0.6
K03:  .double 0.3
    .section .note.GNU-stack,"",@progbits
