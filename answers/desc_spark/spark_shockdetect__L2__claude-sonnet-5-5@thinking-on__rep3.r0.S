    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    56(%rsi), %rax
    movsd   .Lhalf(%rip), %xmm12
    movsd   .Lneg01(%rip), %xmm13
    movsd   .Labs(%rip), %xmm11
.Lloop:
    # c_{i-1}
    movsd   -56(%rax), %xmm4
    maxsd   %xmm0, %xmm4
    movsd   -24(%rax), %xmm1
    mulsd   -16(%rax), %xmm1
    divsd   %xmm4, %xmm1
    sqrtsd  %xmm1, %xmm1
    # c_i
    movsd   0(%rax), %xmm4
    maxsd   %xmm0, %xmm4
    movsd   32(%rax), %xmm2
    mulsd   40(%rax), %xmm2
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2
    # c_{i+1}
    movsd   56(%rax), %xmm4
    maxsd   %xmm0, %xmm4
    movsd   88(%rax), %xmm3
    mulsd   96(%rax), %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1
    # pressures
    movsd   -24(%rax), %xmm5
    movsd   32(%rax), %xmm6
    movsd   88(%rax), %xmm7
    movapd  %xmm7, %xmm8
    subsd   %xmm5, %xmm8
    mulsd   %xmm12, %xmm8
    andpd   %xmm11, %xmm8
    minsd   %xmm6, %xmm5
    minsd   %xmm7, %xmm5
    mulsd   %xmm12, %xmm5
    movapd  %xmm5, %xmm10
    cmplesd %xmm8, %xmm10
    # velocity
    movsd   64(%rax), %xmm9
    subsd   -48(%rax), %xmm9
    mulsd   %xmm12, %xmm9
    mulsd   %xmm13, %xmm1
    cmplesd %xmm1, %xmm9
    andpd   %xmm9, %xmm10
    movq    %xmm10, %rcx
    andl    $1, %ecx
    movq    %rcx, (%rdx)
    addq    $8, %rdx
    addq    $56, %rax
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Lneg01: .double -0.1
.Labs:   .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
