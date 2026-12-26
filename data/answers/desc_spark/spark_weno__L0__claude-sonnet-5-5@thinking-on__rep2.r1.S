    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    # rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    vmovsd  (%rdx), %xmm7            # f
    xorl    %eax, %eax
.Lvar:
    vmovsd  (%rsi,%rax), %xmm2       # s0
    vmovsd  56(%rsi,%rax), %xmm3     # s1
    vmovsd  112(%rsi,%rax), %xmm4    # s2
    vmovsd  168(%rsi,%rax), %xmm5    # s3
    vmovsd  224(%rsi,%rax), %xmm6    # s4

    # b1
    vmulsd  C2(%rip), %xmm3, %xmm11
    vsubsd  %xmm11, %xmm2, %xmm11
    vaddsd  %xmm4, %xmm11, %xmm11
    vmulsd  C4(%rip), %xmm3, %xmm12
    vsubsd  %xmm12, %xmm2, %xmm12
    vmulsd  C3(%rip), %xmm4, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C1312(%rip), %xmm11, %xmm11
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C025(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm8
    # b2
    vmulsd  C2(%rip), %xmm4, %xmm11
    vsubsd  %xmm11, %xmm3, %xmm11
    vaddsd  %xmm5, %xmm11, %xmm11
    vsubsd  %xmm5, %xmm3, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C1312(%rip), %xmm11, %xmm11
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C025(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm9
    # b3
    vmulsd  C2(%rip), %xmm5, %xmm11
    vsubsd  %xmm11, %xmm4, %xmm11
    vaddsd  %xmm6, %xmm11, %xmm11
    vmulsd  C3(%rip), %xmm4, %xmm12
    vmulsd  C4(%rip), %xmm5, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm6, %xmm12, %xmm12
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  C1312(%rip), %xmm11, %xmm11
    vmulsd  %xmm12, %xmm12, %xmm12
    vmulsd  C025(%rip), %xmm12, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm10

    # tau
    vsubsd  %xmm10, %xmm8, %xmm11
    vandpd  ABSM(%rip), %xmm11, %xmm11
    vaddsd  E36(%rip), %xmm8, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  ONE(%rip), %xmm12, %xmm8
    vaddsd  E36(%rip), %xmm9, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  ONE(%rip), %xmm12, %xmm9
    vaddsd  E36(%rip), %xmm10, %xmm12
    vdivsd  %xmm12, %xmm11, %xmm12
    vaddsd  ONE(%rip), %xmm12, %xmm10

    # ---- up ----
    vmulsd  C01(%rip), %xmm8, %xmm12
    vmulsd  C06(%rip), %xmm9, %xmm13
    vmulsd  C03(%rip), %xmm10, %xmm14
    vaddsd  %xmm13, %xmm12, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  ONE(%rip), %xmm11
    vdivsd  %xmm15, %xmm11, %xmm15   # inv
    vmulsd  %xmm12, %xmm15, %xmm12
    vmulsd  %xmm13, %xmm15, %xmm13
    vmulsd  %xmm14, %xmm15, %xmm14
    # poly1: 2/6 s0 - 7/6 s1 + 11/6 s2
    vmulsd  C26(%rip), %xmm2, %xmm11
    vmulsd  C76(%rip), %xmm3, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  C116(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm12, %xmm12
    # poly2: -1/6 s1 + 5/6 s2 + 2/6 s3
    vmulsd  C16(%rip), %xmm3, %xmm11
    vmulsd  C56(%rip), %xmm4, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  C26(%rip), %xmm5, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    # poly3: 2/6 s2 + 5/6 s3 - 1/6 s4
    vmulsd  C26(%rip), %xmm4, %xmm11
    vmulsd  C56(%rip), %xmm5, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  C16(%rip), %xmm6, %xmm15
    vaddsd  %xmm15, %xmm11, %xmm11
    vmulsd  %xmm11, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    # blend with flat
    vmulsd  %xmm7, %xmm12, %xmm12
    vmovsd  ONE(%rip), %xmm11
    vsubsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm12, %xmm12   # up

    # ---- um ----
    vmulsd  C03(%rip), %xmm8, %xmm8
    vmulsd  C06(%rip), %xmm9, %xmm9
    vmulsd  C01(%rip), %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vmovsd  ONE(%rip), %xmm15
    vdivsd  %xmm11, %xmm15, %xmm11   # inv
    vmulsd  %xmm8, %xmm11, %xmm8
    vmulsd  %xmm9, %xmm11, %xmm9
    vmulsd  %xmm10, %xmm11, %xmm10
    # poly1: -1/6 s0 + 5/6 s1 + 2/6 s2
    vmulsd  C16(%rip), %xmm2, %xmm13
    vmulsd  C56(%rip), %xmm3, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  C26(%rip), %xmm4, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  %xmm13, %xmm8, %xmm13
    # poly2: 2/6 s1 + 5/6 s2 - 1/6 s3
    vmulsd  C26(%rip), %xmm3, %xmm15
    vmulsd  C56(%rip), %xmm4, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  C16(%rip), %xmm5, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm15, %xmm9, %xmm15
    vaddsd  %xmm15, %xmm13, %xmm13
    # poly3: 11/6 s2 - 7/6 s3 + 2/6 s4
    vmulsd  C116(%rip), %xmm4, %xmm15
    vmulsd  C76(%rip), %xmm5, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  C26(%rip), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm15, %xmm10, %xmm15
    vaddsd  %xmm15, %xmm13, %xmm13
    vmulsd  %xmm7, %xmm13, %xmm13
    vmovsd  ONE(%rip), %xmm11
    vsubsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm13, %xmm13   # um

    # monotonicity
    vsubsd  %xmm4, %xmm12, %xmm14
    vsubsd  %xmm13, %xmm4, %xmm15
    vmulsd  %xmm15, %xmm14, %xmm14
    vxorpd  %xmm11, %xmm11, %xmm11
    vcmplesd %xmm11, %xmm14, %xmm14
    vblendvpd %xmm14, %xmm4, %xmm12, %xmm12
    vblendvpd %xmm14, %xmm4, %xmm13, %xmm13

    vmovsd  %xmm12, (%r8,%rax)
    vmovsd  %xmm13, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lvar

    # clamps
    vmovsd  (%r8), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    vmovsd  32(%r8), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%r8)
    vmovsd  (%rcx), %xmm2
    vmaxsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    vmovsd  32(%rcx), %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 32(%rcx)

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
ONE:    .double 1.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C025:   .double 0.25
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3
E36:    .double 1e-36
C1312:  .double 1.08333333333333333333333
C16:    .double -0.16666666666666666666667
C26:    .double 0.33333333333333333333333
C56:    .double 0.83333333333333333333333
C76:    .double -1.16666666666666666666667
C116:   .double 1.83333333333333333333333
    .section .note.GNU-stack,"",@progbits
