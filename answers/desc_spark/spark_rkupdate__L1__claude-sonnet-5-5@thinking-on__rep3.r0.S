    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro FIN f, dst
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   (40+\f)(%rcx), %xmm12
    subsd   \f(%rcx), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm10
    movapd  %xmm10, \dst
.endm

.macro COMP o, dst
    movsd   \o(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   \o(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    FIN     \o, \dst
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0
    xorpd   %xmm7, %xmm7
    subsd   %xmm0, %xmm7          # -(dt/dx)
1:
    movsd   (%rsi), %xmm8         # rho0
    movsd   (%rdx), %xmm9         # rho
    movapd  %xmm8, %xmm10
    movapd  %xmm9, %xmm11
    FIN     0, %xmm0
    COMP    8, %xmm1
    COMP    16, %xmm13
    COMP    24, %xmm14
    COMP    32, %xmm15

    maxsd   %xmm5, %xmm0          # rho'
    divsd   %xmm0, %xmm1
    divsd   %xmm0, %xmm13
    divsd   %xmm0, %xmm14
    divsd   %xmm0, %xmm15
    maxsd   %xmm6, %xmm15         # E'

    movapd  %xmm1, %xmm10
    mulsd   %xmm10, %xmm10
    movapd  %xmm13, %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm14, %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   half(%rip), %xmm10
    movapd  %xmm15, %xmm12
    subsd   %xmm10, %xmm12
    maxsd   %xmm6, %xmm12         # e'

    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm12, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
