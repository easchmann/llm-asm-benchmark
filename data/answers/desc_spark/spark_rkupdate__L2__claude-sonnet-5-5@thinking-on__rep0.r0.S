    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # rdi=n rsi=s0 rdx=s rcx=flux
    # xmm0=dt xmm1=dx xmm2=a xmm3=b xmm4=c xmm5=rho_min xmm6=e_min
    mulsd   %xmm0, %xmm4            # theta = c*dt
    movabsq $0x3fe0000000000000, %rax
    movq    %rax, %xmm7             # 0.5
    testq   %rdi, %rdi
    jle     3f

    .macro COMP k, mom
    movsd   8*\k(%rsi), %xmm10
    movsd   8*\k(%rdx), %xmm11
    .if \mom
    mulsd   %xmm8, %xmm10
    mulsd   %xmm9, %xmm11
    .endif
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   40+8*\k(%rcx), %xmm12
    subsd   8*\k(%rcx), %xmm12
    divsd   %xmm1, %xmm12
    mulsd   %xmm4, %xmm12
    subsd   %xmm12, %xmm10
    .endm

1:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rhos
    COMP 0, 0
    movapd  %xmm10, %xmm0
    COMP 1, 1
    movapd  %xmm10, %xmm13
    COMP 2, 1
    movapd  %xmm10, %xmm14
    COMP 3, 1
    movapd  %xmm10, %xmm15
    COMP 4, 1
    movapd  %xmm10, %xmm8           # E~

    maxsd   %xmm5, %xmm0            # rho+
    divsd   %xmm0, %xmm13
    divsd   %xmm0, %xmm14
    divsd   %xmm0, %xmm15
    divsd   %xmm0, %xmm8
    maxsd   %xmm6, %xmm8            # q+

    movapd  %xmm13, %xmm9
    mulsd   %xmm13, %xmm9
    movapd  %xmm14, %xmm10
    mulsd   %xmm14, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm15, %xmm11
    mulsd   %xmm15, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm7, %xmm9            # k+
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    maxsd   %xmm6, %xmm10           # e+

    movsd   %xmm0, (%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm15, 24(%rdx)
    movsd   %xmm8, 32(%rdx)
    movsd   %xmm10, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
3:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
