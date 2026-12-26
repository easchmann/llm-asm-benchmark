    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # rdi=n, rsi=s0, rdx=s, rcx=flux
    # xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
    divsd   %xmm1, %xmm0            # dt/dx
    mulsd   %xmm0, %xmm4            # c3*(dt/dx)
    movapd  %xmm4, %xmm7            # k
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm4             # 0.5

    .macro COMP v, r
    movsd   8*\v(%rsi), %xmm13
    movsd   8*\v(%rdx), %xmm0
    .if \v > 0
    mulsd   %xmm14, %xmm13
    mulsd   %xmm15, %xmm0
    .endif
    mulsd   %xmm2, %xmm13
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm13
    movsd   40+8*\v(%rcx), %xmm1
    subsd   8*\v(%rcx), %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm13
    movapd  %xmm13, %xmm\r
    .endm

1:
    movsd   (%rsi), %xmm14          # rho0
    movsd   (%rdx), %xmm15          # rho
    COMP 0, 8
    COMP 1, 9
    COMP 2, 10
    COMP 3, 11
    COMP 4, 12

    maxsd   %xmm5, %xmm8            # new density
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12           # new total energy

    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    movapd  %xmm10, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm13
    movapd  %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   %xmm0, %xmm13
    mulsd   %xmm4, %xmm13           # 0.5*|u|^2
    movapd  %xmm12, %xmm0
    subsd   %xmm13, %xmm0
    maxsd   %xmm6, %xmm0            # internal energy

    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm0, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
