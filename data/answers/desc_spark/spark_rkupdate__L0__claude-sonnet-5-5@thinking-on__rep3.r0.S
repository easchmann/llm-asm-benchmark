    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    divsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm7            # r = dt/dx
    pcmpeqd %xmm13, %xmm13
    psllq   $63, %xmm13             # sign mask
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm0             # 0.5

    .macro comp v, dst
    movsd   8*\v(%rsi), \dst
    .if \v > 0
    mulsd   (%rsi), \dst
    .endif
    mulsd   %xmm2, \dst
    movsd   8*\v(%rdx), %xmm15
    .if \v > 0
    mulsd   (%rdx), %xmm15
    .endif
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, \dst
    movsd   40+8*\v(%rcx), %xmm14
    subsd   8*\v(%rcx), %xmm14
    mulsd   %xmm7, %xmm14
    xorpd   %xmm13, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, \dst
    .endm

1:
    comp 0, %xmm8
    comp 1, %xmm9
    comp 2, %xmm10
    comp 3, %xmm11
    comp 4, %xmm12

    maxsd   %xmm5, %xmm8            # rho
    divsd   %xmm8, %xmm9            # vx
    divsd   %xmm8, %xmm10           # vy
    divsd   %xmm8, %xmm11           # vz
    divsd   %xmm8, %xmm12           # e
    movapd  %xmm6, %xmm15
    maxsd   %xmm12, %xmm15          # e = max(smalle, e)

    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    movapd  %xmm10, %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm14
    movapd  %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    movapd  %xmm15, %xmm1
    subsd   %xmm14, %xmm1           # ei
    movapd  %xmm6, %xmm14
    maxsd   %xmm1, %xmm14

    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
