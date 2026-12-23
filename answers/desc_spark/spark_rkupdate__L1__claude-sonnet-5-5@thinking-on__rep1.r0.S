    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# rdi=n rsi=s0 rdx=s rcx=flux
# xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle

.macro COMP k, dst, mul
    vmovsd  8*\k(%rsi), %xmm10
.if \mul
    vmulsd  %xmm8, %xmm10, %xmm10
.endif
    vmulsd  %xmm2, %xmm10, %xmm10
    vmovsd  8*\k(%rdx), %xmm11
.if \mul
    vmulsd  %xmm9, %xmm11, %xmm11
.endif
    vmulsd  %xmm3, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  40+8*\k(%rcx), %xmm11
    vsubsd  8*\k(%rcx), %xmm11, %xmm11
    vmulsd  %xmm7, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, \dst
.endm

spark_rkupdate:
    vdivsd  %xmm1, %xmm0, %xmm7
    vxorpd  %xmm0, %xmm0, %xmm0
    vsubsd  %xmm7, %xmm0, %xmm7        # -(dt/dx)
    movabs  $0x3fe0000000000000, %rax
    vmovq   %rax, %xmm1                # 0.5
    testq   %rdi, %rdi
    jle     2f
1:
    vmovsd  (%rsi), %xmm8
    vmovsd  (%rdx), %xmm9
    COMP 0, %xmm12, 0
    COMP 1, %xmm13, 1
    COMP 2, %xmm14, 1
    COMP 3, %xmm15, 1
    COMP 4, %xmm0, 1
    vmaxsd  %xmm5, %xmm12, %xmm12      # rho'
    vdivsd  %xmm12, %xmm13, %xmm13
    vdivsd  %xmm12, %xmm14, %xmm14
    vdivsd  %xmm12, %xmm15, %xmm15
    vdivsd  %xmm12, %xmm0, %xmm0
    vmaxsd  %xmm6, %xmm0, %xmm0        # E'
    vmulsd  %xmm13, %xmm13, %xmm10
    vmulsd  %xmm14, %xmm14, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm15, %xmm15, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm0, %xmm10
    vmaxsd  %xmm6, %xmm10, %xmm10      # e'
    vmovsd  %xmm12, (%rdx)
    vmovsd  %xmm13, 8(%rdx)
    vmovsd  %xmm14, 16(%rdx)
    vmovsd  %xmm15, 24(%rdx)
    vmovsd  %xmm0, 32(%rdx)
    vmovsd  %xmm10, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
2:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
