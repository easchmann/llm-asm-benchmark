    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP k, soff, foff, dst
    vmovsd  \soff(%rsi), %xmm9
    vmovsd  \soff(%rdx), %xmm10
.if \k > 0
    vmulsd  %xmm11, %xmm9, %xmm9
    vmulsd  %xmm12, %xmm10, %xmm10
.endif
    vmulsd  %xmm2, %xmm9, %xmm9
    vmulsd  %xmm3, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  \foff+40(%rcx), %xmm10
    vsubsd  \foff(%rcx), %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, \dst
.endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone
    vdivsd  %xmm1, %xmm0, %xmm7      # dt/dx
    vmulsd  %xmm4, %xmm7, %xmm7      # c3*(dt/dx)
    movq    $0x3FE0000000000000, %rax
    vmovq   %rax, %xmm8
.Lloop:
    vmovsd  0(%rsi), %xmm11
    vmovsd  0(%rdx), %xmm12
    COMP 0, 0,  0,  %xmm13
    COMP 1, 8,  8,  %xmm14
    COMP 2, 16, 16, %xmm15
    COMP 3, 24, 24, %xmm0
    COMP 4, 32, 32, %xmm1
    vmaxsd  %xmm5, %xmm13, %xmm13    # new density
    vdivsd  %xmm13, %xmm14, %xmm14
    vdivsd  %xmm13, %xmm15, %xmm15
    vdivsd  %xmm13, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm1, %xmm1
    vmaxsd  %xmm6, %xmm1, %xmm1      # total energy
    vmulsd  %xmm14, %xmm14, %xmm9
    vmulsd  %xmm15, %xmm15, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm0, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm1, %xmm9
    vmaxsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm13, 0(%rdx)
    vmovsd  %xmm14, 8(%rdx)
    vmovsd  %xmm15, 16(%rdx)
    vmovsd  %xmm0, 24(%rdx)
    vmovsd  %xmm1, 32(%rdx)
    vmovsd  %xmm9, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
