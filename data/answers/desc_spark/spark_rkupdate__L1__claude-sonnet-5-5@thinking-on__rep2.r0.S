    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro WCOMP k, dst
    vmovsd  8*\k(%rsi), \dst
    .if \k > 0
    vmulsd  %xmm8, \dst, \dst
    .endif
    vmulsd  %xmm2, \dst, \dst
    vmovsd  8*\k(%rdx), %xmm14
    .if \k > 0
    vmulsd  %xmm9, %xmm14, %xmm14
    .endif
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, \dst, \dst
    vmovsd  8*(\k+5)(%rcx), %xmm15
    vsubsd  8*\k(%rcx), %xmm15, %xmm15
    vmulsd  %xmm7, %xmm15, %xmm15
    vmulsd  %xmm4, %xmm15, %xmm15
    vaddsd  %xmm15, \dst, \dst
.endm

spark_rkupdate:
    vdivsd  %xmm1, %xmm0, %xmm7
    vmovsd  .Lsign(%rip), %xmm13
    vxorpd  %xmm13, %xmm7, %xmm7
    vmovsd  .Lhalf(%rip), %xmm13
.Lloop:
    vmovsd  (%rsi), %xmm8
    vmovsd  (%rdx), %xmm9
    WCOMP 0, %xmm0
    WCOMP 1, %xmm1
    WCOMP 2, %xmm10
    WCOMP 3, %xmm11
    WCOMP 4, %xmm12
    vmaxsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm1, %xmm1
    vdivsd  %xmm0, %xmm10, %xmm10
    vdivsd  %xmm0, %xmm11, %xmm11
    vdivsd  %xmm0, %xmm12, %xmm12
    vmaxsd  %xmm6, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm1, %xmm14
    vmulsd  %xmm10, %xmm10, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm11, %xmm11, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm13, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm12, %xmm14
    vmaxsd  %xmm6, %xmm14, %xmm14
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm1, 8(%rdx)
    vmovsd  %xmm10, 16(%rdx)
    vmovsd  %xmm11, 24(%rdx)
    vmovsd  %xmm12, 32(%rdx)
    vmovsd  %xmm14, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 16
.Lsign:
    .quad 0x8000000000000000
    .quad 0
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
