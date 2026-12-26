    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    # rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    test %rdi, %rdi
    jle .Ldone
.Lcell:
    xor %r10d, %r10d
.Lvar:
    vmovsd (%rsi,%r10,8), %xmm2
    vmovsd 56(%rsi,%r10,8), %xmm3
    vmovsd 112(%rsi,%r10,8), %xmm4
    vmovsd 168(%rsi,%r10,8), %xmm5
    vmovsd 224(%rsi,%r10,8), %xmm6

    # beta1
    vaddsd %xmm3, %xmm3, %xmm10
    vsubsd %xmm10, %xmm2, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd C1312(%rip), %xmm11, %xmm11
    vsubsd %xmm10, %xmm2, %xmm12
    vsubsd %xmm10, %xmm12, %xmm12
    vmulsd C3(%rip), %xmm4, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd C14(%rip), %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm7
    # beta2
    vaddsd %xmm4, %xmm4, %xmm10
    vsubsd %xmm10, %xmm3, %xmm11
    vaddsd %xmm5, %xmm11, %xmm11
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd C1312(%rip), %xmm11, %xmm11
    vsubsd %xmm5, %xmm3, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd C14(%rip), %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm8
    # beta3
    vaddsd %xmm5, %xmm5, %xmm10
    vsubsd %xmm10, %xmm4, %xmm11
    vaddsd %xmm6, %xmm11, %xmm11
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd C1312(%rip), %xmm11, %xmm11
    vaddsd %xmm10, %xmm10, %xmm14
    vmulsd C3(%rip), %xmm4, %xmm12
    vsubsd %xmm14, %xmm12, %xmm12
    vaddsd %xmm6, %xmm12, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd C14(%rip), %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm9

    # tau
    vsubsd %xmm9, %xmm7, %xmm10
    vandpd ABSM(%rip), %xmm10, %xmm10
    vmovsd EPS(%rip), %xmm15
    vaddsd %xmm15, %xmm7, %xmm11
    vdivsd %xmm11, %xmm10, %xmm11
    vaddsd C1(%rip), %xmm11, %xmm11
    vaddsd %xmm15, %xmm8, %xmm12
    vdivsd %xmm12, %xmm10, %xmm12
    vaddsd C1(%rip), %xmm12, %xmm12
    vaddsd %xmm15, %xmm9, %xmm13
    vdivsd %xmm13, %xmm10, %xmm13
    vaddsd C1(%rip), %xmm13, %xmm13

    # plus
    vmulsd C13(%rip), %xmm2, %xmm7
    vmulsd C76(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd C116(%rip), %xmm4, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd G01(%rip), %xmm11, %xmm14
    vmulsd %xmm14, %xmm7, %xmm7
    vmulsd C56(%rip), %xmm4, %xmm8
    vmulsd C16(%rip), %xmm3, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd C13(%rip), %xmm5, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd G06(%rip), %xmm12, %xmm15
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd C13(%rip), %xmm4, %xmm8
    vmulsd C56(%rip), %xmm5, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd C16(%rip), %xmm6, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd G03(%rip), %xmm13, %xmm15
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd %xmm14, %xmm7, %xmm7
    # (1-f)*c
    vmovsd C1(%rip), %xmm10
    vsubsd (%rdx), %xmm10, %xmm10
    vmulsd %xmm4, %xmm10, %xmm10
    vmulsd (%rdx), %xmm7, %xmm7
    vaddsd %xmm10, %xmm7, %xmm7

    # minus
    vmulsd C16(%rip), %xmm2, %xmm8
    vmulsd C56(%rip), %xmm3, %xmm9
    vsubsd %xmm8, %xmm9, %xmm8
    vmulsd C13(%rip), %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd G03(%rip), %xmm11, %xmm14
    vmulsd %xmm14, %xmm8, %xmm2
    vmulsd C13(%rip), %xmm3, %xmm8
    vmulsd C56(%rip), %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd C16(%rip), %xmm5, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd G06(%rip), %xmm12, %xmm15
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm2, %xmm2
    vaddsd %xmm15, %xmm14, %xmm14
    vmulsd C116(%rip), %xmm4, %xmm8
    vmulsd C76(%rip), %xmm5, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd C13(%rip), %xmm6, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd G01(%rip), %xmm13, %xmm15
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm2, %xmm2
    vaddsd %xmm15, %xmm14, %xmm14
    vdivsd %xmm14, %xmm2, %xmm2
    vmulsd (%rdx), %xmm2, %xmm2
    vaddsd %xmm10, %xmm2, %xmm2

    # monotonicity check
    vsubsd %xmm4, %xmm7, %xmm8
    vsubsd %xmm2, %xmm4, %xmm9
    vmulsd %xmm9, %xmm8, %xmm8
    vxorpd %xmm14, %xmm14, %xmm14
    vcmpsd $2, %xmm14, %xmm8, %xmm8
    vblendvpd %xmm8, %xmm4, %xmm7, %xmm7
    vblendvpd %xmm8, %xmm4, %xmm2, %xmm2

    # clamps
    test %r10, %r10
    jne .Lnotrho
    vmaxsd %xmm7, %xmm0, %xmm7
    vmaxsd %xmm2, %xmm0, %xmm2
    jmp .Lstore
.Lnotrho:
    cmp $4, %r10
    jne .Lstore
    vmaxsd %xmm7, %xmm1, %xmm7
    vmaxsd %xmm2, %xmm1, %xmm2
.Lstore:
    vmovsd %xmm2, (%rcx,%r10,8)
    vmovsd %xmm7, (%r8,%r10,8)
    inc %r10
    cmp $7, %r10
    jne .Lvar

    add $56, %rsi
    add $56, %rcx
    add $56, %r8
    add $8, %rdx
    dec %rdi
    jnz .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
C1:     .double 1.0
C3:     .double 3.0
C14:    .double 0.25
C1312:  .double 1.0833333333333333333333333
C13:    .double 0.33333333333333333333333333
C16:    .double 0.16666666666666666666666667
C56:    .double 0.83333333333333333333333333
C76:    .double 1.16666666666666666666666667
C116:   .double 1.83333333333333333333333333
G01:    .double 0.1
G03:    .double 0.3
G06:    .double 0.6
EPS:    .double 1e-36

    .section .note.GNU-stack,"",@progbits
