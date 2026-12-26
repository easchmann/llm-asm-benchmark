    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    divsd   %xmm1, %xmm0            # r = dt/dx
    # xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle
    pcmpeqd %xmm15, %xmm15
    psllq   $63, %xmm15             # sign mask

    .macro COMP v, dst
    movsd   8*\v(%rsi), %xmm8
    .if \v > 0
    mulsd   (%rsi), %xmm8
    .endif
    mulsd   %xmm2, %xmm8
    movsd   8*\v(%rdx), %xmm9
    .if \v > 0
    mulsd   (%rdx), %xmm9
    .endif
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movsd   40+8*\v(%rcx), %xmm10
    subsd   8*\v(%rcx), %xmm10
    mulsd   %xmm0, %xmm10
    xorpd   %xmm15, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm8
    movapd  %xmm8, \dst
    .endm

1:
    COMP 0, %xmm11
    COMP 1, %xmm12
    COMP 2, %xmm13
    COMP 3, %xmm14
    COMP 4, %xmm7

    maxsd   %xmm5, %xmm11           # rho = u0>sd ? u0 : sd
    divsd   %xmm11, %xmm12          # vx
    divsd   %xmm11, %xmm13          # vy
    divsd   %xmm11, %xmm14          # vz
    divsd   %xmm11, %xmm7           # e
    movapd  %xmm6, %xmm8
    maxsd   %xmm7, %xmm8            # e = se>e ? se : e

    movapd  %xmm12, %xmm9
    mulsd   %xmm12, %xmm9
    movapd  %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm14, %xmm10
    mulsd   %xmm14, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   half(%rip), %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10           # ei
    movapd  %xmm6, %xmm9
    maxsd   %xmm10, %xmm9           # se>ei ? se : ei

    movsd   %xmm11, (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm8, 32(%rdx)
    movsd   %xmm9, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     1b
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
