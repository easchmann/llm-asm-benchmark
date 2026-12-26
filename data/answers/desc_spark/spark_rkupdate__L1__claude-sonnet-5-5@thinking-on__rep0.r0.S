    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function
spark_rkupdate:
    divsd   %xmm1, %xmm0
    movq    $0x8000000000000000, %rax
    movq    %rax, %xmm7
    xorpd   %xmm0, %xmm7            # xmm7 = -(dt/dx)

    .macro comp o, fo, out
    movsd   \o(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   \o(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    movsd   \fo+40(%rcx), %xmm12
    subsd   \fo(%rcx), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm4, %xmm12
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10
    movapd  %xmm10, \out
    .endm

1:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rho
    # mass
    movapd  %xmm8, %xmm10
    movapd  %xmm9, %xmm11
    movsd   40(%rcx), %xmm12
    subsd   (%rcx), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm4, %xmm12
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10
    movapd  %xmm10, %xmm13
    comp    8, 8, %xmm14
    comp    16, 16, %xmm15
    comp    24, 24, %xmm0
    comp    32, 32, %xmm1

    maxsd   %xmm5, %xmm13           # rho'
    divsd   %xmm13, %xmm14
    divsd   %xmm13, %xmm15
    divsd   %xmm13, %xmm0
    divsd   %xmm13, %xmm1
    maxsd   %xmm6, %xmm1            # E'

    movapd  %xmm14, %xmm10
    mulsd   %xmm10, %xmm10
    movapd  %xmm15, %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm0, %xmm11
    mulsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   half(%rip), %xmm10
    movapd  %xmm1, %xmm11
    subsd   %xmm10, %xmm11
    maxsd   %xmm6, %xmm11           # e'

    movsd   %xmm13, (%rdx)
    movsd   %xmm14, 8(%rdx)
    movsd   %xmm15, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm1, 32(%rdx)
    movsd   %xmm11, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
