    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP k, dst
    vmovsd  (8*\k)(%rsi), %xmm8
    vmovsd  (8*\k)(%rdx), %xmm9
.if \k > 0 && \k < 4
    vmulsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm9, %xmm9
.endif
.if \k == 4
    vmulsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm9, %xmm9
.endif
    vmulsd  %xmm2, %xmm8, %xmm8
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  (40+8*\k)(%rcx), %xmm12
    vsubsd  (8*\k)(%rcx), %xmm12, %xmm12
    vmulsd  %xmm7, %xmm12, %xmm12
    vmulsd  %xmm4, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
.if \dst != 8
    vmovapd %xmm8, %xmm\dst
.endif
.endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone
    vdivsd  %xmm1, %xmm0, %xmm7
    vmovsd  .Lsign(%rip), %xmm8
    vxorpd  %xmm8, %xmm7, %xmm7
    vmovsd  .Lhalf(%rip), %xmm1
.Lloop:
    vmovsd  (%rsi), %xmm10
    vmovsd  (%rdx), %xmm11
    COMP 0, 0
    COMP 1, 13
    COMP 2, 14
    COMP 3, 15
    COMP 4, 8
    vmaxsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm13, %xmm13
    vdivsd  %xmm0, %xmm14, %xmm14
    vdivsd  %xmm0, %xmm15, %xmm15
    vdivsd  %xmm0, %xmm8, %xmm8
    vmaxsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm13, %xmm13, %xmm9
    vmulsd  %xmm14, %xmm14, %xmm12
    vaddsd  %xmm12, %xmm9, %xmm9
    vmulsd  %xmm15, %xmm15, %xmm12
    vaddsd  %xmm12, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm9
    vmaxsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm13, 8(%rdx)
    vmovsd  %xmm14, 16(%rdx)
    vmovsd  %xmm15, 24(%rdx)
    vmovsd  %xmm8, 32(%rdx)
    vmovsd  %xmm9, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lsign:
    .quad 0x8000000000000000
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
