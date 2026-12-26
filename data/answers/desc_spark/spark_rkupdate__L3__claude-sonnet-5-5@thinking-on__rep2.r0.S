    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP v, dst
    movsd   \v*8(%rsi), %xmm8
    mulsd   %xmm9, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   \v*8(%rdx), %xmm11
    mulsd   %xmm10, %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm8
    movsd   (\v+5)*8(%rcx), %xmm11
    subsd   \v*8(%rcx), %xmm11
    mulsd   %xmm7, %xmm11
    subsd   %xmm11, %xmm8
    movapd  %xmm8, \dst
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0        # dt/dx
    mulsd   %xmm0, %xmm4        # c3*(dt/dx)
    movapd  %xmm4, %xmm7        # k
    movsd   .Lhalf(%rip), %xmm4 # 0.5
    testq   %rdi, %rdi
    jle     .Ldone
.Lloop:
    movsd   (%rsi), %xmm9       # rho0
    movsd   (%rdx), %xmm10      # rho
    # mass
    movapd  %xmm9, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm10, %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm8
    movsd   40(%rcx), %xmm11
    subsd   (%rcx), %xmm11
    mulsd   %xmm7, %xmm11
    subsd   %xmm11, %xmm8
    movapd  %xmm8, %xmm12
    COMP 1, %xmm13
    COMP 2, %xmm14
    COMP 3, %xmm15
    COMP 4, %xmm0
    maxsd   %xmm5, %xmm12       # new rho
    divsd   %xmm12, %xmm13
    divsd   %xmm12, %xmm14
    divsd   %xmm12, %xmm15
    divsd   %xmm12, %xmm0
    maxsd   %xmm6, %xmm0        # E
    movapd  %xmm13, %xmm8
    mulsd   %xmm13, %xmm8
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm8
    movapd  %xmm15, %xmm11
    mulsd   %xmm15, %xmm11
    addsd   %xmm11, %xmm8
    mulsd   %xmm4, %xmm8
    movapd  %xmm0, %xmm11
    subsd   %xmm8, %xmm11
    maxsd   %xmm6, %xmm11
    movsd   %xmm12, (%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm15, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    movsd   %xmm11, 40(%rdx)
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
