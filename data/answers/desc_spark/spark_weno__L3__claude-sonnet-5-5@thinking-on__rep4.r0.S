    .text
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    vmovsd  (%rdx), %xmm15
    xorl    %r9d, %r9d
.Lvar:
    vmovsd  (%rsi,%r9), %xmm2
    vmovsd  56(%rsi,%r9), %xmm3
    vmovsd  112(%rsi,%r9), %xmm4
    vmovsd  168(%rsi,%r9), %xmm5
    vmovsd  224(%rsi,%r9), %xmm6
    # b1
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm7, %xmm9
    vsubsd  %xmm9, %xmm2, %xmm9
    vaddsd  %xmm4, %xmm4, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  c13(%rip), %xmm8, %xmm8
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  c025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm10
    # b2
    vaddsd  %xmm4, %xmm4, %xmm7
    vsubsd  %xmm7, %xmm3, %xmm8
    vaddsd  %xmm5, %xmm8, %xmm8
    vsubsd  %xmm5, %xmm3, %xmm9
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  c13(%rip), %xmm8, %xmm8
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  c025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm11
    # b3
    vaddsd  %xmm5, %xmm5, %xmm7
    vsubsd  %xmm7, %xmm4, %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm4, %xmm9
    vaddsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm7, %xmm7, %xmm13
    vsubsd  %xmm13, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  c13(%rip), %xmm8, %xmm8
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  c025(%rip), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm12
    # tau
    vsubsd  %xmm12, %xmm10, %xmm7
    vandpd  absmask(%rip), %xmm7, %xmm7
    vaddsd  eps(%rip), %xmm10, %xmm10
    vdivsd  %xmm10, %xmm7, %xmm10
    vaddsd  one(%rip), %xmm10, %xmm10
    vaddsd  eps(%rip), %xmm11, %xmm11
    vdivsd  %xmm11, %xmm7, %xmm11
    vaddsd  one(%rip), %xmm11, %xmm11
    vaddsd  eps(%rip), %xmm12, %xmm12
    vdivsd  %xmm12, %xmm7, %xmm12
    vaddsd  one(%rip), %xmm12, %xmm12
    # right candidates
    vmulsd  two(%rip), %xmm2, %xmm7
    vmulsd  c7(%rip), %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  c11(%rip), %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  c5(%rip), %xmm4, %xmm8
    vsubsd  %xmm3, %xmm8, %xmm8
    vmulsd  two(%rip), %xmm5, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  two(%rip), %xmm4, %xmm9
    vmulsd  c5(%rip), %xmm5, %xmm13
    vaddsd  %xmm13, %xmm9, %xmm9
    vsubsd  %xmm6, %xmm9, %xmm9
    vmulsd  w1(%rip), %xmm10, %xmm13
    vmulsd  %xmm13, %xmm7, %xmm7
    vmulsd  w6(%rip), %xmm11, %xmm14
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  w3(%rip), %xmm12, %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm13, %xmm7, %xmm7
    vdivsd  six(%rip), %xmm7, %xmm7
    # left candidates
    vmulsd  c5(%rip), %xmm3, %xmm8
    vsubsd  %xmm2, %xmm8, %xmm8
    vmulsd  two(%rip), %xmm4, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  w3(%rip), %xmm10, %xmm13
    vmulsd  %xmm13, %xmm8, %xmm8
    vmulsd  two(%rip), %xmm3, %xmm9
    vmulsd  c5(%rip), %xmm4, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    vsubsd  %xmm5, %xmm9, %xmm9
    vmulsd  w6(%rip), %xmm11, %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm14, %xmm13, %xmm13
    vmulsd  c11(%rip), %xmm4, %xmm9
    vmulsd  c7(%rip), %xmm5, %xmm2
    vsubsd  %xmm2, %xmm9, %xmm9
    vmulsd  two(%rip), %xmm6, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    vmulsd  w1(%rip), %xmm12, %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm13, %xmm8, %xmm8
    vdivsd  six(%rip), %xmm8, %xmm8
    # mix with flat
    vmovsd  one(%rip), %xmm9
    vsubsd  %xmm15, %xmm9, %xmm9
    vmulsd  %xmm4, %xmm9, %xmm9
    vmulsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  %xmm9, %xmm8, %xmm8
    # monotonicity check
    vsubsd  %xmm4, %xmm7, %xmm10
    vsubsd  %xmm8, %xmm4, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10
    vxorpd  %xmm12, %xmm12, %xmm12
    vucomisd %xmm12, %xmm10
    ja      .Lstore
    vmovapd %xmm4, %xmm7
    vmovapd %xmm4, %xmm8
.Lstore:
    vmovsd  %xmm7, (%r8,%r9)
    vmovsd  %xmm8, (%rcx,%r9)
    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvar
    # floors
    vmovsd  (%rcx), %xmm2
    vmaxsd  %xmm2, %xmm0, %xmm2
    vmovsd  %xmm2, (%rcx)
    vmovsd  (%r8), %xmm2
    vmaxsd  %xmm2, %xmm0, %xmm2
    vmovsd  %xmm2, (%r8)
    vmovsd  32(%rcx), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, 32(%rcx)
    vmovsd  32(%r8), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm2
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
    .p2align 4
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
c13:  .double 1.0833333333333333333333333333333
c025: .double 0.25
eps:  .double 1e-36
one:  .double 1.0
two:  .double 2.0
c5:   .double 5.0
c7:   .double 7.0
c11:  .double 11.0
six:  .double 6.0
w1:   .double 0.1
w3:   .double 0.3
w6:   .double 0.6
    .section .note.GNU-stack,"",@progbits
