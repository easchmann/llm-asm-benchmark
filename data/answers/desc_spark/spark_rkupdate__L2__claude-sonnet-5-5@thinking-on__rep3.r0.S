    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    mulsd   %xmm0, %xmm4            # theta = c3*dt
    movsd   .Lhalf(%rip), %xmm7     # (placeholder load, overwritten later)
.Lloop:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rhos

    # rho~
    movapd  %xmm8, %xmm11
    mulsd   %xmm2, %xmm11
    movapd  %xmm9, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm11
    movsd   40(%rcx), %xmm10
    subsd   (%rcx), %xmm10
    divsd   %xmm1, %xmm10
    mulsd   %xmm4, %xmm10
    subsd   %xmm10, %xmm11
    maxsd   %xmm5, %xmm11           # rho+

    .macro COMP k, dest
    movsd   8*\k(%rsi), \dest
    mulsd   %xmm8, \dest
    mulsd   %xmm2, \dest
    movsd   8*\k(%rdx), %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, \dest
    movsd   40+8*\k(%rcx), %xmm10
    subsd   8*\k(%rcx), %xmm10
    divsd   %xmm1, %xmm10
    mulsd   %xmm4, %xmm10
    subsd   %xmm10, \dest
    .endm

    COMP 1, %xmm12
    COMP 2, %xmm13
    COMP 3, %xmm14
    COMP 4, %xmm15

    divsd   %xmm11, %xmm12          # ux
    divsd   %xmm11, %xmm13          # uy
    divsd   %xmm11, %xmm14          # uz
    divsd   %xmm11, %xmm15          # q
    maxsd   %xmm6, %xmm15           # q+

    movapd  %xmm12, %xmm7
    mulsd   %xmm7, %xmm7
    movapd  %xmm13, %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm7
    movapd  %xmm14, %xmm10
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm7
    mulsd   .Lhalf(%rip), %xmm7     # k+
    movapd  %xmm15, %xmm10
    subsd   %xmm7, %xmm10
    maxsd   %xmm6, %xmm10           # e+

    movsd   %xmm11, (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm10, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lloop
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
