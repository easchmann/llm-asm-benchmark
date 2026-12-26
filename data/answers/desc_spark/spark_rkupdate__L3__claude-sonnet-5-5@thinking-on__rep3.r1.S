    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

    .macro COMP off, dst, mul
    movsd   \off*8(%rsi), \dst
    movsd   \off*8(%rdx), %xmm14
    .if \mul
    mulsd   %xmm13, \dst
    mulsd   %xmm15, %xmm14
    .endif
    mulsd   %xmm2, \dst
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, \dst
    movsd   (5+\off)*8(%rcx), %xmm14
    subsd   \off*8(%rcx), %xmm14
    mulsd   %xmm7, %xmm14
    subsd   %xmm14, \dst
    .endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone
    divsd   %xmm1, %xmm0            # dt/dx
    movapd  %xmm0, %xmm7
    mulsd   %xmm4, %xmm7            # coef = c3*(dt/dx)
.Lloop:
    movsd   (%rsi), %xmm13          # rho0
    movsd   (%rdx), %xmm15          # rho
    COMP 0, %xmm8, 0
    COMP 1, %xmm9, 1
    COMP 2, %xmm10, 1
    COMP 3, %xmm11, 1
    COMP 4, %xmm12, 1
    maxsd   %xmm5, %xmm8            # new density
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12           # new total energy
    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    movapd  %xmm12, %xmm14
    subsd   %xmm13, %xmm14
    maxsd   %xmm6, %xmm14           # internal energy
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm14, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
