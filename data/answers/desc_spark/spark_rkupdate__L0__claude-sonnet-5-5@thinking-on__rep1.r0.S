    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP v, reg
    movsd   8*\v(%rsi), \reg
.if \v > 0
    mulsd   (%rsi), \reg
.endif
    mulsd   %xmm2, \reg
    movsd   8*\v(%rdx), %xmm13
.if \v > 0
    mulsd   (%rdx), %xmm13
.endif
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, \reg
    movsd   40+8*\v(%rcx), %xmm13
    subsd   8*\v(%rcx), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm4, %xmm13
    subsd   %xmm13, \reg
.endm

spark_rkupdate:
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7            # r = dt/dx
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm14            # 0.5
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    COMP 0, %xmm8
    COMP 1, %xmm9
    COMP 2, %xmm10
    COMP 3, %xmm11
    COMP 4, %xmm12
    maxsd   %xmm5, %xmm8            # rho
    divsd   %xmm8, %xmm9            # vx
    divsd   %xmm8, %xmm10           # vy
    divsd   %xmm8, %xmm11           # vz
    divsd   %xmm8, %xmm12           # e
    movapd  %xmm6, %xmm13
    maxsd   %xmm12, %xmm13          # e = smalle > e ? smalle : e
    movapd  %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    movapd  %xmm10, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm15
    movapd  %xmm11, %xmm12
    mulsd   %xmm11, %xmm12
    addsd   %xmm12, %xmm15
    mulsd   %xmm14, %xmm15
    movapd  %xmm13, %xmm12
    subsd   %xmm15, %xmm12          # ei
    movapd  %xmm6, %xmm15
    maxsd   %xmm12, %xmm15          # smalle > ei ? smalle : ei
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm15, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
