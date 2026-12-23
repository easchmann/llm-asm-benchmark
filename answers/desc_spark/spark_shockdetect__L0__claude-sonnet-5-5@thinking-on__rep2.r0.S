    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    addq    $56, %rsi              # point to cell 0
    vmovsd  .Lhalf(%rip), %xmm10
    vmovsd  .Ltenth(%rip), %xmm11
    vmovsd  .Labsmask(%rip), %xmm12
    vxorpd  %xmm13, %xmm13, %xmm13
    xorq    %rcx, %rcx
.Lloop:
    # cell -1 (init)
    vmovsd  -56(%rsi), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  -24(%rsi), %xmm4          # p
    vmulsd  -16(%rsi), %xmm4, %xmm3   # gamma*p
    vdivsd  %xmm1, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm5       # c
    # cell 0
    vmovsd  0(%rsi), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  32(%rsi), %xmm2
    vmulsd  40(%rsi), %xmm2, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vminsd  %xmm2, %xmm4, %xmm4
    vminsd  %xmm3, %xmm5, %xmm5
    # cell +1
    vmovsd  56(%rsi), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  88(%rsi), %xmm2
    vmulsd  96(%rsi), %xmm2, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vminsd  %xmm2, %xmm4, %xmm4
    vminsd  %xmm3, %xmm5, %xmm5
    # divv
    vmovsd  64(%rsi), %xmm6
    vsubsd  -48(%rsi), %xmm6, %xmm6
    vmulsd  %xmm10, %xmm6, %xmm6
    # gradp
    vmovsd  88(%rsi), %xmm7
    vsubsd  -24(%rsi), %xmm7, %xmm7
    vmulsd  %xmm10, %xmm7, %xmm7
    vandpd  %xmm12, %xmm7, %xmm7
    # cond1: gradp >= 0.5*minp
    vmulsd  %xmm10, %xmm4, %xmm4
    xorl    %r8d, %r8d
    vucomisd %xmm4, %xmm7
    setae   %r8b
    # cond2: -(0.1*minc) >= divv
    vmulsd  %xmm11, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm13, %xmm5
    xorl    %r9d, %r9d
    vucomisd %xmm6, %xmm5
    setae   %r9b
    andl    %r9d, %r8d
    movq    %r8, (%rdx,%rcx,8)
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:    .double 0.5
.Ltenth:   .double 0.1
    .align 16
.Labsmask: .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
