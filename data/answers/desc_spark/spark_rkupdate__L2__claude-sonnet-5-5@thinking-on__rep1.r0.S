    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP w, dst
    .if \w==0
    vmovapd %xmm10, %xmm12
    vmovapd %xmm11, %xmm13
    .else
    vmulsd 8*\w(%rsi), %xmm10, %xmm12
    vmulsd 8*\w(%rdx), %xmm11, %xmm13
    .endif
    vmulsd %xmm2, %xmm12, %xmm12
    vmulsd %xmm3, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmovsd 40+8*\w(%rcx), %xmm13
    vsubsd 8*\w(%rcx), %xmm13, %xmm13
    vdivsd %xmm1, %xmm13, %xmm13
    vmulsd %xmm4, %xmm13, %xmm13
    vsubsd %xmm13, %xmm12, \dst
.endm

spark_rkupdate:
    vmulsd %xmm0, %xmm4, %xmm4          # theta = c3*dt
    movq $0x3fe0000000000000, %rax
    vmovq %rax, %xmm0                   # 0.5
1:
    vmovsd (%rsi), %xmm10               # rho0
    vmovsd (%rdx), %xmm11               # rho_s
    COMP 0, %xmm7
    COMP 1, %xmm8
    COMP 2, %xmm9
    COMP 3, %xmm14
    COMP 4, %xmm15

    vmaxsd %xmm5, %xmm7, %xmm7          # rho+
    vdivsd %xmm7, %xmm8, %xmm8          # ux
    vdivsd %xmm7, %xmm9, %xmm9          # uy
    vdivsd %xmm7, %xmm14, %xmm14        # uz
    vdivsd %xmm7, %xmm15, %xmm15        # q
    vmaxsd %xmm6, %xmm15, %xmm15        # q+

    vmulsd %xmm8, %xmm8, %xmm10
    vmulsd %xmm9, %xmm9, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm14, %xmm14, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm0, %xmm10, %xmm10        # k
    vsubsd %xmm10, %xmm15, %xmm10
    vmaxsd %xmm6, %xmm10, %xmm10        # e+

    vmovsd %xmm7, (%rdx)
    vmovsd %xmm8, 8(%rdx)
    vmovsd %xmm9, 16(%rdx)
    vmovsd %xmm14, 24(%rdx)
    vmovsd %xmm15, 32(%rdx)
    vmovsd %xmm10, 40(%rdx)

    addq $48, %rsi
    addq $48, %rdx
    addq $40, %rcx
    decq %rdi
    jnz 1b
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
