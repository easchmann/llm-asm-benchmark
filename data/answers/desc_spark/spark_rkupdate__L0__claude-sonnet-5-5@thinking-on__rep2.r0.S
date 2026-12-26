    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP v, dst
    movsd   (%rsi), \dst
    .if \v
    mulsd   8*\v(%rsi), \dst
    .endif
    mulsd   %xmm2, \dst
    movsd   (%rdx), %xmm13
    .if \v
    mulsd   8*\v(%rdx), %xmm13
    .endif
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, \dst
    movsd   40+8*\v(%rcx), %xmm14
    subsd   8*\v(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, \dst
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0
    movabs  $0x3fe0000000000000, %rax
    movq    %rax, %xmm7
1:
    COMP 0, %xmm8
    COMP 1, %xmm9
    COMP 2, %xmm10
    COMP 3, %xmm11
    COMP 4, %xmm12
    maxsd   %xmm5, %xmm8
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12
    movapd  %xmm6, %xmm13
    maxsd   %xmm12, %xmm13
    movapd  %xmm13, %xmm12
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14
    movapd  %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    movapd  %xmm6, %xmm13
    maxsd   %xmm15, %xmm13
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm13, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
